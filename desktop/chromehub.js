// 브라우저 확장 허브 (윈도우·리눅스, 맥 ChromeHub 와 같은 규칙): 127.0.0.1 에만 열고 토큰으로 확인.
//  - 확장(Chrome·Edge 의 Aide 확장 background.js) ⇄ WebSocket: hello{token} → hello_ok{build}, call{id,tool,args} → result{id,ok,text}, focus
//  - AI 도구(aide-core --tools-mcp 의 BrowserHub) → POST /call {tool,args} + X-Aide-Token → {ok,text}
// WebSocket 서버는 node 에 없어서 필요한 만큼만 직접 (글자 프레임·조각·ping/close).
const http = require('node:http');
const crypto = require('node:crypto');

const GUID = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';
const same = (a, b) => { const x = Buffer.from(String(a)), y = Buffer.from(String(b)); return x.length === y.length && crypto.timingSafeEqual(x, y); };

function frame(text, opcode = 1) {
  const body = Buffer.from(text);
  const n = body.length;
  const head = n < 126 ? Buffer.from([0x80 | opcode, n]) : n < 65536 ? Buffer.from([0x80 | opcode, 126, n >> 8, n & 255]) : Buffer.concat([Buffer.from([0x80 | opcode, 127]), (() => { const b = Buffer.alloc(8); b.writeBigUInt64BE(BigInt(n)); return b; })()]);
  return Buffer.concat([head, body]);
}

class Peer {
  constructor(sock, onText, onClose) {
    Object.assign(this, { sock, onText, onClose, buf: Buffer.alloc(0), parts: [], hello: false, clientId: '', alive: true });
    sock.on('data', d => { this.buf = Buffer.concat([this.buf, d]); this.read(); });
    sock.on('close', () => { this.alive = false; onClose(this); });
    sock.on('error', () => {});
  }
  read() {
    for (;;) {
      const b = this.buf;
      if (b.length < 2) return;
      const fin = b[0] & 0x80, op = b[0] & 0x0f, masked = b[1] & 0x80;
      let n = b[1] & 0x7f, o = 2;
      if (n === 126) { if (b.length < 4) return; n = b.readUInt16BE(2); o = 4; }
      else if (n === 127) { if (b.length < 10) return; n = Number(b.readBigUInt64BE(2)); o = 10; }
      if (n > 64 * 1024 * 1024) return this.close();
      const need = o + (masked ? 4 : 0) + n;
      if (b.length < need) return;
      let data = b.subarray(o + (masked ? 4 : 0), need);
      if (masked) { const m = b.subarray(o, o + 4); data = Buffer.from(data); for (let i = 0; i < data.length; i++) data[i] ^= m[i & 3]; }
      this.buf = b.subarray(need);
      if (op === 8) return this.close();
      if (op === 9) { this.write(frame(data, 10)); continue; }
      if (op === 10) continue;
      this.parts.push(data);
      if (fin) { const t = Buffer.concat(this.parts).toString('utf8'); this.parts = []; this.onText(this, t); }
    }
  }
  write(buf) { if (this.alive) this.sock.write(buf); }
  send(obj) { this.write(frame(JSON.stringify(obj))); }
  close() { if (!this.alive) return; this.alive = false; try { this.sock.end(frame('', 8)); } catch {} this.sock.destroy(); }
}

class ChromeHub {
  /** o: { port, token, build, log } */
  constructor(o) { Object.assign(this, o); this.peers = new Set(); this.active = null; this.pending = new Map(); this.seq = 0; }

  get connected() { return [...this.peers].filter(p => p.hello).length; }

  start() {
    this.server = http.createServer((req, res) => this.http(req, res));
    this.server.on('upgrade', (req, sock) => this.upgrade(req, sock));
    return new Promise((resolve, reject) => {
      this.server.once('error', reject);
      this.server.listen(this.port, '127.0.0.1', () => { this.port = this.server.address().port; resolve(); });
    });
  }
  stop() { for (const p of this.peers) p.close(); if (this.server) this.server.close(); }

  upgrade(req, sock) {
    const key = req.headers['sec-websocket-key'];
    // 브라우저 확장만 (웹페이지가 붙으면 Origin 이 http(s)://… 라서 막힘 — 토큰도 따로 확인)
    const origin = String(req.headers.origin || '');
    if (!key || (origin && !/^(chrome|moz)-extension:\/\//.test(origin))) { sock.destroy(); return; }
    const accept = crypto.createHash('sha1').update(key + GUID).digest('base64');
    sock.write(`HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ${accept}\r\n\r\n`);
    const p = new Peer(sock, (peer, t) => this.message(peer, t), peer => this.gone(peer));
    this.peers.add(p);
    setTimeout(() => { if (!p.hello) p.close(); }, 5000);   // 5초 안에 hello 없으면 끊음
  }

  message(p, text) {
    let m; try { m = JSON.parse(text); } catch { return; }
    if (!p.hello) {
      if (m.type !== 'hello' || m.role !== 'ext' || !same(m.token || '', this.token)) return p.close();
      p.hello = true; p.clientId = String(m.clientId || '');
      if (m.focused || !this.active) this.active = p;
      p.send({ type: 'hello_ok', build: this.build });
      this.log(`ext connected ${p.clientId} (${this.connected})\n`);
      if (this.onChange) this.onChange();
      return;
    }
    if (m.type === 'focus') this.active = p;
    if (m.type === 'result') {
      const w = this.pending.get(m.id);
      if (w) { this.pending.delete(m.id); clearTimeout(w.timer); w.resolve({ ok: !!m.ok, text: String(m.text ?? '') }); }
    }
  }

  gone(p) {
    this.peers.delete(p);
    if (this.active === p) this.active = [...this.peers].find(x => x.hello) || null;
    for (const [id, w] of this.pending) if (w.peer === p) { this.pending.delete(id); clearTimeout(w.timer); w.resolve({ ok: false, text: 'browser disconnected' }); }
    if (p.hello && this.onChange) this.onChange();
  }

  /** 확장에 도구 하나 맡기기 */
  call(tool, args) {
    const p = this.active && this.active.alive ? this.active : [...this.peers].find(x => x.hello);
    if (!p) return Promise.resolve(null);
    const id = String(++this.seq);
    return new Promise(resolve => {
      const timer = setTimeout(() => { this.pending.delete(id); resolve({ ok: false, text: 'timeout' }); }, 110000);
      this.pending.set(id, { resolve, timer, peer: p });
      p.send({ type: 'call', id, tool, args });
    });
  }

  http(req, res) {
    const reply = (code, o) => { res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8' }); res.end(JSON.stringify(o)); };
    if (req.method !== 'POST' || req.url !== '/call') return reply(404, {});
    if (!same(req.headers['x-aide-token'] || '', this.token)) return reply(401, {});
    const chunks = [];
    req.on('data', c => chunks.push(c));
    req.on('end', async () => {
      let b; try { b = JSON.parse(Buffer.concat(chunks).toString('utf8')); } catch { return reply(400, {}); }
      if (!/^chrome_/.test(String(b.tool))) return reply(400, {});
      const r = await this.call(b.tool, b.args || {});
      r ? reply(200, r) : reply(503, {});
    });
  }
}

module.exports = { ChromeHub, frame };
