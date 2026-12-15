// 말하기 (메인 프로세스): aide-win --keys(키 감시) → HoldDetector → 음성 창(녹음·말풍선·읽기) → whisper 받아쓰기 → aide-core 에 묻기.
// 맥 AppDelegate 의 holdBegan/holdEnded 흐름과 같다. 윈도우 전용 (키 감시가 aide-win.exe 라서).
const { BrowserWindow, ipcMain, screen } = require('electron');
const { spawn } = require('node:child_process');
const { DeskQuery } = require('./vdesk');
const crypto = require('node:crypto');
const path = require('node:path');
const fs = require('node:fs');
const readline = require('node:readline');
const { HoldDetector, KEYS } = require('./hold');
const { Whisper } = require('./stt');

const QUIET_PEAK = 0.04, SHORT_SECONDS = 0.45;   // 맥 AccidentalHold 처럼: 조용하거나 아주 짧으면 실수로 누른 것

class VoiceController {
  constructor(o) {
    Object.assign(this, o);   // { winTools, sttDir, settings, core, broadcast, openChat, L, lang, prefs, log }
    this.win = null; this.keys = null; this.detector = new HoldDetector(400); this.timer = null;
    // 가상 데스크톱 묻기 — 키 감시 도우미가 살아 있을 때만 (vdesk.js)
    this.desk = new DeskQuery(() => (this.keys && this.keys.stdin && this.keys.stdin.writable ? this.keys.stdin : null));
    this.fg = null; this.listening = false; this.busy = false;
    const exe = path.join(this.sttDir, 'whisper-server.exe'), model = path.join(this.sttDir, 'ggml-model.bin');
    this.whisper = fs.existsSync(exe) && fs.existsSync(model) ? new Whisper({ exe, model, lang: this.lang(), log: this.log }) : null;
  }

  get available() { return !!(this.winTools && this.whisper); }

  start() {
    this.createWindow();
    ipcMain.handle('voice-audio', (_e, a) => this.onAudio(a));
    ipcMain.handle('wake-audio', (_e, a) => this.onWakeAudio(a));
    if (this.settings.get('wake')) this.setWake(true);
    ipcMain.on('voice-shown', (_e, show) => this.setShown(show));
    ipcMain.on('voice-mouse', (_e, inside) => this.win && this.win.setIgnoreMouseEvents(!inside, { forward: true }));
    if (this.winTools) this.watchKeys();
  }

  createWindow() {
    this.win = new BrowserWindow({
      width: 480, height: 360, show: false, frame: false, transparent: true, resizable: false, movable: false,
      focusable: false, skipTaskbar: true, alwaysOnTop: true, hasShadow: false, title: 'Aide voice',
      webPreferences: { ...this.prefs, backgroundThrottling: false },
    });
    this.win.setAlwaysOnTop(true, 'screen-saver');
    this.win.setIgnoreMouseEvents(true, { forward: true });
    this.win.loadFile(path.join(__dirname, 'ui', 'voice.html'));
    // 마이크 허락 (이 앱 창만 — 원격 페이지는 안 띄운다)
    this.win.webContents.session.setPermissionRequestHandler((_wc, perm, cb) => cb(perm === 'media'));
  }

  /** 마우스가 있는 화면 아래 가운데 (맥 말풍선 자리) */
  place() {
    const d = screen.getDisplayNearestPoint(screen.getCursorScreenPoint()).workArea;
    const [w, h] = this.win.getSize();
    this.win.setPosition(Math.round(d.x + (d.width - w) / 2), Math.round(d.y + d.height - h - 8));
  }
  setShown(show) {
    if (!this.win) return;
    if (show && !this.win.isVisible()) { this.place(); this.win.showInactive(); }
    if (!show && this.win.isVisible()) this.win.hide();
    // 보이는 동안만 커서 위치를 보내 눈이 따라보게 (숨기면 멈춤 — 맥처럼 안 보일 땐 일 안 함)
    clearInterval(this.gazeTimer);
    if (show) this.gazeTimer = setInterval(() => {
      if (!this.win || this.win.isDestroyed() || !this.win.isVisible()) return clearInterval(this.gazeTimer);
      const c = screen.getCursorScreenPoint(), b = this.win.getBounds();
      if (c.x === this.lastGaze?.x && c.y === this.lastGaze?.y) return;
      this.lastGaze = c;
      this.win.webContents.send('gaze', { x: c.x - b.x, y: c.y - b.y });
    }, 66);
  }
  send(v) { if (this.win && !this.win.isDestroyed()) this.win.webContents.send('voice', v); }

  watchKeys() {
    const vk = KEYS[this.settings.get('holdKey')] || KEYS.Alt;
    this.keys = spawn(this.winTools, ['--keys', String(vk), String(process.pid)], { windowsHide: true, stdio: ['pipe', 'pipe', 'ignore'] });
    readline.createInterface({ input: this.keys.stdout }).on('line', l => {
      let ev; try { ev = JSON.parse(l); } catch { return; }
      if (ev.e === 'ready' || ev.e === 'error') return this.log(`keys ${l}\n`);
      if (ev.e === 'desk') return this.desk.onLine(ev);
      this.handle(this.detector.feed(ev, Date.now()));
    });
    this.keys.on('exit', () => {
      this.keys = null;
      if (!this.stopping) setTimeout(() => this.watchKeys(), 2000);   // 죽으면 다시
    });
  }
  restartKeys() { this.detector = new HoldDetector(400); if (this.keys) this.keys.kill(); else if (this.winTools) this.watchKeys(); }

  handle(signals) {
    for (const s of signals) {
      if (s.type === 'arm') {
        this.fg = s.fg || null;
        if (!this.whisper) continue;
        this.whisper.setLang(this.lang()); this.whisper.start().catch(e => this.log(`whisper ${e.message}\n`));
        this.send({ type: 'arm' });
        clearTimeout(this.timer);
        this.timer = setTimeout(() => this.handle(this.detector.deadline(Date.now())), Math.max(0, s.at - Date.now()) + 5);
      } else if (s.type === 'began') {
        if (!this.whisper) {
          this.setShown(true);
          this.send({ type: 'notice', text: this.L('받아쓰기 재료가 없어요. Aide 를 다시 설치해 주세요.', 'Speech files are missing. Reinstall Aide.') });
          continue;
        }
        this.listening = true; this.send({ type: 'listen' });
      } else if (s.type === 'disarm' || s.type === 'cancelled') {
        clearTimeout(this.timer); this.listening = false; this.send({ type: 'cancel' });
      } else if (s.type === 'ended') {
        if (this.listening) { this.listening = false; this.send({ type: 'end' }); }
      } else if (s.type === 'esc') {
        this.send({ type: 'esc' });
        if (this.onEsc) this.onEsc();
        if (this.busy) this.core.send({ t: 'stop' });
      }
    }
  }

  async onAudio(a) {
    if (!a || a.error) {
      this.send({ type: 'notice', text: this.L('마이크를 열 수 없어요. 윈도우 설정 › 개인 정보 › 마이크를 확인해 주세요.', "Can't open the microphone. Check Windows Settings › Privacy › Microphone.") });
      return;
    }
    if (a.peak < QUIET_PEAK || a.seconds < SHORT_SECONDS) return this.send({ type: 'quiet' });
    let text = '';
    const t0 = Date.now();
    try { text = await this.whisper.transcribe(Buffer.from(a.wav)); }
    catch (e) { this.log(`whisper ${e.message}\n`); }
    this.log(`stt ${Date.now() - t0}ms ${a.seconds.toFixed(1)}s\n`);
    if (!text) return this.send({ type: 'notice', text: this.L('못 알아들었어요. 다시 말해 주세요.', "Didn't catch that. Try again.") });
    const id = crypto.randomUUID();
    this.send({ type: 'heard', id, text });
    this.broadcast('core', { t: 'ask', id, text });
    this.core.send(this.fg ? { t: 'ask', id, text, voice: true, target: this.fg } : { t: 'ask', id, text, voice: true });
  }

  // ── "하이 에이드" (맥 WakeWordListener 와 같은 흐름: 말 덩어리 → 받아쓰기 → aide-core 가 호출어 판단) ──
  setWake(on) {
    if (on && this.whisper) { this.whisper.setLang(this.lang()); this.whisper.start().catch(e => this.log(`whisper ${e.message}\n`)); }
    this.send({ type: 'wake', on: !!(on && this.whisper) });
  }

  async onWakeAudio(a) {
    if (!this.whisper || !a || a.error) return;
    let text = '';
    const t0 = Date.now();
    try { text = await this.whisper.transcribe(Buffer.from(a.wav)); } catch (e) { this.log(`whisper ${e.message}\n`); }
    this.log(`wake stt ${Date.now() - t0}ms ${a.seconds.toFixed(1)}s ${text ? 'text' : 'empty'}\n`);
    if (!text) return;
    const target = this.captureTarget ? await this.captureTarget() : null;
    const m = { t: 'wake', id: crypto.randomUUID(), text, awaiting: !!a.awaiting };
    if (target) m.target = target;
    this.core.send(m);
  }

  /** aide-core 메시지를 보고 바쁜지 기억 (Esc 로 멈추기) */
  onCore(m) {
    if (m.t === 'wake') {
      if (m.result === 'wakeup') { this.setShown(true); this.send({ type: 'wakeup' }); }
      if (m.result === 'ask') { this.setShown(true); this.send({ type: 'heard', id: m.id, text: m.text, wake: true }); }
    }
    if (m.t === 'ask' || m.t === 'turn') this.busy = true;
    if (m.t === 'done' || m.t === 'error' || m.t === 'busy') this.busy = false;
  }

  stop() { this.stopping = true; if (this.keys) this.keys.kill(); if (this.whisper) this.whisper.stop(); }
}

module.exports = { VoiceController };
