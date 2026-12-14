const test = require('node:test');
const assert = require('node:assert');
const http = require('node:http');
const { Whisper, cleanText } = require('../stt');
const { encodeWav } = require('../ui/wav');

test('cleanText drops whisper noise tags and silence hallucinations', () => {
  assert.strictEqual(cleanText('  메모장 열어 줘. '), '메모장 열어 줘.');
  assert.strictEqual(cleanText('[음악] 안녕 (박수)'), '안녕');
  assert.strictEqual(cleanText('시청해 주셔서 감사합니다.'), '');
  assert.strictEqual(cleanText('감사합니다.'), '');
  assert.strictEqual(cleanText('[BLANK_AUDIO]'), '');
  assert.strictEqual(cleanText('Thank you.'), '');
  assert.strictEqual(cleanText('도와줘서 감사합니다 오늘 일정 알려 줘'), '도와줘서 감사합니다 오늘 일정 알려 줘');
});

test('encodeWav makes 16-bit mono PCM with a proper header', () => {
  const wav = encodeWav(new Float32Array([0, 1, -1, 0.5]), 16000);
  const b = Buffer.from(wav);
  assert.strictEqual(b.toString('ascii', 0, 4), 'RIFF');
  assert.strictEqual(b.toString('ascii', 8, 12), 'WAVE');
  assert.strictEqual(b.readUInt32LE(24), 16000);
  assert.strictEqual(b.readUInt16LE(34), 16);
  assert.strictEqual(b.readUInt32LE(40), 8);
  assert.deepStrictEqual([b.readInt16LE(44), b.readInt16LE(46), b.readInt16LE(48)], [0, 32767, -32768]);
});

test('transcribe posts the wav to whisper-server and cleans the answer', async () => {
  let got = '';
  const srv = http.createServer((req, res) => {
    const chunks = []; req.on('data', c => chunks.push(c));
    req.on('end', () => { got = Buffer.concat(chunks).toString('latin1'); res.end(JSON.stringify({ text: ' [음악] 메모장 열어 줘\n' })); });
  }).listen(0, '127.0.0.1');
  await new Promise(r => srv.once('listening', r));
  const w = new Whisper({ url: `http://127.0.0.1:${srv.address().port}`, lang: 'ko' });
  const text = await w.transcribe(encodeWav(new Float32Array(1600), 16000));
  srv.close();
  assert.strictEqual(text, '메모장 열어 줘');
  assert.match(got, /name="file"; filename="voice.wav"/);
  assert.match(got, /name="language"\r\n\r\nko/);
  assert.match(got, /RIFF/);
});

// 받아쓰기는 오디오 15초 창(-ac 768)으로 빠르게 돈다 → 긴 녹음은 조용한 곳에서 잘라 차례로
const { splitWav, MAX_CLIP } = require('../stt');
test('long recordings are split at the quietest moment, short ones are left alone', () => {
  const rate = 16000, tone = n => Float32Array.from({ length: n }, (_, i) => 0.3 * Math.sin(i / 5));
  const short = Buffer.from(encodeWav(tone(rate * 5), rate));
  assert.deepStrictEqual(splitWav(short).map(b => b.length), [short.length]);
  // 13초 말 + 0.5초 조용 + 10초 말 → 조용한 곳에서 둘로
  const s = new Float32Array(rate * 23.5); s.set(tone(rate * 13)); s.set(tone(rate * 10), rate * 13.5);
  const parts = splitWav(Buffer.from(encodeWav(s, rate)));
  assert.strictEqual(parts.length, 2);
  const secs = parts.map(b => b.readUInt32LE(40) / 2 / rate);
  assert.ok(secs[0] > 13 && secs[0] < 13.5, `cut in the pause, got ${secs[0]}`);
  assert.ok(Math.abs(secs[0] + secs[1] - 23.5) < 0.01, 'nothing lost');
  for (const p of parts) { assert.strictEqual(p.toString('ascii', 0, 4), 'RIFF'); assert.ok(p.readUInt32LE(40) / 2 / rate <= MAX_CLIP); }
  // 쉬는 곳이 없는 40초 → 14.5초 넘지 않는 조각 셋
  const long = splitWav(Buffer.from(encodeWav(tone(rate * 40), rate)));
  assert.strictEqual(long.length, 3);
});

test('a long recording is transcribed piece by piece and joined', async () => {
  const bodies = [];
  const srv = http.createServer((req, res) => {
    const chunks = []; req.on('data', c => chunks.push(c));
    req.on('end', () => { bodies.push(1); res.end(JSON.stringify({ text: bodies.length === 1 ? '첫째 조각' : '둘째 조각' })); });
  }).listen(0, '127.0.0.1');
  await new Promise(r => srv.once('listening', r));
  const w = new Whisper({ url: `http://127.0.0.1:${srv.address().port}`, lang: 'ko' });
  const rate = 16000, s = new Float32Array(rate * 23.5);
  for (let i = 0; i < rate * 13; i++) s[i] = 0.3 * Math.sin(i / 5);
  for (let i = rate * 13.5; i < s.length; i++) s[i] = 0.3 * Math.sin(i / 5);
  const text = await w.transcribe(encodeWav(s, rate));
  srv.close();
  assert.strictEqual(text, '첫째 조각 둘째 조각');
  assert.strictEqual(bodies.length, 2);
});
