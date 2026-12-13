// 가짜 폰: node test/phone-stub.mjs "<aide://pair…>" "질문" [screenshot|file-ask]
// 맥과 같은 방식(HKDF·AES-GCM)으로 암호화해 중계 서버에 phone 으로 붙는다.
import { createHash, webcrypto as wc } from "node:crypto";
import { writeFileSync } from "node:fs";

const [qr, question, mode] = process.argv.slice(2);
const u = new URL(qr.replace("aide://", "https://"));
const b64u = (s) => Buffer.from(s.replace(/-/g, "+").replace(/_/g, "/"), "base64");
const secret = b64u(u.searchParams.get("k"));
const relay = u.searchParams.get("r");

const ikm = await wc.subtle.importKey("raw", secret, "HKDF", false, ["deriveBits"]);
const derive = async (info) => Buffer.from(await wc.subtle.deriveBits(
  { name: "HKDF", hash: "SHA-256", salt: Buffer.from("aide-remote-v1"), info: Buffer.from(info) }, ikm, 256));
const hex16 = (b) => b.subarray(0, 16).toString("hex");
const roomId = hex16(await derive("room")), phoneToken = hex16(await derive("phone"));
const key = await wc.subtle.importKey("raw", await derive("key"), "AES-GCM", false, ["encrypt", "decrypt"]);

let seq = BigInt(Date.now()) << 10n;
async function seal(obj) {
  const head = Buffer.alloc(9); head[0] = 1; head.writeBigUInt64BE(++seq, 1);
  const nonce = Buffer.from(wc.getRandomValues(new Uint8Array(12)));
  const ct = Buffer.from(await wc.subtle.encrypt({ name: "AES-GCM", iv: nonce, additionalData: head }, key, Buffer.from(JSON.stringify(obj))));
  return Buffer.concat([head, nonce, ct]);
}
async function open(buf) {
  const head = buf.subarray(0, 9), nonce = buf.subarray(9, 21), ct = buf.subarray(21);
  if (head[0] !== 0) throw new Error("not from mac");
  return JSON.parse(Buffer.from(await wc.subtle.decrypt({ name: "AES-GCM", iv: nonce, additionalData: head }, key, ct)).toString());
}

const ws = new WebSocket(`${relay}/v1/room/${roomId}?role=phone`, { headers: { Authorization: `Bearer ${phoneToken}` } });
ws.binaryType = "arraybuffer";
const files = {};
const t0 = Date.now();
let tAsk = 0, tHello = 0, firstDelta = true;
const log = (...a) => console.log(`[${((Date.now() - t0) / 1000).toFixed(1)}s]`, ...a);
ws.onopen = async () => {
  log("연결됨 room", roomId);
  tHello = Date.now(); ws.send(await seal({ t: "hello" }));
  if (mode === "screenshot") ws.send(await seal({ t: "screenshot", id: "s1" }));
  else { tAsk = Date.now(); ws.send(await seal({ t: "ask", id: "q1", text: question, spoken: false })); }
};
ws.onmessage = async (e) => {
  if (typeof e.data === "string") { log("relay", e.data); return; }
  const m = await open(Buffer.from(e.data));
  switch (m.t) {
    case "history": log("history", m.messages.length, "개", `(hello→history 왕복 ${Date.now() - tHello}ms)`); break;
    case "macState": log("macState", JSON.stringify(m)); break;
    case "status": log("status", m.phase); break;
    case "delta": if (firstDelta) { firstDelta = false; log(`첫 글자 (질문 뒤 ${Date.now() - tAsk}ms)`); } process.stdout.write("."); break;
    case "fileStart": files[m.id] = { meta: m, parts: [] }; log("fileStart", m.name, m.size, "B"); break;
    case "fileChunk": files[m.id].parts[m.index] = Buffer.from(m.data, "base64"); break;
    case "fileEnd": {
      const f = files[m.id], data = Buffer.concat(f.parts);
      const sha = createHash("sha256").update(data).digest("hex");
      const out = `/private/tmp/claude-501/s/442844198465/scratchpad/recv-${f.meta.name}`;
      writeFileSync(out, data);
      log("fileEnd", f.meta.name, data.length, "B", sha === m.sha256 ? "sha 일치 ✓" : "sha 불일치 ✗", out);
      ws.send(await seal({ t: "ack", id: m.id }));
      if (mode === "screenshot") { ws.close(); process.exit(0); }
      break;
    }
    case "done": console.log(); log("done:", m.text); ws.send(await seal({ t: "ack", id: m.id })); if (mode !== "file-ask") { setTimeout(() => process.exit(0), 300); } else setTimeout(() => process.exit(0), 8000); break;
    case "error": log("error:", m.message); ws.send(await seal({ t: "ack", id: m.id })); setTimeout(() => process.exit(1), 300); break;
    case "busy": log("busy"); ws.send(await seal({ t: "ack", id: m.id })); setTimeout(() => process.exit(2), 300); break;
    default: log(m.t);
  }
};
ws.onclose = (e) => log("닫힘", e.code);
setTimeout(() => { log("시간 초과"); process.exit(3); }, 180000);
