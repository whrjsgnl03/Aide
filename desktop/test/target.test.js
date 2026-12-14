const test = require('node:test');
const assert = require('node:assert');
const path = require('node:path');
const { captureTarget } = require('../target');

const fake = { command: process.execPath, args: [path.join(__dirname, 'fake-foreground.js')] };

test('asks aide-win for the window the user was looking at (excluding Aide itself)', async () => {
  const t = await captureTarget({ ...fake, excludePid: 777 });
  assert.deepStrictEqual(t, { hwnd: 131072, pid: 4242, app: 'notepad', title: '메모 --foreground 777' });
});

test('slow or broken helper gives null, not an error', async () => {
  assert.strictEqual(await captureTarget({ ...fake, excludePid: 1, timeoutMs: 300, env: { FAKE_FG: 'slow' } }), null);
  assert.strictEqual(await captureTarget({ ...fake, excludePid: 1, env: { FAKE_FG: 'junk' } }), null);
  assert.strictEqual(await captureTarget({ command: path.join(__dirname, 'no-such.exe'), excludePid: 1 }), null);
});

test('no helper (mac/linux) gives null right away', async () => {
  assert.strictEqual(await captureTarget({ command: null, excludePid: 1 }), null);
});
