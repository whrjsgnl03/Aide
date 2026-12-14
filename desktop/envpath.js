// 윈도우: 설치 프로그램(Claude·Codex·Antigravity install.ps1)은 사용자 Path 를 레지스트리에 고친다 → 이미 켜진 Aide 는 모름.
// 설정 도우미의 "다시 확인" 때 레지스트리에서 Path 를 다시 읽어 붙인다 (다시 로그인 안 해도 되게).
const { execFileSync } = require('node:child_process');

function parseRegPath(out, env) {
  const m = String(out).match(/^\s*Path\s+REG_(?:EXPAND_)?SZ\s+(.*)$/mi);
  if (!m) return [];
  return m[1].trim().split(';').map(s => s.trim().replace(/%([^%]+)%/g, (all, k) => env[k] ?? env[Object.keys(env).find(x => x.toLowerCase() === k.toLowerCase())] ?? all)).filter(Boolean);
}

function mergePaths(current, ...lists) {
  const parts = String(current || '').split(';').filter(Boolean), seen = new Set(parts.map(p => p.toLowerCase()));
  for (const l of lists) for (const p of l) if (!seen.has(p.toLowerCase())) { seen.add(p.toLowerCase()); parts.push(p); }
  return parts.join(';');
}

/** process.env 의 Path 를 레지스트리 값으로 보충 (윈도우만) */
function refreshPath() {
  if (process.platform !== 'win32') return;
  const q = key => { try { return parseRegPath(execFileSync('reg', ['query', key, '/v', 'Path'], { encoding: 'utf8', windowsHide: true }), process.env); } catch { return []; } };
  const k = Object.keys(process.env).find(x => x.toLowerCase() === 'path') || 'Path';
  process.env[k] = mergePaths(process.env[k], q('HKCU\\Environment'), q('HKLM\\SYSTEM\\CurrentControlSet\\Control\\Session Manager\\Environment'));
}

module.exports = { parseRegPath, mergePaths, refreshPath };
