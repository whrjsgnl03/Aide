const test = require('node:test');
const assert = require('node:assert');
const path = require('node:path');
const { CoreProcess } = require('../core');

const fake = { command: process.execPath, args: [path.join(__dirname, 'fake-core.js')] };
const next = (core, pred) => new Promise(res => { const f = m => { if (pred(m)) { core.off('message', f); res(m); } }; core.on('message', f); });

test('sends JSON lines and parses split, CRLF replies', async () => {
  const core = new CoreProcess({ ...fake, env: { AIDE_PROVIDER: 'codex' } });
  core.start();
  const h = next(core, m => m.t === 'history');
  core.send({ t: 'hello' });
  assert.deepStrictEqual(await h, { t: 'history', messages: [] });
  const d = next(core, m => m.t === 'done');
  core.send({ t: 'ask', id: 'q1', text: '안녕' });
  assert.deepStrictEqual(await d, { t: 'done', id: 'q1', text: 'echo:안녕:codex' });
  await core.stop();
});

test('reports exit and can restart with new env', async () => {
  const core = new CoreProcess({ ...fake, env: { AIDE_PROVIDER: 'claude' } });
  core.start();
  const exited = new Promise(res => core.once('exit', res));
  core.send({ t: 'crash' });
  assert.strictEqual(await exited, 3);
  core.restart({ AIDE_PROVIDER: 'agy' });
  const d = next(core, m => m.t === 'done');
  core.send({ t: 'ask', id: 'q2', text: 'x' });
  assert.strictEqual((await d).text, 'echo:x:agy');
  await core.stop();
});

test('bad output line becomes an error message, not a crash', async () => {
  const { parseLines } = require('../core');
  const out = [];
  const rest = parseLines('{"t":"a"}\r\nnot json\n{"t":', m => out.push(m));
  assert.deepStrictEqual(out, [{ t: 'a' }, { t: 'error', id: '', message: 'core: not json' }]);
  assert.strictEqual(rest, '{"t":');
});
