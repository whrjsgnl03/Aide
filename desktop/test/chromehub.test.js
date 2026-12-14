const test = require('node:test');
const assert = require('node:assert');
const { ChromeHub } = require('../chromehub');

const TOKEN = 'a'.repeat(64);
async function hub() { const h = new ChromeHub({ port: 0, token: TOKEN, build: 'b1', log: () => {} }); await h.start(); return h; }
function ext(h, token = TOKEN, extra = {}) {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(`ws://127.0.0.1:${h.port}`);
    const inbox = [];
    ws.onmessage = e => inbox.push(JSON.parse(e.data));
    ws.onopen = () => ws.send(JSON.stringify({ type: 'hello', role: 'ext', token, clientId: 'c1', focused: true, ...extra }));
    ws.onerror = reject;
    ws.inbox = inbox;
    resolve(ws);
  });
}
const until = async (f, ms = 2000) => { const end = Date.now() + ms; while (Date.now() < end) { const v = f(); if (v) return v; await new Promise(r => setTimeout(r, 10)); } throw new Error('timeout'); };
const call = (h, body, token = TOKEN) => fetch(`http://127.0.0.1:${h.port}/call`, { method: 'POST', headers: { 'X-Aide-Token': token, 'Content-Type': 'application/json' }, body: JSON.stringify(body) });

test('extension with the right token gets hello_ok and the build', async () => {
  const h = await hub();
  const ws = await ext(h);
  const ok = await until(() => ws.inbox.find(m => m.type === 'hello_ok'));
  assert.strictEqual(ok.build, 'b1');
  assert.strictEqual(h.connected, 1);
  ws.close(); h.stop();
});

test('wrong token is dropped', async () => {
  const h = await hub();
  const ws = await ext(h, 'b'.repeat(64));
  await until(() => ws.readyState === WebSocket.CLOSED);
  assert.strictEqual(h.connected, 0);
  h.stop();
});

test('tool call goes to the extension and its result comes back', async () => {
  const h = await hub();
  const ws = await ext(h);
  await until(() => h.connected === 1);
  ws.onmessage = e => {
    const m = JSON.parse(e.data);
    if (m.type === 'call') ws.send(JSON.stringify({ type: 'result', id: m.id, ok: true, text: `${m.tool}:${m.args.ref}` + '한글'.repeat(40000) }));
  };
  const r = await call(h, { tool: 'chrome_click', args: { ref: 7 } });
  assert.strictEqual(r.status, 200);
  const j = await r.json();
  assert.ok(j.ok && j.text.startsWith('chrome_click:7') && j.text.length > 80000);   // 큰 답(64KB 넘는 프레임)도
  ws.close(); h.stop();
});

test('call needs the token, and says offline without an extension', async () => {
  const h = await hub();
  assert.strictEqual((await call(h, { tool: 'chrome_tabs', args: {} }, 'nope')).status, 401);
  assert.strictEqual((await call(h, { tool: 'chrome_tabs', args: {} })).status, 503);
  h.stop();
});

test('newest focused browser gets the call', async () => {
  const h = await hub();
  const a = await ext(h, TOKEN, { clientId: 'chrome' }), b = await ext(h, TOKEN, { clientId: 'edge', focused: false });
  await until(() => h.connected === 2);
  const seen = [];
  for (const [ws, name] of [[a, 'chrome'], [b, 'edge']]) ws.onmessage = e => { const m = JSON.parse(e.data); if (m.type === 'call') { seen.push(name); ws.send(JSON.stringify({ type: 'result', id: m.id, ok: true, text: name })); } };
  b.send('{"type":"focus"}');
  await new Promise(r => setTimeout(r, 50));
  assert.strictEqual((await (await call(h, { tool: 'chrome_read', args: {} })).json()).text, 'edge');
  a.close(); b.close(); h.stop();
});
