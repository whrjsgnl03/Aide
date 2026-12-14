const test = require('node:test');
const assert = require('node:assert');
const { parseRegPath, mergePaths } = require('../envpath');

const OUT = '\r\nHKEY_CURRENT_USER\\Environment\r\n    Path    REG_EXPAND_SZ    %USERPROFILE%\\AppData\\Local\\Microsoft\\WindowsApps;C:\\Users\\u\\AppData\\Local\\OpenAI\\Codex\\bin;\r\n\r\n';

test('reads Path from reg query and expands %VARS%', () => {
  assert.deepStrictEqual(parseRegPath(OUT, { USERPROFILE: 'C:\\Users\\u' }),
    ['C:\\Users\\u\\AppData\\Local\\Microsoft\\WindowsApps', 'C:\\Users\\u\\AppData\\Local\\OpenAI\\Codex\\bin']);
  assert.deepStrictEqual(parseRegPath('ERROR: not found', {}), []);
});

test('merge keeps current order, adds new dirs once (case-insensitive)', () => {
  assert.strictEqual(mergePaths('C:\\A;C:\\B', ['c:\\b', 'C:\\New'], ['C:\\A']), 'C:\\A;C:\\B;C:\\New');
});
