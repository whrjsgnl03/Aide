const test = require('node:test');
const assert = require('node:assert');
const { svg } = require('../ui/drawshapes');
const { DrawController } = require('../drawctl');

test('shapes become svg, screen pixels scaled to window units', () => {
  assert.match(svg({ type: 'box', rect: [100, 50, 40, 20], color: 'red' }, 0.5), /<rect x="50" y="25" width="20" height="10"[^>]*stroke="#ff4d5e"/);
  assert.match(svg({ type: 'highlight', rect: [0, 0, 10, 10] }), /fill="#ffd23f" fill-opacity/);
  assert.match(svg({ type: 'text', at: [5, 5], text: '<b>' }), /&lt;b&gt;/);
  assert.match(svg({ type: 'number', at: [5, 5], n: 2, color: 'blue' }), />2<\/text>/);
  assert.match(svg({ type: 'arrow', from: [0, 0], to: [100, 0] }), /<line x1="0" y1="0" x2="100" y2="0"/);
  assert.strictEqual(svg({ type: 'nope' }), '');
});

test('controller keeps drawings until cleared, per target', () => {
  const sent = [], shown = {};
  const fakeWin = name => ({ send: d => sent.push([name, d]), show: v => { shown[name] = v; } });
  const c = new DrawController({ screen: fakeWin('screen'), board: fakeWin('board') });
  c.onCore({ t: 'draw', target: 'board', clear: true, shapes: [{ type: 'box', rect: [0, 0, 1, 1] }] });
  assert.strictEqual(shown.board, true);
  c.onCore({ t: 'ask', id: 'x', text: '다음 질문' });            // 새 질문으로는 안 지운다 (맥 #63)
  assert.strictEqual(shown.board, true);
  c.onCore({ t: 'draw', target: 'board', clear: true, shapes: [] });
  assert.strictEqual(shown.board, false);
  c.onCore({ t: 'draw', target: 'screen', clear: false, shapes: [{ type: 'circle', center: [1, 1], radius: 3 }] });
  assert.strictEqual(shown.screen, true);
  c.clearAll();
  assert.strictEqual(shown.screen, false);
  assert.deepStrictEqual(sent.at(-1), ['screen', { clear: true, shapes: [] }]);
});
