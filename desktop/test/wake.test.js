const test = require('node:test');
const assert = require('node:assert');
const { SpeechSegmenter } = require('../ui/segmenter');

const FR = 1600;   // 0.1초 (16kHz)
const frame = amp => Float32Array.from({ length: FR }, (_, i) => amp * Math.sin(i / 3));
function run(seg, plan) {   // plan: [[amp, frames], …]
  const out = [];
  for (const [amp, n] of plan) for (let i = 0; i < n; i++) { const s = seg.feed(frame(amp)); if (s) out.push(s); }
  return out;
}

test('speech between silences becomes one segment with pre-roll', () => {
  const seg = new SpeechSegmenter();
  const out = run(seg, [[0.002, 30], [0.2, 15], [0.002, 12]]);
  assert.strictEqual(out.length, 1);
  const secs = out[0].samples.length / 16000;
  assert.ok(secs >= 1.5 + 0.5 && secs <= 1.5 + 0.85 + 1.0 + 0.05, `길이 ${secs}`);   // 말 + 앞 여유 + 끝 침묵
  assert.ok(out[0].peak > 0.15);
});

test('short clicks and steady quiet are ignored', () => {
  const seg = new SpeechSegmenter();
  assert.deepStrictEqual(run(seg, [[0.002, 20], [0.3, 2], [0.002, 20], [0.003, 50]]), []);
});

test('noise floor adapts: steady fan noise is not speech, louder voice over it is', () => {
  const seg = new SpeechSegmenter();
  assert.deepStrictEqual(run(seg, [[0.03, 80]]), []);                  // 선풍기 소리 8초
  assert.strictEqual(run(seg, [[0.25, 12], [0.03, 12]]).length, 1);
});

test('very long talking is cut at max length', () => {
  const seg = new SpeechSegmenter({ maxSeconds: 3 });
  const out = run(seg, [[0.002, 10], [0.2, 40]]);
  assert.ok(out.length >= 1 && out[0].samples.length / 16000 <= 3.9);
});

test('reset drops what was collected', () => {
  const seg = new SpeechSegmenter();
  run(seg, [[0.002, 10], [0.2, 8]]);
  seg.reset();
  assert.deepStrictEqual(run(seg, [[0.002, 15]]), []);
});
