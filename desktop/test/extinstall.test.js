const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { loadOrCreateToken, installExtension } = require('../extinstall');

test('token is made once and reused', () => {
  const f = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'aide-')), 'chrome-token');
  const a = loadOrCreateToken(f), b = loadOrCreateToken(f);
  assert.strictEqual(a, b); assert.strictEqual(a.length, 64);
});

test('install copies files, writes config, build changes only with content', () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'aide-'));
  const src = path.join(tmp, 'src'), dest = path.join(tmp, 'dest');
  fs.mkdirSync(src);
  fs.writeFileSync(path.join(src, 'manifest.json'), '{}'); fs.writeFileSync(path.join(src, 'background.js'), 'a');
  const b1 = installExtension(src, dest, 47821, 'tok');
  assert.ok(fs.existsSync(path.join(dest, 'background.js')));
  assert.match(fs.readFileSync(path.join(dest, 'config.js'), 'utf8'), /port: 47821, token: "tok", build: "[0-9a-f]{16}"/);
  assert.strictEqual(installExtension(src, dest, 47821, 'tok'), b1);
  fs.writeFileSync(path.join(src, 'background.js'), 'b');
  assert.notStrictEqual(installExtension(src, dest, 47821, 'tok'), b1);
});

test('the real extension source has what the hub expects', () => {
  const src = path.join(__dirname, '..', '..', 'Resources', 'ChromeExtension');
  const bg = fs.readFileSync(path.join(src, 'background.js'), 'utf8');
  for (const s of ["type: 'hello'", "role: 'ext'", "'hello_ok'", "m.type !== 'call'", "type: 'result'", '{"type":"focus"}']) assert.ok(bg.includes(s), s);
});

test('every file the manifest names is in the installed extension (Chrome refuses to load otherwise)', () => {
  const src = path.join(__dirname, '..', '..', 'Resources', 'ChromeExtension');
  const dest = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'aide-')), 'ext');
  installExtension(src, dest, 47821, 'tok');
  const m = JSON.parse(fs.readFileSync(path.join(dest, 'manifest.json'), 'utf8'));
  const named = [m.background.service_worker, ...Object.values(m.icons || {})];
  for (const f of named) assert.ok(fs.existsSync(path.join(dest, f)), `missing ${f}`);
});
