const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs'), os = require('node:os'), path = require('node:path');
const { Settings, DEFAULTS } = require('../settings');

test('defaults, save and reload', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'aide-set-'));
  const s = new Settings(path.join(dir, 'settings.json'));
  assert.deepStrictEqual(s.all(), DEFAULTS);
  s.set('provider', 'codex');
  assert.strictEqual(new Settings(path.join(dir, 'settings.json')).get('provider'), 'codex');
});

test('broken file or unknown values fall back to defaults', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'aide-set-'));
  const f = path.join(dir, 'settings.json');
  fs.writeFileSync(f, '{oops');
  assert.deepStrictEqual(new Settings(f).all(), DEFAULTS);
  fs.writeFileSync(f, JSON.stringify({ provider: 'gpt-9', hotkey: '' }));
  assert.deepStrictEqual(new Settings(f).all(), DEFAULTS);
});

test('language: auto, ko or en', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'aide-set-'));
  const s = new Settings(path.join(dir, 'settings.json'));
  assert.strictEqual(s.get('lang'), 'auto');
  assert.strictEqual(s.set('lang', 'en'), true);
  assert.strictEqual(s.set('lang', 'fr'), false);
  assert.strictEqual(s.get('lang'), 'en');
});
