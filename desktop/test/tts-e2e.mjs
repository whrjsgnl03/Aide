// CI(윈도우): 내장 목소리 끝까지 — localvoice.js 로 모델을 진짜로 받고(sha256 확인), aide-core 에 tts 를 보내 wav 가 나오는지.
// 사용: node tts-e2e.mjs <aide-core.exe> <onnxruntime.dll> <모델 폴더>
import { spawn } from 'node:child_process';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const lv = require('../localvoice.js');
const [core, lib, dir] = process.argv.slice(2);

let t = Date.now(), last = 0;
await lv.download(dir, { onProgress: p => { if (p.done - last > 50e6 || p.done === p.total) { last = p.done; console.log(`model ${Math.round(p.done / 1e6)}/${Math.round(p.total / 1e6)} MB`); } } });
console.log(`model ready in ${((Date.now() - t) / 1000).toFixed(1)}s`, lv.status(dir));
if (!lv.status(dir).ready) throw new Error('model not ready');

const out = path.join(os.tmpdir(), 'aide-tts-e2e');
const child = spawn(core, [], { env: { ...process.env, AIDE_ORT_LIB: lib, AIDE_TTS_DIR: dir, AIDE_TTS_OUT: out, AIDE_LANG: 'ko',
  AIDE_STORE: path.join(os.tmpdir(), 'aide-tts-e2e-conv.json') }, stdio: ['pipe', 'pipe', 'inherit'] });
let buf = '';
const results = {};
child.stdout.on('data', d => {
  buf += d; let i;
  while ((i = buf.indexOf('\n')) >= 0) { const l = buf.slice(0, i).trim(); buf = buf.slice(i + 1); try { const m = JSON.parse(l); if (m.t === 'tts') results[m.id] = m; } catch {} }
});
const ask = (id, text, voice, lang) => child.stdin.write(JSON.stringify({ t: 'tts', id, text, voice, lang }) + '\n');
t = Date.now();
ask('ko', '안녕하세요. 저는 에이드예요.', 'F1', 'ko');
ask('en', "Hi, I'm Aide.", 'M2', 'en');
for (let i = 0; i < 240 && Object.keys(results).length < 2; i++) await new Promise(r => setTimeout(r, 500));
child.kill();
console.log(JSON.stringify(results), `${((Date.now() - t) / 1000).toFixed(1)}s for 2 sentences (incl. engine load)`);
for (const id of ['ko', 'en']) {
  const m = results[id];
  if (!m || !m.file) throw new Error(`no wav for ${id}: ${JSON.stringify(m)}`);
  const size = fs.statSync(m.file).size;
  const wav = fs.readFileSync(m.file);
  if (wav.toString('ascii', 0, 4) !== 'RIFF' || size < 44 + 24000) throw new Error(`bad wav ${id} ${size}`);
  let peak = 0; for (let o = 44; o < wav.length; o += 2) peak = Math.max(peak, Math.abs(wav.readInt16LE(o)));
  console.log(`${id}: ${size} bytes, ${((size - 44) / 2 / 44100).toFixed(2)}s @44.1k?, peak ${peak}`);
  if (peak < 1000) throw new Error(`silent wav ${id}`);
}
console.log('tts e2e ok');
