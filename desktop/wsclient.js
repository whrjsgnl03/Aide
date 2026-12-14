// 아주 작은 WebSocket 클라이언트 (폰 중계 서버용). Electron 에 든 node 의 WebSocket 은 Authorization 머리를 못 붙일 수 있어서
// 필요한 만큼만 직접: wss/ws, 머리, 글자·이진 프레임(보낼 땐 가림), 조각, ping/pong/close.
const net = require('node:net');
const tls = require('node:tls');
const crypto = require('node:crypto');

class WsClient {
  constructor(url, headers = {}) { this.url = new URL(url); this.headers = headers; this.sock = null; this.open = false; }

  connect() {
    const u = this.url, secure = u.protocol === 'wss:';
    const port = Number(u.port) || (secure ? 443 : 80);
    const key = crypto.randomBytes(16).toString('base64');
    const sock = this.sock = secure ? tls.connect({ host: u.hostname, port, servername: u.hostname }) : net.connect({ host: u.hostname, port });
    let buf = Buffer.alloc(0), shook = false, parts = [], partOp = 0, done = false;
    const finish = () => { if (done) return; done = true; this.open = false; if (this.onclose) this.onclose(); };
    sock.on(secure ? 'secureConnect' : 'connect', () => {
      const extra = Object.entries(this.headers).map(([k, v]) => `${k}: ${v}\r\n`).join('');
      sock.write(`GET ${u.pathname}${u.search} HTTP/1.1\r\nHost: ${u.host}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n` +
        `Sec-WebSocket-Key: ${key}\r\nSec-WebSocket-Version: 13\r\nUser-Agent: Aide-desktop\r\n${extra}\r\n`);
    });
    sock.on('data', d => {
      buf = Buffer.concat([buf, d]);
      if (!shook) {
        const end = buf.indexOf('\r\n\r\n');
        if (end < 0) return;
        const head = buf.subarray(0, end).toString('latin1');
        const accept = crypto.createHash('sha1').update(key + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11').digest('base64');
        if (!/^HTTP\/1\.1 101/.test(head) || !head.toLowerCase().includes(accept.toLowerCase())) { sock.destroy(); return finish(); }
        shook = true; this.open = true; buf = buf.subarray(end + 4);
        if (this.onopen) this.onopen();
      }
      for (;;) {
        if (buf.length < 2) return;
        const fin = buf[0] & 0x80, op = buf[0] & 0x0f;
        let n = buf[1] & 0x7f, o = 2;
        if (n === 126) { if (buf.length < 4) return; n = buf.readUInt16BE(2); o = 4; }
        else if (n === 127) { if (buf.length < 10) return; n = Number(buf.readBigUInt64BE(2)); o = 10; }
        if (buf.length < o + n) return;
        const data = buf.subarray(o, o + n); buf = buf.subarray(o + n);
        if (op === 8) { this.write(0x8, Buffer.alloc(0)); sock.end(); return finish(); }
        if (op === 9) { this.write(0xA, data); continue; }
        if (op === 10) continue;
        if (op !== 0) partOp = op;
        parts.push(Buffer.from(data));
        if (!fin) continue;
        const all = Buffer.concat(parts); parts = [];
        if (this.onmessage) partOp === 2 ? this.onmessage(all, true) : this.onmessage(all.toString('utf8'), false);
      }
    });
    sock.on('error', () => {});
    sock.on('close', finish);
    // 30초 안에 열리지 않으면 포기
    setTimeout(() => { if (!this.open && !done) { sock.destroy(); } }, 30000);
  }

  write(op, payload) {
    if (!this.sock || this.sock.destroyed) return false;
    const n = payload.length, mask = crypto.randomBytes(4);
    const head = n < 126 ? Buffer.from([0x80 | op, 0x80 | n])
      : n < 65536 ? Buffer.from([0x80 | op, 0x80 | 126, n >> 8, n & 255])
      : (() => { const h = Buffer.alloc(10); h[0] = 0x80 | op; h[1] = 0x80 | 127; h.writeBigUInt64BE(BigInt(n), 2); return h; })();
    const body = Buffer.from(payload);
    for (let i = 0; i < body.length; i++) body[i] ^= mask[i & 3];
    this.sock.write(Buffer.concat([head, mask, body]));
    return true;
  }
  sendText(t) { return this.open && this.write(0x1, Buffer.from(t, 'utf8')); }
  sendBinary(b) { return this.open && this.write(0x2, b); }
  close() { if (this.sock) { this.write(0x8, Buffer.alloc(0)); this.sock.end(); setTimeout(() => this.sock && this.sock.destroy(), 500); } }
}

module.exports = { WsClient };
