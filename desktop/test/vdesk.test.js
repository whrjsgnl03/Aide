const test = require('node:test');
const assert = require('node:assert');
const { DeskQuery, hwndOf } = require('../vdesk');

function fakeHelper() {
  const sent = [];
  return { sent, write: l => sent.push(l) };
}

test('지금 데스크톱에 있는지 도우미에게 묻고 답을 받는다', async () => {
  const h = fakeHelper(); const q = new DeskQuery(() => h);
  const p = q.here('12345');
  assert.match(h.sent[0], /^desk 1 12345\n$/);
  q.onLine({ e: 'desk', id: 1, here: false });
  assert.equal(await p, false);
});

test('도우미가 없거나 답이 늦으면 "여기 있다"로 본다 (예전처럼 그냥 띄움)', async () => {
  assert.equal(await new DeskQuery(() => null).here('1'), true);
  const q = new DeskQuery(() => fakeHelper(), { timeoutMs: 20 });
  assert.equal(await q.here('1'), true);
});

test('여러 질문의 답이 섞여도 번호로 맞춘다', async () => {
  const h = fakeHelper(); const q = new DeskQuery(() => h);
  const a = q.here('1'), b = q.here('2');
  q.onLine({ e: 'desk', id: 2, here: true });
  q.onLine({ e: 'desk', id: 1, here: false });
  assert.deepEqual([await a, await b], [false, true]);
});

test('창 핸들 버퍼를 10진수 문자열로', () => {
  const b = Buffer.alloc(8); b.writeBigUInt64LE(0x40a3cn);
  assert.equal(hwndOf({ getNativeWindowHandle: () => b }), String(0x40a3c));
  const b4 = Buffer.alloc(4); b4.writeUInt32LE(77);
  assert.equal(hwndOf({ getNativeWindowHandle: () => b4 }), '77');
});
