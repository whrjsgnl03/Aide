// CI(윈도우): aide-win --keys — 사람이 누른 것처럼(태그 없는) 키를 보내고, 알림이 맞게 오는지
import { spawn, execFileSync } from 'node:child_process';
import readline from 'node:readline';
const exe = process.argv[2];
const p = spawn(exe, ['--keys', String(0xA4), '0'], { stdio: ['pipe', 'pipe', 'inherit'] });
const got = []; let ready;
const isReady = new Promise(r => { ready = r; });
readline.createInterface({ input: p.stdout }).on('line', l => { const e = JSON.parse(l); if (e.e === 'ready') ready(); else got.push(e.e); });
await isReady;
// keybd_event: 태그 없음 = 사람 입력처럼 보임
const ps = steps => execFileSync('powershell', ['-NoProfile', '-Command', `
Add-Type -Namespace W -Name K -MemberDefinition '[DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, System.UIntPtr extra);'
${steps}`], { stdio: 'inherit' });
const down = vk => `[W.K]::keybd_event(${vk},0,0,[System.UIntPtr]::Zero)`, up = vk => `[W.K]::keybd_event(${vk},0,2,[System.UIntPtr]::Zero)`;
ps([down(0xA4), 'Start-Sleep -Milliseconds 600', up(0xA4)].join('; '));            // 혼자 길게
ps([down(0xA4), down(0x41), up(0x41), up(0xA4)].join('; '));                     // Alt+A (단축키)
ps([down(0x42), up(0x42)].join('; '));                                           // 그냥 타자 → 아무것도 안 와야 함
ps([down(0x1B), up(0x1B)].join('; '));                                           // Esc
p.stdin.write('desk 7 0\n');                                                     // 가상 데스크톱 묻기 (0 = 없는 창 → 모름 → here:true)
await new Promise(r => setTimeout(r, 800));
p.stdin.end();
console.log(JSON.stringify(got));
const want = ['down', 'up', 'down', 'other', 'up', 'esc', 'desk'];
if (JSON.stringify(got) !== JSON.stringify(want)) { console.error('expected ' + JSON.stringify(want)); process.exit(1); }
