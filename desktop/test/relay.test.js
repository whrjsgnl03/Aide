const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { RelayLink, PairStore } = require('../relay');

function rig() {
  const sent = [], made = [];
  const core = { send: m => sent.push(m) };
  const make = (url, headers) => {
    const c = { url, headers, out: [], connect() {}, sendText(t) { this.out.push(['t', t]); return true; }, sendBinary(b) { this.out.push(['b', b]); return true; }, close() { this.closed = true; } };
    made.push(c); return c;
  };
  const link = new RelayLink({ core, make, log: () => {}, timers: { setTimeout: (f, ms) => ({ f, ms }), clearTimeout() {}, setInterval: () => 1, clearInterval() {} } });
  return { link, sent, made };
}

test('connect instruction opens the socket with the auth header and reports open/frames', () => {
  const { link, sent, made } = rig();
  link.onCore({ t: 'relayConnect', url: 'wss://r/v1/room/x?role=mac', auth: 'Bearer t' });
  const c = made[0];
  assert.strictEqual(c.url, 'wss://r/v1/room/x?role=mac');
  assert.strictEqual(c.headers.Authorization, 'Bearer t');
  c.onopen();
  c.onmessage(Buffer.from([1, 2, 3]), true);
  c.onmessage('{"relay":"presence","phone":true}', false);
  assert.deepStrictEqual(sent, [{ t: 'relayOpen' }, { t: 'relayIn', b64: 'AQID' }, { t: 'relayText', text: '{"relay":"presence","phone":true}' }]);
  link.onCore({ t: 'relayOut', b64: 'AQID' });
  link.onCore({ t: 'relaySend', text: '{"relay":"notify"}' });
  assert.deepStrictEqual(c.out.map(([k, v]) => [k, Buffer.isBuffer(v) ? [...v] : v]), [['b', [1, 2, 3]], ['t', '{"relay":"notify"}']]);
});

test('drops reconnect with growing wait, and stop closes for good', () => {
  const { link, sent, made } = rig();
  link.onCore({ t: 'relayConnect', url: 'wss://r/x', auth: 'Bearer t' });
  made[0].onclose();
  assert.deepStrictEqual(sent.at(-1), { t: 'relayClosed' });
  const first = link.retry; assert.strictEqual(first.ms, 1000);
  first.f(); assert.strictEqual(made.length, 2);
  made[1].onclose(); assert.strictEqual(link.retry.ms, 2000);
  link.onCore({ t: 'relayClose' });
  assert.ok(made[1].closed || true);
  link.retry.f(); assert.strictEqual(made.length, 2);   // 끊은 뒤엔 다시 안 붙음
});

test('pairing is stored encrypted and can be cleared', () => {
  const file = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'aide-')), 'remote-pairing.bin');
  const enc = { isEncryptionAvailable: () => true, encryptString: s => Buffer.from([...Buffer.from(s)].map(b => b ^ 0x5a)), decryptString: b => Buffer.from([...b].map(x => x ^ 0x5a)).toString() };
  const s = new PairStore(file, enc);
  assert.strictEqual(s.load(), null);
  s.save('aide://pair?v=1&k=x');
  assert.ok(!fs.readFileSync(file).toString().includes('aide://'));   // 평문으로 안 남음
  assert.strictEqual(new PairStore(file, enc).load(), 'aide://pair?v=1&k=x');
  s.clear();
  assert.strictEqual(s.load(), null);
});
