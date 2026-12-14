// CI(윈도우): 진짜 whisper-server 로 한국어 받아쓰기 — 처음(모델 올리기 포함)과 두 번째(떠 있는 서버) 시간
import { createRequire } from 'node:module';
import fs from 'node:fs';
const require = createRequire(import.meta.url);
const { Whisper } = require('../stt.js');
const dir = process.argv[2];
const w = new Whisper({ exe: `${dir}/whisper-server.exe`, model: `${dir}/ggml-model.bin`, lang: 'ko', log: () => {} });
const wav = fs.readFileSync(new URL('./fixtures/ko-memo.wav', import.meta.url));
let t = Date.now(); await w.start(); const boot = Date.now() - t;
t = Date.now(); const a = await w.transcribe(wav); const first = Date.now() - t;
t = Date.now(); const b = await w.transcribe(wav); const second = Date.now() - t;
w.stop();
console.log(JSON.stringify({ boot, first, second, a, b }));
if (!a.includes('메모장')) { console.error('expected 메모장'); process.exit(1); }
