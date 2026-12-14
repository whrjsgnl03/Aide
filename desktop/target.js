// 단축키를 누른 순간 사용자가 보던 창 (윈도우: aide-win.exe --foreground). AI 가 "이거", "이 창"을 알게.
const { execFile } = require('node:child_process');

/** { hwnd, pid, app, title } 또는 null (도우미 없음·느림·망가짐 — 묻기는 그대로 됨) */
function captureTarget({ command, args = [], excludePid, timeoutMs = 1500, env }) {
  if (!command) return Promise.resolve(null);
  return new Promise(resolve => {
    try {
      execFile(command, [...args, '--foreground', String(excludePid)],
        { timeout: timeoutMs, windowsHide: true, encoding: 'utf8', env: { ...process.env, ...env } },
        (err, stdout) => {
          if (err) return resolve(null);
          try {
            const t = JSON.parse(String(stdout).trim());
            resolve(t && t.hwnd ? t : null);
          } catch { resolve(null); }
        });
    } catch { resolve(null); }
  });
}

module.exports = { captureTarget };
