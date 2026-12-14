// 받아쓰기 (윈도우·리눅스): whisper.cpp 의 whisper-server 를 127.0.0.1 에 한 번 띄워 두고(모델을 메모리에 둬서 빠르게)
// 말하기 키를 뗄 때마다 WAV 를 보내 글을 받는다. 인터넷·서버 없음 (맥은 기기 내 SFSpeechRecognizer).
const { spawn } = require('node:child_process');
const net = require('node:net');
const os = require('node:os');

// 조용하거나 짧은 소리에 whisper 가 지어내는 말 — 이것만 나왔으면 빈 말로 본다
const HALLUCINATIONS = [
  '감사합니다', '시청해주셔서감사합니다', '시청해주셔서고맙습니다', '구독과좋아요부탁드립니다', '다음영상에서만나요', 'mbc뉴스', '자막제공',
  'thankyou', 'thanksforwatching', 'youre', 'you', 'bye',
];
const key = s => s.toLowerCase().replace(/[\s.,!?'"’~·…-]/g, '');

function cleanText(text) {
  let t = String(text || '').replace(/\[[^\]]*\]|\([^)]*\)|\*[^*]*\*/g, ' ').replace(/\s+/g, ' ').trim();
  if (HALLUCINATIONS.includes(key(t))) t = '';
  return t;
}

function freePort() {
  return new Promise((res, rej) => {
    const s = net.createServer().listen(0, '127.0.0.1', () => { const p = s.address().port; s.close(() => res(p)); });
    s.on('error', rej);
  });
}

// 빔 검색 대신 한 번에(greedy), 시각 표시 없이 — 짧은 말은 이게 훨씬 빠름
const FAST = ['-bs', '1', '-bo', '1', '-nt', '-fa'];

class Whisper {
  /** exe+model 이면 직접 띄우고, url 이면 이미 떠 있는 서버(시험용) */
  constructor({ exe, model, url, lang = 'ko', log = () => {}, args = FAST, threads }) {
    Object.assign(this, { exe, model, url, lang, log, args, threads });
    this.child = null; this.ready = url ? Promise.resolve() : null;
  }

  start() {
    if (this.ready) return this.ready;
    this.ready = (async () => {
      const port = await freePort();
      this.url = `http://127.0.0.1:${port}`;
      const threads = String(this.threads || Math.max(2, Math.min(8, os.cpus().length - 1)));
      this.child = spawn(this.exe, ['-m', this.model, '--host', '127.0.0.1', '--port', String(port), '-t', threads, '-l', this.lang, ...this.args],
        { windowsHide: true, stdio: ['ignore', 'ignore', 'pipe'] });
      this.child.stderr.on('data', d => this.log(String(d)));
      this.child.on('exit', code => { this.log(`whisper-server exit ${code}\n`); this.child = null; this.ready = null; });
      const until = Date.now() + 60000;
      while (Date.now() < until) {
        if (!this.child) throw new Error('whisper-server stopped');
        try { const r = await fetch(this.url + '/'); if (r.ok) return; } catch { /* 아직 */ }
        await new Promise(r => setTimeout(r, 150));
      }
      throw new Error('whisper-server did not start');
    })();
    this.ready.catch(() => { this.ready = null; });
    return this.ready;
  }

  async transcribe(wav) {
    await this.start();
    const form = new FormData();
    form.append('file', new Blob([wav], { type: 'audio/wav' }), 'voice.wav');
    form.append('language', this.lang);
    form.append('temperature', '0.0');
    form.append('response_format', 'json');
    const r = await fetch(this.url + '/inference', { method: 'POST', body: form });
    if (!r.ok) throw new Error(`whisper ${r.status}`);
    return cleanText((await r.json()).text);
  }

  setLang(lang) { if (lang !== this.lang) { this.lang = lang; } }
  stop() { if (this.child) this.child.kill(); this.child = null; this.ready = null; }
}

module.exports = { Whisper, cleanText, FAST };
