// 윈도우 자동 업데이트 (맥 Updater 와 같은 생각): 켠 뒤 15초, 그 뒤 하루 한 번 GitHub 최신 Release 를 보고
// 새 버전의 Aide-Windows-Beta-<버전>.exe (베타가 끝나면 Aide-Windows-<버전>.exe) 를 받아 둔다 → 트레이에 "새 버전 설치" + 알림. 앱을 끌 때(또는 누르면) 조용히 설치하고 다시 켠다.
// 서명 인증서가 없어서 서명 확인 대신 GitHub 이 주는 sha256 으로 확인한다.
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { spawn } = require('node:child_process');

const FEED = 'https://api.github.com/repos/whrjsgnl03/Aide/releases/latest';

function parts(v) {
  const m = String(v || '').trim().replace(/^v/i, '').split(/[-+]/)[0];
  if (!/^\d+(\.\d+)*$/.test(m)) return null;
  return m.split('.').map(Number);
}
/** a 가 b 보다 새 버전인가 */
function newer(a, b) {
  const x = parts(a), y = parts(b);
  if (!x || !y) return false;
  for (let i = 0; i < Math.max(x.length, y.length); i++) {
    const p = x[i] || 0, q = y[i] || 0;
    if (p !== q) return p > q;
  }
  return false;
}

/** Release JSON → { version, name, url, size, sha256, page, summary } 또는 null */
function pickUpdate(rel, current) {
  if (!rel || rel.draft || rel.prerelease || !newer(rel.tag_name, current)) return null;
  const version = parts(rel.tag_name).join('.');
  const names = [`Aide-Windows-Beta-${version}.exe`, `Aide-Windows-${version}.exe`];
  const a = (rel.assets || []).find(x => names.includes(x.name));
  if (!a) return null;
  const summary = String(rel.body || '').split('\n').map(l => l.replace(/^[#>*\-\s]+/, '').trim()).find(Boolean) || '';
  return { version, name: a.name, url: a.browser_download_url, size: a.size, sha256: (a.digest || '').replace(/^sha256:/, '') || null, page: rel.html_url, summary };
}

function sha256Matches(buf, hex) {
  if (!hex) return true;
  return crypto.createHash('sha256').update(buf).digest('hex') === hex.toLowerCase();
}

class Updater {
  /** o: { current, dir, feed?, onReady(u), log } */
  constructor(o) { Object.assign(this, { feed: process.env.AIDE_UPDATE_FEED || FEED }, o); this.ready = null; this.timer = null; }

  start() {
    const tick = () => this.check().catch(e => this.log(`update ${e.message}\n`));
    setTimeout(tick, process.env.AIDE_UPDATE_FEED ? 1000 : 15000);
    this.timer = setInterval(tick, 24 * 3600 * 1000);
  }
  stop() { clearInterval(this.timer); }

  async check() {
    const r = await fetch(this.feed, { headers: { Accept: 'application/vnd.github+json', 'User-Agent': 'Aide-desktop' } });
    if (!r.ok) return null;   // 404 = 아직 Release 없음
    const u = pickUpdate(await r.json(), this.current);
    if (!u || (this.ready && this.ready.version === u.version)) return this.ready;
    fs.mkdirSync(this.dir, { recursive: true });
    const file = path.join(this.dir, u.name);
    const res = await fetch(u.url, { headers: { 'User-Agent': 'Aide-desktop' } });
    if (!res.ok) throw new Error(`download ${res.status}`);
    const buf = Buffer.from(await res.arrayBuffer());
    if ((u.size && buf.length !== u.size) || !sha256Matches(buf, u.sha256)) throw new Error('installer check failed');
    fs.writeFileSync(file, buf);
    this.ready = { ...u, file };
    this.log(`update ready ${u.version}\n`);
    if (this.onReady) this.onReady(this.ready);
    return this.ready;
  }

  /** 조용히 설치하고 다시 켠다 — 부르고 나서 앱을 끝내야 함 (설치 프로그램이 Aide 가 꺼지길 기다림) */
  install(exePath) {
    if (!this.ready) return false;
    const q = s => `'${String(s).replace(/'/g, "''")}'`;
    const ps = `Start-Sleep -Seconds 2; Start-Process -Wait -FilePath ${q(this.ready.file)} -ArgumentList '/S'; Start-Process -FilePath ${q(exePath)}`;
    spawn('powershell.exe', ['-NoProfile', '-WindowStyle', 'Hidden', '-Command', ps], { detached: true, stdio: 'ignore', windowsHide: true }).unref();
    return true;
  }
}

module.exports = { Updater, newer, pickUpdate, sha256Matches };
