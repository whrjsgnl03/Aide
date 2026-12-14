const test = require('node:test');
const assert = require('node:assert');
const { HoldDetector, KEYS } = require('../hold');

// 맥 OptionHoldDetector 와 같은 규칙: 혼자 0.4초 누르면 시작, 떼면 끝, 그 사이 다른 키·클릭이면 취소
test('hold alone 0.4s begins, release ends', () => {
  const d = new HoldDetector(400);
  assert.deepStrictEqual(d.feed({ e: 'down', fg: { hwnd: 5 } }, 0), [{ type: 'arm', fg: { hwnd: 5 }, at: 400 }]);
  assert.deepStrictEqual(d.deadline(399), []);
  assert.deepStrictEqual(d.deadline(400), [{ type: 'began' }]);
  assert.deepStrictEqual(d.feed({ e: 'up' }, 1500), [{ type: 'ended' }]);
});

test('short tap only disarms (no listening)', () => {
  const d = new HoldDetector(400);
  d.feed({ e: 'down' }, 0);
  assert.deepStrictEqual(d.feed({ e: 'up' }, 200), [{ type: 'disarm' }]);
  assert.deepStrictEqual(d.deadline(400), []);
});

test('other key before deadline invalidates until release', () => {
  const d = new HoldDetector(400);
  d.feed({ e: 'down' }, 0);
  assert.deepStrictEqual(d.feed({ e: 'other' }, 100), [{ type: 'disarm' }]);
  assert.deepStrictEqual(d.deadline(400), []);
  assert.deepStrictEqual(d.feed({ e: 'up' }, 900), []);
  assert.deepStrictEqual(d.feed({ e: 'down' }, 1000)[0].type, 'arm');   // 다음 누름은 다시 됨
});

test('other key while listening cancels (typing a shortcut)', () => {
  const d = new HoldDetector(400);
  d.feed({ e: 'down' }, 0); d.deadline(400);
  assert.deepStrictEqual(d.feed({ e: 'other' }, 700), [{ type: 'cancelled' }]);
  assert.deepStrictEqual(d.feed({ e: 'up' }, 900), []);
});

test('esc always reported, and cancels a hold', () => {
  const d = new HoldDetector(400);
  assert.deepStrictEqual(d.feed({ e: 'esc' }, 0), [{ type: 'esc' }]);
  d.feed({ e: 'down' }, 10); d.deadline(410);
  assert.deepStrictEqual(d.feed({ e: 'esc' }, 500), [{ type: 'cancelled' }, { type: 'esc' }]);
});

test('key choices map to virtual key codes', () => {
  assert.strictEqual(KEYS.Alt, 0xA4);
  assert.strictEqual(KEYS.RightCtrl, 0xA3);
  assert.ok(Object.values(KEYS).every(Number.isInteger));
});
