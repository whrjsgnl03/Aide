import { SELF } from "cloudflare:test";
import { describe, expect, it, vi } from "vitest";

const MAC = "a".repeat(32);
const PHONE = "b".repeat(32);
const PHONE2 = "c".repeat(32);
let n = 0;
const room = () => (++n).toString(16).padStart(32, "0");

async function connect(roomId: string, role: "mac" | "phone", token: string) {
  const res = await SELF.fetch(`https://relay.test/v1/room/${roomId}?role=${role}`, {
    headers: { Upgrade: "websocket", Authorization: `Bearer ${token}` },
  });
  if (res.status !== 101) return { status: res.status, ws: null as unknown as WebSocket, next: async () => null as unknown, nextPush: async () => null as unknown };
  const ws = res.webSocket!;
  ws.accept();
  const queue: unknown[] = [];
  const waiters: ((v: unknown) => void)[] = [];
  const pushes: unknown[] = [];
  const pushWaiters: ((v: unknown) => void)[] = [];
  ws.addEventListener("message", (e) => {
    // 상대가 들어오고 나갈 때 서버가 먼저 보내는 알림은 따로 모은다
    if (typeof e.data === "string" && e.data.includes('"push":true')) {
      const w = pushWaiters.shift();
      if (w) w(e.data); else pushes.push(e.data);
      return;
    }
    const w = waiters.shift();
    if (w) w(e.data); else queue.push(e.data);
  });
  const closed = new Promise<number>((r) => ws.addEventListener("close", (e) => r(e.code)));
  const next = () => (queue.length ? Promise.resolve(queue.shift()) : new Promise((r) => waiters.push(r)));
  const nextPush = () => (pushes.length ? Promise.resolve(pushes.shift()) : new Promise((r) => pushWaiters.push(r)));
  return { status: 101, ws, next, nextPush, closed };
}

const text = (v: unknown) => JSON.parse(v as string);
const bytes = async (v: unknown) => [...new Uint8Array(v instanceof Blob ? await v.arrayBuffer() : (v as ArrayBuffer))];

describe("Room relay", () => {
  it("forwardsBinaryBothWays", async () => {
    const id = room();
    const mac = await connect(id, "mac", MAC);
    const phone = await connect(id, "phone", PHONE);
    mac.ws.send(new Uint8Array([1, 2, 3]));
    expect(await bytes(await phone.next())).toEqual([1, 2, 3]);
    phone.ws.send(new Uint8Array([9, 8]));
    expect(await bytes(await mac.next())).toEqual([9, 8]);
  });

  it("peerOfflineWhenAlone", async () => {
    const mac = await connect(room(), "mac", MAC);
    mac.ws.send(new Uint8Array([1]));
    expect(text(await mac.next())).toEqual({ relay: "peer-offline" });
  });

  it("rejectsUnknownToken", async () => {
    const id = room();
    const a = await connect(id, "phone", PHONE);
    expect(a.status).toBe(101);
    a.ws.close();
    expect((await connect(id, "phone", PHONE2)).status).toBe(401);
  });

  it("resetAllowsNewPhone", async () => {
    const id = room();
    (await connect(id, "mac", MAC)).ws.close();
    (await connect(id, "phone", PHONE)).ws.close();
    const bad = await SELF.fetch(`https://relay.test/v1/room/${id}/reset`, { method: "POST", headers: { Authorization: `Bearer ${PHONE}` } });
    expect(bad.status).toBe(401);
    const ok = await SELF.fetch(`https://relay.test/v1/room/${id}/reset`, { method: "POST", headers: { Authorization: `Bearer ${MAC}` } });
    expect(ok.status).toBe(200);
    expect((await connect(id, "phone", PHONE2)).status).toBe(101);
  });

  it("sameRoleReplacesOld", async () => {
    const id = room();
    const first = await connect(id, "mac", MAC);
    await connect(id, "mac", MAC);
    expect(await first.closed).toBe(4000);
  });

  it("notifyPushesOnlyWhenPhoneAway", async () => {
    const id = room();
    const mac = await connect(id, "mac", MAC);
    const phone = await connect(id, "phone", PHONE);
    phone.ws.send(JSON.stringify({ relay: "fcm", token: "fcm-token-1", lang: "ko" }));
    const calls: { url: string; body: string }[] = [];
    const spy = vi.spyOn(globalThis, "fetch").mockImplementation(async (input, init) => {
      const url = typeof input === "string" ? input : (input as Request).url;
      calls.push({ url, body: String(init?.body ?? "") });
      if (url.includes("oauth2")) return Response.json({ access_token: "x", expires_in: 3600 });
      return new Response("{}");
    });
    // presence 왕복으로 앞의 fcm 메시지가 처리된 것을 보장
    mac.ws.send(JSON.stringify({ relay: "notify" }));
    mac.ws.send(JSON.stringify({ relay: "presence" }));
    await mac.next();
    expect(calls.filter((c) => c.url.includes("fcm.googleapis.com"))).toHaveLength(0);

    phone.ws.close();
    for (;;) {
      mac.ws.send(JSON.stringify({ relay: "presence" }));
      if (!text(await mac.next()).phone) break;
    }
    mac.ws.send(JSON.stringify({ relay: "notify" }));
    mac.ws.send(JSON.stringify({ relay: "presence" }));
    await mac.next();
    const push = calls.filter((c) => c.url.includes("fcm.googleapis.com"));
    expect(push).toHaveLength(1);
    expect(push[0].body).toContain("작업이 끝났어요");
    expect(push[0].body).toContain("fcm-token-1");
    spy.mockRestore();
  });

  it("presenceReportsMacLastSeen", async () => {
    const id = room();
    const before = Date.now();
    const mac = await connect(id, "mac", MAC);
    const phone = await connect(id, "phone", PHONE);
    mac.ws.close();
    for (;;) {
      phone.ws.send(JSON.stringify({ relay: "presence" }));
      const p = text(await phone.next());
      if (!p.mac) {
        expect(p.phone).toBe(true);
        expect(p.macLastSeen).toBeGreaterThanOrEqual(before);
        break;
      }
    }
  });

  it("joinAndLeaveArePushedToTheOtherSide", async () => {
    const id = room();
    const before = Date.now();
    const mac = await connect(id, "mac", MAC);
    const phone = await connect(id, "phone", PHONE);
    const joined = text(await mac.nextPush());
    expect(joined).toMatchObject({ relay: "presence", phone: true, mac: true, push: true });
    mac.ws.close();
    const left = text(await phone.nextPush());
    expect(left).toMatchObject({ relay: "presence", mac: false, phone: true, push: true });
    expect(left.macLastSeen).toBeGreaterThanOrEqual(before);
  });

  it("rejectsBadPaths", async () => {
    expect((await SELF.fetch("https://relay.test/v1/room/xyz?role=mac")).status).toBe(404);
    expect((await SELF.fetch(`https://relay.test/v1/room/${room()}?role=boss`, { headers: { Upgrade: "websocket", Authorization: `Bearer ${MAC}` } })).status).toBe(400);
  });
});
