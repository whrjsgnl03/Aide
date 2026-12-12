import { DurableObject } from "cloudflare:workers";
import { sendPush } from "./fcm";
import type { Env } from "./index";

type Role = "mac" | "phone";
const ROLES: Role[] = ["mac", "phone"];

async function sha256(s: string): Promise<string> {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function bearer(req: Request): string | null {
  const h = req.headers.get("Authorization") ?? "";
  const m = h.match(/^Bearer ([0-9a-f]{32})$/);
  return m ? m[1] : null;
}

/** 방 하나 = 맥 하나 + 폰 하나. 내용은 암호문이라 그대로 넘기기만 한다. */
export class Room extends DurableObject<Env> {
  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  /** 처음 온 토큰을 그 역할의 주인으로 기억(TOFU). 다른 토큰이면 거절. */
  private async authorize(role: Role, token: string): Promise<boolean> {
    const key = `hash:${role}`;
    const h = await sha256(token);
    const known = await this.ctx.storage.get<string>(key);
    if (known === undefined) {
      await this.ctx.storage.put(key, h);
      return true;
    }
    return known === h;
  }

  async fetch(req: Request): Promise<Response> {
    const url = new URL(req.url);
    const token = bearer(req);
    if (url.pathname.endsWith("/reset")) {
      if (req.method !== "POST") return new Response("method", { status: 405 });
      if (!token || !(await this.authorize("mac", token))) return new Response("unauthorized", { status: 401 });
      await this.ctx.storage.delete(["hash:phone", "fcm", "lang"]);
      for (const ws of this.ctx.getWebSockets("phone")) ws.close(4001, "re-paired");
      return new Response("ok");
    }
    const role = url.searchParams.get("role") as Role | null;
    if (!role || !ROLES.includes(role)) return new Response("bad role", { status: 400 });
    if (req.headers.get("Upgrade")?.toLowerCase() !== "websocket") return new Response("expected websocket", { status: 400 });
    if (!token || !(await this.authorize(role, token))) return new Response("unauthorized", { status: 401 });

    for (const old of this.ctx.getWebSockets(role)) old.close(4000, "replaced");
    const pair = new WebSocketPair();
    this.ctx.acceptWebSocket(pair[1], [role]);
    if (role === "mac") await this.ctx.storage.put("macLastSeen", Date.now());
    await this.pushPresence(role === "mac" ? "phone" : "mac");
    return new Response(null, { status: 101, webSocket: pair[0] });
  }

  private roleOf(ws: WebSocket): Role {
    return this.ctx.getTags(ws)[0] as Role;
  }

  private open(role: Role): WebSocket[] {
    return this.ctx.getWebSockets(role).filter((w) => w.readyState === WebSocket.OPEN);
  }

  async webSocketMessage(ws: WebSocket, msg: string | ArrayBuffer): Promise<void> {
    const role = this.roleOf(ws);
    if (role === "mac") await this.ctx.storage.put("macLastSeen", Date.now());
    if (typeof msg !== "string") {
      const peers = this.open(role === "mac" ? "phone" : "mac");
      if (peers.length === 0) ws.send(JSON.stringify({ relay: "peer-offline" }));
      for (const p of peers) p.send(msg);
      return;
    }
    let c: { relay?: string; token?: string; lang?: string };
    try { c = JSON.parse(msg); } catch { return; }
    switch (c.relay) {
      case "fcm":
        if (role === "phone" && typeof c.token === "string") {
          await this.ctx.storage.put("fcm", c.token);
          if (c.lang) await this.ctx.storage.put("lang", c.lang);
        }
        break;
      case "notify":
        if (role === "mac" && this.open("phone").length === 0) {
          const fcm = await this.ctx.storage.get<string>("fcm");
          const lang = (await this.ctx.storage.get<string>("lang")) ?? "ko";
          if (fcm) await sendPush(this.env, fcm, lang);
        }
        break;
      case "presence":
        ws.send(JSON.stringify(await this.presence()));
        break;
    }
  }

  private async presence(): Promise<Record<string, unknown>> {
    return {
      relay: "presence",
      mac: this.open("mac").length > 0,
      phone: this.open("phone").length > 0,
      macLastSeen: (await this.ctx.storage.get<number>("macLastSeen")) ?? null,
    };
  }

  /** 한쪽이 들어오거나 나가면 다른 쪽에 바로 알린다 (폰의 "맥이 잠들었어요" 띠) */
  private async pushPresence(to: Role, leaving?: WebSocket): Promise<void> {
    const targets = this.open(to);
    if (targets.length === 0) return;
    const p = await this.presence();
    if (leaving) {
      const left = this.roleOf(leaving);
      p[left] = this.open(left).some((w) => w !== leaving);
    }
    const msg = JSON.stringify({ ...p, push: true });
    for (const t of targets) { try { t.send(msg); } catch {} }
  }

  async webSocketClose(ws: WebSocket, code: number): Promise<void> {
    const role = this.roleOf(ws);
    if (role === "mac") await this.ctx.storage.put("macLastSeen", Date.now());
    try { ws.close(code === 1005 ? 1000 : code, "bye"); } catch {}
    await this.pushPresence(role === "mac" ? "phone" : "mac", ws);
  }

  async webSocketError(ws: WebSocket): Promise<void> {
    await this.webSocketClose(ws, 1011);
  }
}
