// 내장 목소리(Supertonic 3) 모델 받기 — 설치 파일을 키우지 않으려고 처음 켤 때 Hugging Face 에서 받는다.
// 맥판(scripts/fetch-supertonic.sh)과 같은 고정 리비전, 파일마다 크기·sha256 확인. Aide 서버는 없다.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const BASE = 'https://huggingface.co/Supertone/supertonic-3/resolve/724fb5abbf5502583fb520898d45929e62f02c0b';
const VOICES = ['F1', 'F2', 'F3', 'F4', 'F5', 'M1', 'M2', 'M3', 'M4', 'M5'];
// [경로, 크기, sha256] — onnx 4개의 sha256 은 Hugging Face LFS oid 와 같음을 확인함
const FILES = [
  ['onnx/duration_predictor.onnx', 3700147, 'c3eb91414d5ff8a7a239b7fe9e34e7e2bf8a8140d8375ffb14718b1c639325db'],
  ['onnx/text_encoder.onnx', 36416150, 'c7befd5ea8c3119769e8a6c1486c4edc6a3bc8365c67621c881bbb774b9902ff'],
  ['onnx/vector_estimator.onnx', 256534781, '883ac868ea0275ef0e991524dc64f16b3c0376efd7c320af6b53f5b780d7c61c'],
  ['onnx/vocoder.onnx', 101424195, '085de76dd8e8d5836d6ca66826601f615939218f90e519f70ee8a36ed2a4c4ba'],
  ['onnx/tts.json', 8253, '42078d3aef1cd43ab43021f3c54f47d2d75ceb4e75f627f118890128b06a0d09'],
  ['onnx/unicode_indexer.json', 277676, '9bf7346e43883a81f8645c81224f786d43c5b57f3641f6e7671a7d6c493cb24f'],
  ['LICENSE', 15007, '0d944a9110fed9a9602d60e0423a272903e7bd21ab060490774efc77c2275e9f'],
  ['voice_styles/F1.json', 292046, 'bbdec6ee00231c2c742ad05483df5334cab3b52fda3ba38e6a07059c4563dbc2'],
  ['voice_styles/F2.json', 292423, '7c722c6a72707b1a77f035d67f0d1351ba187738e06f7683e8c72b1df3477fc6'],
  ['voice_styles/F3.json', 290794, '12f6ef2573baa2defa1128069cb59f203e3ab67c92af77b42df8a0e3a2f7c6ab'],
  ['voice_styles/F4.json', 291808, 'c2fa764c1225a76dfc3e2c73e8aa4f70d9ee48793860eb34c295fff01c2e032b'],
  ['voice_styles/F5.json', 291479, '45966e73316415626cf41a7d1c6f3b4c70dbc1ba2bee5c1978ef0ce33244fc8d'],
  ['voice_styles/M1.json', 291748, 'e35604687f5d23694b8e91593a93eec0e4eca6c0b02bb8ed69139ab2ea6b0a5b'],
  ['voice_styles/M2.json', 292055, 'b76cbf62bac707c710cf0ae5aba5e31eea1a6339a9734bfae33ab98499534a50'],
  ['voice_styles/M3.json', 290198, 'ea1ac35ccb91b0d7ecad533a2fbd0eec10c91513d8951e3b25fbba99954e159b'],
  ['voice_styles/M4.json', 291522, 'ca8eefad4fcd989c9379032ff3e50738adc547eeb5e221b82593a6d7b3bac303'],
  ['voice_styles/M5.json', 291469, 'dd22b92740314321f8ae11c5e87f8dd60d060f15dd3a632b5adf77f471f77af2'],
];

const totalBytes = (files = FILES) => files.reduce((n, f) => n + f[1], 0);
const sizeOk = (file, size) => { try { return fs.statSync(file).size === size; } catch { return false; } };

/** 다 받아져 있나 (크기로 빠르게 — 해시는 받을 때 확인함) */
function status(dir, files = FILES) {
  const missing = files.filter(([p, size]) => !sizeOk(path.join(dir, p), size)).map(f => f[0]);
  return { ready: missing.length === 0, missing, total: totalBytes(files) };
}

/** 기본 받기: Electron/Node fetch 의 본문을 조각으로 */
async function* fetchChunks(url) {
  const r = await fetch(url, { redirect: 'follow' });
  if (!r.ok || !r.body) throw new Error(`HTTP ${r.status} ${url}`);
  for await (const c of r.body) yield Buffer.from(c);
}

/** 빠진 파일만 받는다. 파일마다 .part 로 받고 크기·sha256 이 맞을 때만 제자리로 */
async function download(dir, { files = FILES, base = BASE, get = fetchChunks, onProgress = () => {} } = {}) {
  const total = totalBytes(files);
  let done = 0;
  for (const [p, size, hash] of files) {
    const dest = path.join(dir, p);
    if (sizeOk(dest, size)) { done += size; onProgress({ done, total, file: p }); continue; }
    fs.mkdirSync(path.dirname(dest), { recursive: true });
    const part = dest + '.part', h = crypto.createHash('sha256');
    const out = fs.openSync(part, 'w');
    let got = 0;
    try {
      for await (const c of get(`${base}/${p}`)) {
        fs.writeSync(out, c); h.update(c); got += c.length; done += c.length;
        onProgress({ done, total, file: p });
      }
    } catch (e) { fs.closeSync(out); fs.rmSync(part, { force: true }); throw e; }
    fs.closeSync(out);
    const digest = h.digest('hex');
    if (got !== size || digest !== hash) {
      fs.rmSync(part, { force: true });
      throw new Error(`sha256/size mismatch: ${p}`);
    }
    fs.renameSync(part, dest);
  }
  onProgress({ done: total, total, file: null });
}

/** 목소리 설정값 "aide:F1" → "F1" (내장 목소리), 아니면 null (OS 목소리) */
function builtinVoice(v) {
  const m = /^aide:([FM][1-5])$/.exec(v || '');
  return m && VOICES.includes(m[1]) ? m[1] : null;
}

module.exports = { BASE, FILES, VOICES, totalBytes, status, download, builtinVoice };
