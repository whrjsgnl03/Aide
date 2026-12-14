// aide-win.exe 를 진짜 윈도우에서 MCP 로 불러 보는 시험 (CI: windows-app.yml)
// node e2e.mjs <aide-win.exe 경로>
import { spawn, execFileSync } from 'node:child_process';
import { createInterface } from 'node:readline';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import assert from 'node:assert/strict';

const exe = process.argv[2];
const here = path.dirname(fileURLToPath(import.meta.url));
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let failed = 0;
async function step(name, fn) {
  const t = Date.now();
  try { await fn(); console.log(`ok   ${name} (${Date.now() - t}ms)`); }
  catch (e) { failed++; console.log(`FAIL ${name}: ${e.message}`); }
}

const srv = spawn(exe, [], { stdio: ['pipe', 'pipe', 'inherit'] });
const waiting = new Map();
createInterface({ input: srv.stdout }).on('line', (l) => {
  const m = JSON.parse(l);
  waiting.get(m.id)?.(m);
  waiting.delete(m.id);
});
let nextId = 1;
function rpc(method, params = {}) {
  const id = nextId++;
  return new Promise((res, rej) => {
    const t = setTimeout(() => rej(new Error(`${method} 응답 없음`)), 20000);
    waiting.set(id, (m) => { clearTimeout(t); res(m); });
    srv.stdin.write(JSON.stringify({ jsonrpc: '2.0', id, method, params }) + '\n');
  });
}
async function call(name, args = {}, expectError = false) {
  const m = await rpc('tools/call', { name, arguments: args });
  const r = m.result;
  const text = r.content.find((c) => c.type === 'text')?.text ?? '';
  if (!expectError) assert.equal(r.isError, false, `${name} 실패: ${text}`);
  return { text, r };
}
const ref = (text, re) => {
  const m = text.match(re);
  assert.ok(m, `못 찾음 ${re} in:\n${text}`);
  return m[1];
};

const form = spawn('powershell', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path.join(here, 'form.ps1')], { stdio: 'ignore' });
let hwnd;

await step('initialize', async () => {
  const m = await rpc('initialize', { protocolVersion: '2025-06-18' });
  assert.equal(m.result.serverInfo.name, 'aide-win');
});
await step('tools/list 13개', async () => {
  const m = await rpc('tools/list');
  const names = m.result.tools.map((t) => t.name);
  assert.equal(names.length, 13, names.join(','));
  assert.ok(names.includes('win_read') && names.includes('win_batch'));
});
await step('시험 창 찾기 (win_windows)', async () => {
  for (let i = 0; i < 60 && !hwnd; i++) {
    const { text } = await call('win_windows', { app: 'Aide Test Window' });
    if (text.startsWith('[')) hwnd = JSON.parse(text)[0].hwnd;
    else await sleep(250);
  }
  assert.ok(hwnd, '창이 안 뜸');
});
let snap, read;
await step('win_read (interactive)', async () => {
  read = (await call('win_read', { hwnd })).text;
  console.log(read.split('\n').slice(0, 12).join('\n'));
  snap = ref(read, /snapshot_id: (s\d+)/);
  ref(read, /(e\d+) button "Press me"/);
  ref(read, /(e\d+) edit/);
});
await step('win_set_value 한글 + 다시 읽기', async () => {
  const e = ref(read, /(e\d+) edit/);
  await call('win_set_value', { snapshot_id: snap, ref: e, text: '안녕 윈도우 ✓' });
  const again = (await call('win_read', { hwnd, find: 'edit' })).text;
  assert.match(again, /안녕 윈도우 ✓/);
});
await step('win_press 버튼 → 창 제목 바뀜', async () => {
  const b = ref(read, /(e\d+) button "Press me"/);
  await call('win_press', { snapshot_id: snap, ref: b });
  await sleep(300);
  const { text } = await call('win_windows', { app: 'Clicked' });
  assert.ok(text.startsWith('[') && JSON.parse(text)[0].hwnd === hwnd, text);
});
await step('win_press 체크 상자 → [켜짐]', async () => {
  const fresh = (await call('win_read', { hwnd })).text;
  const s = ref(fresh, /snapshot_id: (s\d+)/);
  const c = ref(fresh, /(e\d+) checkbox "Toggle me"/);
  await call('win_press', { snapshot_id: s, ref: c });
  const after = (await call('win_read', { hwnd, find: 'Toggle' })).text;
  assert.match(after, /\[켜짐\]/);
});
await step('win_batch 두 단계', async () => {
  const fresh = (await call('win_read', { hwnd })).text;
  const s = ref(fresh, /snapshot_id: (s\d+)/), e = ref(fresh, /(e\d+) edit/);
  const { text } = await call('win_batch', { steps: [
    { tool: 'win_set_value', args: { snapshot_id: s, ref: e, text: 'A' } },
    { tool: 'win_set_value', args: { snapshot_id: s, ref: e, text: 'B', append: true } },
  ] });
  assert.match(text, /2\. win_set_value/);
  assert.match((await call('win_read', { hwnd, find: 'edit' })).text, /"AB"/);
});
await step('win_batch 실패하면 멈춤', async () => {
  const { r, text } = await call('win_batch', { steps: [{ tool: 'win_press', args: { snapshot_id: 's999', ref: 'e1' } }, { tool: 'win_apps' }] }, true);
  assert.equal(r.isError, true);
  assert.match(text, /1단계에서 멈췄어요/);
});
await step('win_scroll 목록', async () => {
  const fresh = (await call('win_read', { hwnd })).text;
  const s = ref(fresh, /snapshot_id: (s\d+)/), l = ref(fresh, /(e\d+) listitem "Row 1"/);
  const { text } = await call('win_scroll', { snapshot_id: s, ref: l, direction: 'down', amount: 10 });
  assert.match(text, /스크롤했어요/);
});
await step('win_read full 에 창 제목 글', async () => {
  const { text } = await call('win_read', { hwnd, scope: 'full', max_elements: 400 });
  assert.match(text, /Row 1/);
});
await step('없는 스냅샷 → 친절한 오류', async () => {
  const { r, text } = await call('win_press', { snapshot_id: 's999', ref: 'e1' }, true);
  assert.equal(r.isError, true);
  assert.match(text, /win_read 로 다시/);
});
await step('win_clipboard 한글 왕복', async () => {
  await call('win_clipboard', { action: 'write', text: '클립보드 시험 🎉' });
  assert.equal((await call('win_clipboard', { action: 'read' })).text, '클립보드 시험 🎉');
});
await step('win_screenshot 창 (PNG)', async () => {
  const { r, text } = await call('win_screenshot', { hwnd });
  const img = r.content.find((c) => c.type === 'image');
  assert.ok(img && img.mimeType === 'image/png' && img.data.length > 1000, text);
});
await step('win_window move', async () => {
  await call('win_window', { hwnd, action: 'move', x: 40, y: 60 });
  const w = JSON.parse((await call('win_windows', { app: 'Clicked' })).text)[0];
  assert.ok(Math.abs(w.frame[0] - 40) < 12 && Math.abs(w.frame[1] - 60) < 12, JSON.stringify(w.frame));
});
await step('--foreground (Aide 창이 단축키 때 쓰는 것)', async () => {
  const out = execFileSync(exe, ['--foreground', '0'], { encoding: 'utf8' });
  const info = JSON.parse(out);
  console.log('     foreground:', out.trim());
  assert.ok(typeof info === 'object');
});
await step('--ocr 화면 글자 읽기 (그리기 find)', async () => {
  const out = JSON.parse(execFileSync(exe, ['--ocr', '0'], { encoding: 'utf8' }));
  const words = out.lines.flatMap(l => l.words.map(w => w.t));
  console.log(`     ${out.lang} ${out.ms}ms 줄 ${out.lines.length}개:`, words.slice(0, 30).join(' '));
  assert.ok(!out.error, out.error);
  assert.ok(words.some(w => /Press|Toggle|Aide|Clicked/i.test(w)), '시험 창 글자를 못 읽음');
});
await step('win_apps launch notepad → 닫기', async () => {
  const { text } = await call('win_apps', { launch: 'notepad' });
  console.log('     ' + text.trim());
  const m = text.match(/"hwnd":(\d+)/);
  assert.ok(m, text);
  await call('win_window', { hwnd: Number(m[1]), action: 'close' });
});
await step('win_hotkey alt+f4 로 시험 창 닫기', async () => {
  await call('win_hotkey', { hwnd, keys: ['alt', 'f4'] });
  for (let i = 0; i < 20 && form.exitCode === null; i++) await sleep(200);
  assert.notEqual(form.exitCode, null, '시험 창이 안 닫힘 (앞으로 가져오기 막혔을 수 있음)');
});

srv.stdin.end();
try { form.kill(); } catch {}
console.log(failed ? `\n${failed}개 실패` : '\n모두 통과');
process.exit(failed ? 1 : 0);
