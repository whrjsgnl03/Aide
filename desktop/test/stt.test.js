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
