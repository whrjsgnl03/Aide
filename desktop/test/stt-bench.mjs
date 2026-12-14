// CI(윈도우) 받아쓰기 속도 비교: node test/stt-bench.mjs <폴더> — 폴더/<bin 이름>/whisper-server.exe, 폴더/models/<모델>.bin
// 조합마다 서버를 띄워 같은 녹음을 3번 받아쓰고 (두 번째·세 번째 평균) 시간과 받아쓴 글을 표로.
import { createRequire } from 'node:module';
import fs from 'node:fs';
import path from 'node:path';
const require = createRequire(import.meta.url);
const { Whisper } = require('../stt.js');
const dir = process.argv[2];
const clips = { memo: fs.readFileSync(new URL('./fixtures/ko-memo.wav', import.meta.url)), wake: fs.readFileSync(new URL('./fixtures/ko-wake.wav', import.meta.url)) };
const bins = fs.readdirSync(dir).filter(d => fs.existsSync(path.join(dir, d, 'whisper-server.exe')));
const models = fs.readdirSync(path.join(dir, 'models')).filter(f => f.endsWith('.bin'));
const variants = {
  greedy: ['-bs', '1', '-bo', '1', '-nt'],
  'greedy+fa': ['-bs', '1', '-bo', '1', '-nt', '-fa'],
  'greedy+fa+ac768': ['-bs', '1', '-bo', '1', '-nt', '-fa', '-ac', '768'],
  'greedy+ac768': ['-bs', '1', '-bo', '1', '-nt', '-ac', '768'],
};
const only = process.env.BENCH_ONLY ? new RegExp(process.env.BENCH_ONLY) : null;
const rows = [];
for (const bin of bins) for (const model of models) for (const [vn, args] of Object.entries(variants)) for (const threads of [4]) {
  const name = `${bin} ${model.replace('.bin', '')} ${vn} t${threads}`;
  if (only && !only.test(name)) continue;
  const w = new Whisper({ exe: path.join(dir, bin, 'whisper-server.exe'), model: path.join(dir, 'models', model), lang: 'ko', args, threads });
  try {
    let t = Date.now(); await w.start(); const boot = Date.now() - t;
    const out = {};
    for (const [cn, wav] of Object.entries(clips)) {
      const ms = []; let text = '';
      for (let i = 0; i < 3; i++) { t = Date.now(); text = await w.transcribe(wav); ms.push(Date.now() - t); }
      out[cn] = { warm: Math.round((ms[1] + ms[2]) / 2), first: ms[0], text };
    }
    const row = { name, boot, memo: out.memo.warm, wake: out.wake.warm, memoText: out.memo.text, wakeText: out.wake.text };
    rows.push(row); console.log(JSON.stringify(row));
  } catch (e) { console.log(JSON.stringify({ name, error: e.message })); }
  w.stop(); await new Promise(r => setTimeout(r, 300));
}
rows.sort((a, b) => a.memo - b.memo);
console.log('\n== 빠른 순 (memo 따뜻할 때 ms / wake ms) ==');
for (const r of rows) console.log(`${String(r.memo).padStart(6)} ${String(r.wake).padStart(6)}  ${r.name}  | ${r.memoText} | ${r.wakeText}`);
