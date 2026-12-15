// 켜질 때 정하기: 메인 창을 열지, 그리고 무슨 일이 있었는지 파일에 남기기 (다른 PC에서 "안 켜져요"를 풀 단서)
const fs = require('node:fs');
const path = require('node:path');

/** 로그인할 때 윈도우가 저절로 켤 때만 붙는 인자 */
const LOGIN_ARG = '--at-login';

/** 사용자가 직접 켰으면 늘 메인 창을 연다. 로그인 자동 실행은 처음 설정 전에만 연다. */
function opensHomeAtLaunch({ argv, setupDone }) {
  if (!setupDone) return true;
  return !argv.includes(LOGIN_ARG);
}

class StartLog {
  constructor(file, { maxBytes = 512 * 1024 } = {}) {
    this.file = file;
    try {
      fs.mkdirSync(path.dirname(file), { recursive: true });
      if (fs.existsSync(file) && fs.statSync(file).size > maxBytes) fs.writeFileSync(file, '');
    } catch { /* 기록은 덤 — 실패해도 앱은 계속 */ }
  }
  write(what) {
    const text = what instanceof Error ? (what.stack || String(what)) : String(what);
    try { fs.appendFileSync(this.file, `${new Date().toISOString()} ${text}\n`); } catch { /* 무시 */ }
  }
}

module.exports = { LOGIN_ARG, opensHomeAtLaunch, StartLog };
