const test = require('node:test');
const assert = require('node:assert');
const { coreCommand } = require('../bridge');

test('window may send only known core commands, with clean fields', () => {
  assert.deepStrictEqual(coreCommand({ t: 'room', id: 'A-1', extra: 'x' }), { t: 'room', id: 'A-1' });
  assert.deepStrictEqual(coreCommand({ t: 'run', id: 'r1', routine: '아침 정리' }), { t: 'run', id: 'r1', routine: '아침 정리' });
  assert.deepStrictEqual(coreCommand({ t: 'tool', name: 'aide_schedule', args: { action: 'cancel', id: 'ab' } }),
    { t: 'tool', name: 'aide_schedule', args: { action: 'cancel', id: 'ab' } });
  assert.deepStrictEqual(coreCommand({ t: 'set', key: 'model', value: 'opus' }), { t: 'set', key: 'model', value: 'opus' });
  assert.strictEqual(coreCommand({ t: 'ask', text: 'x' }), null);        // ask 는 따로 (대상 창을 붙여야 해서)
  assert.strictEqual(coreCommand({ t: 'shutdown' }), null);
  assert.strictEqual(coreCommand({ t: 'tool', name: 'chrome_click' }), null);
  assert.strictEqual(coreCommand('nope'), null);
});

test('내장 목소리 읽기 요청(tts)은 글·목소리·언어만 넘긴다', () => {
  const { coreCommand } = require('../bridge');
  assert.deepEqual(coreCommand({ t: 'tts', id: 's1', text: '안녕', voice: 'F1', lang: 'ko', evil: 1 }), { t: 'tts', id: 's1', text: '안녕', voice: 'F1', lang: 'ko' });
});
