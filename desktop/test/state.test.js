const test = require('node:test');
const assert = require('node:assert');
const { reduce, initial, renderText } = require('../ui/state');

const run = (...msgs) => msgs.reduce(reduce, initial());

test('history fills the chat', () => {
  const s = run({ t: 'history', messages: [{ id: 'a', role: 'user', text: '안녕' }, { id: 'b', role: 'assistant', text: '반가워요' }] });
  assert.deepStrictEqual(s.messages.map(m => [m.role, m.text]), [['user', '안녕'], ['assistant', '반가워요']]);
  assert.strictEqual(s.busyId, null);
});

test('ask → thinking → streaming → done', () => {
  let s = run({ t: 'ask', id: 'q1', text: '2+3?' });
  assert.strictEqual(s.busyId, 'q1');
  assert.deepStrictEqual(s.messages.at(-1), { id: 'q1', role: 'assistant', text: '', phase: 'thinking' });
  s = reduce(s, { t: 'status', id: 'q1', phase: 'working' });
  assert.strictEqual(s.messages.at(-1).phase, 'working');
  s = reduce(s, { t: 'delta', id: 'q1', text: '5' });
  s = reduce(s, { t: 'delta', id: 'q1', text: '5예요' });       // delta 는 지금까지의 답 전체
  assert.strictEqual(s.messages.at(-1).text, '5예요');
  s = reduce(s, { t: 'done', id: 'q1', text: '5예요.' });
  assert.deepStrictEqual(s.messages.at(-1), { id: 'q1', role: 'assistant', text: '5예요.', phase: null });
  assert.strictEqual(s.busyId, null);
  assert.deepStrictEqual(s.messages.map(m => m.role), ['user', 'assistant']);
});

test('error ends the turn and shows on that answer', () => {
  const s = run({ t: 'ask', id: 'q1', text: 'x' }, { t: 'error', id: 'q1', message: 'Claude를 찾을 수 없어요' });
  assert.deepStrictEqual(s.messages.at(-1), { id: 'q1', role: 'error', text: 'Claude를 찾을 수 없어요', phase: null });
  assert.strictEqual(s.busyId, null);
});

test('busy drops the question that was not taken', () => {
  let s = run({ t: 'ask', id: 'q1', text: '하나' });
  s = reduce(s, { t: 'ask', id: 'q2', text: '둘' });
  s = reduce(s, { t: 'busy', id: 'q2' });
  assert.deepStrictEqual(s.messages.map(m => m.text), ['하나', '']);
  assert.strictEqual(s.busyId, 'q1');
  assert.ok(s.notice);
});

test('core error without id is a notice', () => {
  const s = run({ t: 'error', id: '', message: 'core: boom' });
  assert.strictEqual(s.notice, 'core: boom');
  assert.strictEqual(s.messages.length, 0);
});

test('renderText escapes HTML and does light markdown', () => {
  assert.strictEqual(renderText('<b>x</b>'), '&lt;b&gt;x&lt;/b&gt;');
  assert.strictEqual(renderText('**굵게** 와 `코드`'), '<strong>굵게</strong> 와 <code>코드</code>');
  assert.strictEqual(renderText('a\nb'), 'a<br>b');
  assert.strictEqual(renderText('```\nlet x = 1 < 2\n```'), '<pre><code>let x = 1 &lt; 2</code></pre>');
});

test('stopping keeps the partial answer and adds a small note', () => {
  const s = run({ t: 'ask', id: 'q1', text: 'x' }, { t: 'delta', id: 'q1', text: '반쯤 쓴 답' }, { t: 'error', id: 'q1', message: '멈췄어요.' });
  assert.deepStrictEqual(s.messages.at(-1), { id: 'q1', role: 'assistant', text: '반쯤 쓴 답', phase: null, note: '멈췄어요.' });
  assert.strictEqual(s.busyId, null);
});

test('turn from the core (schedule, routine, undo) shows like a question', () => {
  let s = reduce(initial(), { t: 'turn', id: 'sched-1', text: '⏰ 메일 정리' });
  assert.strictEqual(s.busyId, 'sched-1');
  assert.deepStrictEqual(s.messages.map(m => [m.role, m.text, m.phase]), [['user', '⏰ 메일 정리', null], ['assistant', '', 'thinking']]);
  s = reduce(s, { t: 'done', id: 'sched-1', text: '정리했어요' });
  assert.strictEqual(s.busyId, null);
});

test('reminder is its own line', () => {
  const s = reduce(initial(), { t: 'remind', text: '물 마시기', late: true });
  assert.strictEqual(s.messages.length, 1);
  assert.strictEqual(s.messages[0].role, 'remind');
  assert.strictEqual(s.messages[0].text, '물 마시기');
  assert.strictEqual(s.messages[0].late, true);
});
