// 브라우저 확장 깔아 두기 (맥 ChromeHub 의 설치기와 같음): Aide 데이터 폴더/ChromeExtension 에 파일 + config.js(포트·토큰·지문).
// 사용자는 chrome://extensions(또는 edge://extensions) › 개발자 모드 › 압축해제된 확장 로드 로 이 폴더를 한 번만 고른다.
// 파일이 바뀌면 지문(build)이 바뀌고 확장이 스스로 다시 불러온다.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const os = require('node:os');

/** aide-core 의 AidePaths.support 와 같은 곳 (토큰을 aide-core --tools-mcp 도 읽음) */
function supportDir() {
  if (process.platform === 'win32') return path.join(process.env.APPDATA || path.join(os.homedir(), 'AppData', 'Roaming'), 'Aide');
  return path.join(process.env.XDG_DATA_HOME || path.join(os.homedir(), '.local', 'share'), 'Aide');
}

function loadOrCreateToken(file) {
  try { const t = fs.readFileSync(file, 'utf8').trim(); if (t.length >= 32) return t; } catch {}
  const t = crypto.randomBytes(32).toString('hex');
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, t, { mode: 0o600 });
  return t;
}

/** src(원본 확장 폴더) → dest, 지문 돌려줌 */
function installExtension(src, dest, port, token) {
  const files = fs.readdirSync(src).filter(f => !f.startsWith('.') && f !== 'config.js').sort();
  const h = crypto.createHash('sha256');
  fs.mkdirSync(dest, { recursive: true });
  for (const f of files) {
    const data = fs.readFileSync(path.join(src, f));
    h.update(f).update(data);
    const to = path.join(dest, f);
    let old = null; try { old = fs.readFileSync(to); } catch {}
    if (!old || !old.equals(data)) fs.writeFileSync(to, data);
  }
  const build = h.digest('hex').slice(0, 16);
  const cfg = `// Aide 가 만든 파일 — 고치지 마세요\nself.AIDE_CONFIG = { port: ${port}, token: "${token}", build: "${build}" };\n`;
  let old = ''; try { old = fs.readFileSync(path.join(dest, 'config.js'), 'utf8'); } catch {}
  if (old !== cfg) fs.writeFileSync(path.join(dest, 'config.js'), cfg);
  return build;
}

module.exports = { supportDir, loadOrCreateToken, installExtension };
