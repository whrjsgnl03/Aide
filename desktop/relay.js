// 폰 연결의 창 쪽: aide-core 가 "어디로 붙어라(relayConnect)" 하면 WebSocket 을 열고, 오가는 프레임을 그대로 넘긴다.
// 암호·대화 규칙은 전부 aide-core(RemoteLink). 여기는 끊기면 다시 붙기(1→2→…30초)와 25초마다 ping 만.
const fs = require('node:fs');
const path = require('node:path');
const { WsClient } = require('./wsclient');

class RelayLink {
  constructor({ core, make = (url, headers) => new WsClient(url, headers), log = () => {}, timers = globalThis }) {
    this.core = core; this.make = make; this.log = log; this.t = timers;
    this.ws = null; this.target = null; this.backoff = 1; this.retry = null; this.ping = null;
  }

  onCore(m) {
    switch (m.t) {
      case 'relayConnect': this.target = { url: m.url, auth: m.auth }; this.backoff = 1; this.open(); break;
      case 'relayClose': this.target = null; this.drop(); break;
      case 'relayOut': if (this.ws) this.ws.sendBinary(Buffer.from(m.b64, 'base64')); break;
      case 'relaySend': if (this.ws) this.ws.sendText(m.text); break;
    }
  }

  /** 잠에서 깨거나 망이 돌아오면 바로 다시 */
  nudge() { if (this.target && !(this.ws && this.ws.open)) { this.backoff = 1; this.open(); } }

  open() {
    this.drop();
    const target = this.target;
    if (!target) return;
    const ws = this.ws = this.make(target.url, { Authorization: target.auth });
    ws.onopen = () => {
      if (this.ws !== ws) return;
      this.backoff = 1; this.log('relay: 연결됨\n');
      this.core.send({ t: 'relayOpen' });
      this.ping = this.t.setInterval(() => ws.sendText('ping'), 25000);
    };
    ws.onmessage = (data, binary) => {
      if (this.ws !== ws) return;
      this.core.send(binary ? { t: 'relayIn', b64: Buffer.from(data).toString('base64') } : { t: 'relayText', text: data });
    };
    ws.onclose = () => {
      if (this.ws !== ws) return;
      this.ws = null;
      if (this.ping) { this.t.clearInterval(this.ping); this.ping = null; }
      this.core.send({ t: 'relayClosed' });
      if (!this.target) return;
      const wait = this.backoff * 1000;
      this.backoff = Math.min(this.backoff * 2, 30);
      this.retry = this.t.setTimeout(() => { this.retry = null; if (this.target === target) this.open(); }, wait);
    };
    ws.connect();
  }

  drop() {
    if (this.retry) { this.t.clearTimeout(this.retry); }
    if (this.ping) { this.t.clearInterval(this.ping); this.ping = null; }
    const ws = this.ws; this.ws = null;
    if (ws) ws.close();
  }
}

/** 짝 정보(비밀 포함)는 OS 암호화(윈도우 DPAPI = safeStorage)로만 디스크에 */
class PairStore {
  constructor(file, enc) { this.file = file; this.enc = enc; }
  load() {
    try {
      if (!this.enc.isEncryptionAvailable()) return null;
      return String(this.enc.decryptString(fs.readFileSync(this.file))) || null;
    } catch { return null; }
  }
  save(qr) {
    if (!this.enc.isEncryptionAvailable()) return false;
    fs.mkdirSync(path.dirname(this.file), { recursive: true });
    fs.writeFileSync(this.file, this.enc.encryptString(qr), { mode: 0o600 });
    return true;
  }
  clear() { try { fs.unlinkSync(this.file); } catch {} }
}

module.exports = { RelayLink, PairStore };
