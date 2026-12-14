// 창 쪽 설정 (AI 고르기·단축키·로그인 때 켜기). 파일 하나, 깨지면 기본값.
const fs = require('node:fs');
const path = require('node:path');

const PROVIDERS = ['claude', 'codex', 'agy'];
// Alt+Space 는 PowerToys Run 과 같은 자리 — 윈도우에서 흔히 쓰는 "불러내기" 키
// wake: "하이 에이드" 상시 듣기(맥처럼 기본 꺼짐), speak: 답 읽어 주기(맥 기본과 같게 켜짐), holdKey: 길게 눌러 말하기 키 (hold.js KEYS)
const DEFAULTS = { provider: 'claude', hotkey: 'Alt+Space', openAtLogin: false, lang: 'auto', speak: true, voiceName: '', holdKey: 'Alt', wake: false, setupDone: false };
const valid = {
  provider: v => PROVIDERS.includes(v),
  hotkey: v => typeof v === 'string' && v.trim().length > 0,
  openAtLogin: v => typeof v === 'boolean',
  lang: v => ['auto', 'ko', 'en'].includes(v),
  speak: v => typeof v === 'boolean',
  wake: v => typeof v === 'boolean',
  setupDone: v => typeof v === 'boolean',
  voiceName: v => typeof v === 'string' && v.length < 200,
  holdKey: v => Object.hasOwn(require('./hold').KEYS, v),
};

class Settings {
  constructor(file) {
    this.file = file;
    this.isNew = !fs.existsSync(file);   // 처음 켠 것
    let saved = {};
    try { saved = JSON.parse(fs.readFileSync(file, 'utf8')); } catch { saved = {}; }
    this.values = { ...DEFAULTS };
    for (const k of Object.keys(DEFAULTS)) if (saved && valid[k](saved[k])) this.values[k] = saved[k];
  }
  all() { return { ...this.values }; }
  get(k) { return this.values[k]; }
  set(k, v) {
    if (!valid[k] || !valid[k](v)) return false;
    this.values[k] = v;
    fs.mkdirSync(path.dirname(this.file), { recursive: true });
    fs.writeFileSync(this.file, JSON.stringify(this.values, null, 2));
    return true;
  }
}

module.exports = { Settings, DEFAULTS, PROVIDERS };
