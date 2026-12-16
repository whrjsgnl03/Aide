const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs'); const os = require('node:os'); const path = require('node:path'); const crypto = require('node:crypto');
const lv = require('../localvoice');

const sha = b => crypto.createHash('sha256').update(b).digest('hex');
const A = Buffer.from('onnx-bytes-'.repeat(50)), B = Buffer.from('{"style":1}');
const files = [['onnx/a.onnx', A.length, sha(A)], ['voice_styles/F1.json', B.length, sha(B)]];
const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'aide-lv-'));
function fakeGet(map, calls = []) {
  return async function* (url) { calls.push(url); const b = map[url.split('/resolve/x/')[1]]; for (let i = 0; i < b.length; i += 100) yield b.subarray(i, i + 100); };
}

test('모델 목록: 맥판과 같은 고정 리비전 17개 파일, 모두 크기·sha256 이 있다', () => {
  assert.equal(lv.FILES.length, 17);
  assert.match(lv.BASE, /huggingface\.co\/Supertone\/supertonic-3\/resolve\/724fb5abbf5502583fb520898d45929e62f02c0b$/);
  for (const [p, size, h] of lv.FILES) { assert.ok(p && size > 0); assert.match(h, /^[0-9a-f]{64}$/); }
  assert.ok(lv.totalBytes() > 390e6 && lv.totalBytes() < 410e6);
});

test('받기: 파일마다 확인하고 다 받으면 준비됨, 진행률을 알린다', async () => {
  const dir = tmp(), prog = [];
  assert.equal(lv.status(dir, files).ready, false);
  await lv.download(dir, { files, base: 'https://h/resolve/x', get: fakeGet({ 'onnx/a.onnx': A, 'voice_styles/F1.json': B }), onProgress: p => prog.push(p) });
  assert.deepEqual(fs.readFileSync(path.join(dir, 'onnx/a.onnx')), A);
  assert.equal(lv.status(dir, files).ready, true);
  assert.equal(prog.at(-1).done, A.length + B.length);
  assert.equal(prog.at(-1).total, A.length + B.length);
});

test('받기: 해시가 다르면 실패하고 그 파일을 남기지 않는다', async () => {
  const dir = tmp();
  const bad = Buffer.from(A); bad[3] ^= 1;
  await assert.rejects(lv.download(dir, { files, base: 'https://h/resolve/x', get: fakeGet({ 'onnx/a.onnx': bad, 'voice_styles/F1.json': B }) }), /sha256/);
  assert.equal(fs.existsSync(path.join(dir, 'onnx/a.onnx')), false);
  assert.equal(fs.existsSync(path.join(dir, 'onnx/a.onnx.part')), false);
  assert.equal(lv.status(dir, files).ready, false);
});

test('받기: 이미 받은 파일은 건너뛴다 (끊겼다가 다시 받을 때)', async () => {
  const dir = tmp(), calls = [];
  fs.mkdirSync(path.join(dir, 'onnx'), { recursive: true }); fs.writeFileSync(path.join(dir, 'onnx/a.onnx'), A);
  await lv.download(dir, { files, base: 'https://h/resolve/x', get: fakeGet({ 'voice_styles/F1.json': B }, calls) });
  assert.deepEqual(calls, ['https://h/resolve/x/voice_styles/F1.json']);
  assert.equal(lv.status(dir, files).ready, true);
});

test('목소리 설정값: "aide:F1" 은 내장 목소리, 그 밖은 OS 목소리', () => {
  assert.equal(lv.builtinVoice('aide:M3'), 'M3');
  assert.equal(lv.builtinVoice('aide:X9'), null);
  assert.equal(lv.builtinVoice('Microsoft Heami'), null);
  assert.equal(lv.builtinVoice(''), null);
});
