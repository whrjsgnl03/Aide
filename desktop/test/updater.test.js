const test = require('node:test');
const assert = require('node:assert');
const { newer, pickUpdate, sha256Matches } = require('../updater');

test('version compare like the Mac AppVersion', () => {
  assert.ok(newer('v1.4.1', '1.4.0'));
  assert.ok(newer('1.10.0', '1.9.9'));
  assert.ok(!newer('v1.4.0', '1.4.0'));
  assert.ok(!newer('1.4', '1.4.0'));
  assert.ok(!newer('1.3.9', '1.4.0'));
  assert.ok(newer('2.0.0-beta', '1.9.0'));
  assert.ok(!newer('garbage', '1.0.0'));
});

const release = (tag, assets, extra = {}) => ({ tag_name: tag, html_url: 'https://github.com/x/y/releases/tag/' + tag, body: '고친 것\n- a', draft: false, prerelease: false, assets, ...extra });
const exe = (name, digest) => ({ name, browser_download_url: 'https://github.com/x/y/releases/download/v/' + name, size: 150e6, digest });

test('picks the Windows installer from a newer release', () => {
  const u = pickUpdate(release('v1.5.0', [exe('Aide.dmg'), exe('Aide-Windows-Beta-1.5.0.exe', 'sha256:ab'), exe('Aide-android-1.5.0.apk')]), '1.4.0');
  assert.strictEqual(u.version, '1.5.0');
  assert.strictEqual(u.name, 'Aide-Windows-Beta-1.5.0.exe');
  assert.strictEqual(u.sha256, 'ab');
  assert.strictEqual(u.summary, '고친 것');
});

test('no update when same version, no installer, draft or prerelease', () => {
  assert.strictEqual(pickUpdate(release('v1.4.0', [exe('Aide-Windows-Beta-1.4.0.exe')]), '1.4.0'), null);
  assert.strictEqual(pickUpdate(release('v1.5.0', [exe('Aide.dmg')]), '1.4.0'), null);
  assert.strictEqual(pickUpdate(release('v1.5.0', [exe('Aide-Windows-Beta-1.5.0.exe')], { draft: true }), '1.4.0'), null);
  assert.strictEqual(pickUpdate(release('v1.5.0', [exe('Aide-Windows-Beta-1.5.0.exe')], { prerelease: true }), '1.4.0'), null);
  assert.strictEqual(pickUpdate(null, '1.4.0'), null);
});

test('installer must match the version in its name', () => {
  assert.strictEqual(pickUpdate(release('v1.5.0', [exe('Aide-Windows-Beta-1.4.0.exe')]), '1.4.0'), null);
});

test('sha256 check', () => {
  const buf = Buffer.from('aide');
  const h = require('node:crypto').createHash('sha256').update(buf).digest('hex');
  assert.ok(sha256Matches(buf, h));
  assert.ok(!sha256Matches(buf, '00' + h.slice(2)));
  assert.ok(sha256Matches(buf, null));   // GitHub 이 digest 를 안 줄 때는 크기만 본다
});

test('a later non-beta Windows installer is picked up too', () => {
  const u = pickUpdate(release('v1.6.0', [exe('Aide-Windows-1.6.0.exe', 'sha256:cd')]), '1.4.0');
  assert.strictEqual(u.name, 'Aide-Windows-1.6.0.exe');
});
