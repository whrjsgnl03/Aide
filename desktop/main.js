// Aide 윈도우·리눅스판 껍데기: 트레이 + 단축키 + 빠른 대화 창 + 메인 창. 두뇌는 aide-core(Swift) — core.js 로 붙는다.
const { app, BrowserWindow, Tray, Menu, Notification, dialog, globalShortcut, ipcMain, nativeImage, screen, shell, safeStorage, desktopCapturer, powerMonitor } = require('electron');
const path = require('node:path');
const fs = require('node:fs');
const crypto = require('node:crypto');
const { CoreProcess } = require('./core');
const { Settings, PROVIDERS } = require('./settings');
const { captureTarget } = require('./target');
const { coreCommand } = require('./bridge');
const { VoiceController } = require('./voicectl');
const { KEYS } = require('./hold');
const { DrawController, makeWindows } = require('./drawctl');
const { Updater } = require('./updater');
const { refreshPath } = require('./envpath');
const { ChromeHub } = require('./chromehub');
const { RelayLink, PairStore } = require('./relay');
const { supportDir, loadOrCreateToken, installExtension } = require('./extinstall');
const { LOGIN_ARG, opensHomeAtLaunch, StartLog } = require('./startup');
const { hwndOf } = require('./vdesk');
const os = require('node:os');
const localvoice = require('./localvoice');

const env = process.env;
if (env.AIDE_USER_DATA) app.setPath('userData', env.AIDE_USER_DATA);   // 시험용: 설정·기록을 따로
// 켜질 때 일을 %APPDATA%\Aide\aide.log 에 남긴다 — "안 켜져요" 신고를 풀 단서
const slog = new StartLog(path.join(app.getPath('userData'), 'aide.log'));
slog.write(`start ${app.getVersion()} ${process.platform}/${process.arch} argv=${JSON.stringify(process.argv.slice(1))}`);
process.on('uncaughtException', e => slog.write(e));
process.on('unhandledRejection', e => slog.write(e instanceof Error ? e : 'unhandledRejection ' + String(e)));
app.on('render-process-gone', (_e, _w, d) => slog.write(`render-process-gone ${JSON.stringify(d)}`));
app.on('child-process-gone', (_e, d) => slog.write(`child-process-gone ${JSON.stringify(d)}`));
if (!app.requestSingleInstanceLock()) { slog.write('another Aide is running → it opens its window'); app.quit(); return; }
// 시험용: 마이크 대신 WAV 파일을 소리로 넣는다 (CI 에 마이크가 없어서)
if (env.AIDE_FAKE_MIC) {
  app.commandLine.appendSwitch('use-fake-device-for-media-stream');
  app.commandLine.appendSwitch('use-fake-ui-for-media-stream');
  app.commandLine.appendSwitch('use-file-for-fake-audio-capture', env.AIDE_FAKE_MIC);
}

const isWin = process.platform === 'win32';
const TITLES = { claude: 'Claude', codex: 'Codex', agy: 'Antigravity' };
const ICON = path.join(__dirname, 'assets', 'icon.png');

let voice = null, draw = null, drawWins = null, updater = null, hub = null, extDir = null;
let relay = null, pairs = null, phone = { paired: false, phone: false };
let settings, core, tray, win, home, quitting = false, restarts = 0, lang = 'ko';
let target = Promise.resolve(null);   // 빠른 창을 열 때 사용자가 보던 창
const L = (ko, en) => (lang === 'ko' ? ko : en);

function systemLang() {
  const loc = app.getLocale?.() || Intl.DateTimeFormat().resolvedOptions().locale || '';
  return loc.startsWith('ko') ? 'ko' : 'en';
}
function pickLang() {
  const s = settings.get('lang');
  return env.AIDE_LANG || (s === 'auto' ? systemLang() : s);
}

function coreCommandPath() {
  if (app.isPackaged) return path.join(process.resourcesPath, 'core', isWin ? 'aide-core.exe' : 'aide-core');
  return env.AIDE_CORE || path.join(__dirname, '..', '.build', 'debug', isWin ? 'aide-core.exe' : 'aide-core');
}

/** 받아쓰기 재료 (whisper-server.exe + ggml-model.bin) */
function sttDir() {
  if (app.isPackaged) return path.join(process.resourcesPath, 'stt');
  return env.AIDE_STT_DIR || path.join(__dirname, 'stt');
}

/** 화면 조작 도구 aide-win.exe (윈도우만, aide-core 옆) */
function winTools() {
  if (!isWin) return null;
  const p = env.AIDE_WIN_MCP || path.join(path.dirname(coreCommandPath()), 'aide-win.exe');
  return fs.existsSync(p) ? p : null;
}

/** 내장 목소리 (Supertonic): 엔진 dll 은 aide-core 옆, 모델은 처음 켤 때 userData 로 받는다 (localvoice.js) */
function ortLib() {
  const name = isWin ? 'onnxruntime.dll' : process.platform === 'darwin' ? 'libonnxruntime.dylib' : 'libonnxruntime.so';
  return env.AIDE_ORT_LIB || path.join(path.dirname(coreCommandPath()), name);
}
function ttsOut() { return path.join(os.tmpdir(), 'aide-tts'); }   // aide-core 가 wav 를 여기 만든다
function ttsDir() { return env.AIDE_TTS_DIR || path.join(app.getPath('userData'), 'voice', 'supertonic-3'); }
function localVoiceInfo() {
  const st = localvoice.status(ttsDir());
  return { engine: fs.existsSync(ortLib()), ready: st.ready && fs.existsSync(ortLib()), total: st.total, downloading: !!lvDownload };
}
let lvDownload = null;
function downloadLocalVoice() {
  if (lvDownload) return lvDownload;
  let last = 0;
  lvDownload = localvoice.download(ttsDir(), {
    onProgress: p => { const now = Date.now(); if (now - last > 250 || p.done === p.total) { last = now; broadcast('local-voice', { ...p, state: 'downloading' }); } },
  }).then(() => { lvDownload = null; slog.write('local voice model ready'); broadcast('local-voice', { state: 'ready' }); broadcast('info', info()); return { ok: true }; },
    e => { lvDownload = null; slog.write('local voice download failed: ' + e.message); broadcast('local-voice', { state: 'error', message: e.message }); return { ok: false, message: e.message }; });
  return lvDownload;
}

function coreEnv() {
  return { AIDE_PROVIDER: settings.get('provider'), AIDE_LANG: lang, AIDE_SHELL_PID: String(process.pid), ...(winTools() ? { AIDE_WIN_MCP: winTools() } : {}),
           AIDE_ORT_LIB: ortLib(), AIDE_TTS_DIR: ttsDir(), AIDE_TTS_OUT: ttsOut() };
}

function startCore() {
  core = new CoreProcess({ command: coreCommandPath(), env: coreEnv() });
  core.on('message', onCore);
  core.on('log', d => process.stderr.write('[core] ' + d));
  // 두뇌가 새로 켜질 때마다 짝 정보를 다시 넘긴다 (두뇌는 비밀을 디스크에 안 둔다)
  core.on('started', () => { const qr = pairs && pairs.load(); if (qr) core.send({ t: 'remote', qr }); });
  core.on('exit', code => {
    if (quitting) return;
    broadcast('core', { t: 'notice', text: L(`두뇌(aide-core)가 멈췄어요 (${code}). 다시 켜는 중…`, `aide-core stopped (${code}). Restarting…`) });
    if (restarts++ < 5) setTimeout(() => { core.start(); core.send({ t: 'hello' }); }, 1000);
  });
  core.start();
  core.send({ t: 'hello' });
}

function onCore(m) {
  // 폰 연결: 비밀·암호문은 창으로 안 보낸다
  if (m.t.startsWith('relay')) { if (relay) relay.onCore(m); return; }
  if (m.t === 'pairing') { if (pairs) pairs.save(m.qr); broadcast('phone', { ...phone, qr: qrSvg(m.qr) }); return; }
  if (m.t === 'phoneShot') { phoneShot(m.id); return; }
  if (m.t === 'remoteState') { phone = { paired: m.paired, phone: m.phone }; broadcast('phone', phone); return; }
  broadcast('core', m);
  if (voice) voice.onCore(m);
  if (draw) draw.onCore(m);
  if (m.t === 'rooms' && m.provider && m.provider !== settings.get('provider')) {
    // 방을 고르면 그 방의 AI 로 바뀐다 → 트레이·창 표시도
    settings.set('provider', m.provider);
    buildTray(); broadcast('info', info());
  }
  if (m.t === 'remind') remind(m);
}

/** 폰이 화면을 달라고 함: 주 화면 JPEG (긴 변 2000px, 맥과 같음) */
async function phoneShot(id) {
  try {
    const d = screen.getPrimaryDisplay(), k = Math.min(1, 2000 / Math.max(d.size.width * d.scaleFactor, d.size.height * d.scaleFactor));
    const size = { width: Math.round(d.size.width * d.scaleFactor * k), height: Math.round(d.size.height * d.scaleFactor * k) };
    const [src] = await desktopCapturer.getSources({ types: ['screen'], thumbnailSize: size });
    const jpg = src.thumbnail.toJPEG(70);
    core.send({ t: 'phoneFile', id, name: 'screen.jpg', mime: 'image/jpeg', b64: jpg.toString('base64') });
  } catch (e) { process.stderr.write(`[phone] 화면 못 찍음: ${e.message}\n`); }
}

function qrSvg(text) {
  const q = require('qrcode-generator'); const make = q.default || q;
  const c = make(0, 'M'); c.addData(text); c.make();
  return c.createSvgTag({ cellSize: 5, margin: 3, scalable: true });
}

ipcMain.handle('phone', () => phone);
ipcMain.handle('phone-pair', () => { core.send({ t: 'pairNew' }); });
ipcMain.handle('phone-qr', () => { const qr = pairs && pairs.load(); return qr ? qrSvg(qr) : null; });
ipcMain.handle('phone-unpair', () => { if (pairs) pairs.clear(); core.send({ t: 'remote', qr: null }); });

/** 예약 알림: 윈도우 알림 + 빠른 창을 포커스 없이 */
function remind(m) {
  if (Notification.isSupported()) new Notification({ title: '⏰ Aide', body: m.text, icon: ICON }).show();
  if (!win.isVisible()) show(false);
}

function broadcast(ch, m) {
  for (const w of [win, home, voice && voice.win, drawWins && drawWins.screen.win, drawWins && drawWins.board.win]) if (w && !w.isDestroyed()) w.webContents.send(ch, m);
}

const prefs = { preload: path.join(__dirname, 'preload.js'), contextIsolation: true, sandbox: true };

function createWindow() {
  win = new BrowserWindow({
    width: 520, height: 640, minWidth: 380, minHeight: 320, show: false, frame: false,
    alwaysOnTop: true, skipTaskbar: true, backgroundColor: '#0b0b0f', title: 'Aide', icon: ICON,
    ...(isWin ? { backgroundMaterial: 'acrylic' } : {}),
    webPreferences: prefs,
  });
  win.loadFile(path.join(__dirname, 'ui', 'index.html'));
  win.on('close', e => { if (!quitting) { e.preventDefault(); win.hide(); } });
  win.webContents.on('did-finish-load', () => core.send({ t: 'hello' }));
}

/** 메인 창: 대화방 · 루틴·예약 · 한 일 · 설정 (맥 메인 창과 같은 네 화면) */
function openHome(section) {
  // 숨긴 채 다른 가상 데스크톱에 있으면 지금 데스크톱에 새로 만든다 (윈도우만 — 그 외엔 바로)
  if (isWin && home && !home.isDestroyed() && !home.isVisible()) {
    elsewhere(home).then(away => { if (away && home && !home.isDestroyed()) { slog.write('home was on another virtual desktop → recreate'); home.destroy(); home = null; } openHomeNow(section); });
    return;
  }
  openHomeNow(section);
}
function openHomeNow(section) {
  if (home && !home.isDestroyed()) {
    if (section) home.webContents.send('section', section);
    if (home.isMinimized()) home.restore();
    home.show(); home.focus();
    return;
  }
  home = new BrowserWindow({
    width: 1080, height: 720, minWidth: 760, minHeight: 520, show: false, backgroundColor: '#0b0b0f', title: 'Aide', icon: ICON,
    ...(isWin ? { titleBarStyle: 'hidden', titleBarOverlay: { color: '#00000000', symbolColor: '#eceaf2', height: 38 } } : {}),
    webPreferences: prefs,
  });
  home.loadFile(path.join(__dirname, 'ui', 'home.html'), { query: section ? { section } : {} });
  home.once('ready-to-show', () => { if (!env.AIDE_SHELL_SHOT) home.show(); });
  // 그래픽 문제로 첫 그림이 안 오면 ready-to-show 가 영영 안 온다 → 8초 뒤엔 그냥 띄운다
  const h = home;
  if (!env.AIDE_SHELL_SHOT) setTimeout(() => { if (h && !h.isDestroyed() && !h.isVisible()) { slog.write('home: no ready-to-show after 8s → show anyway'); h.show(); } }, 8000);
  home.webContents.on('did-fail-load', (_e, code, desc) => slog.write(`home did-fail-load ${code} ${desc}`));
  home.webContents.on('did-finish-load', () => { for (const t of ['hello', 'rooms', 'lists', 'config']) if (core) core.send({ t }); });
  home.on('closed', () => { home = null; });
}

/** 마우스가 있는 화면의 아래 가운데 (맥판 대화 창 자리와 같게) */
function place() {
  const d = screen.getDisplayNearestPoint(screen.getCursorScreenPoint()).workArea;
  const [w, h] = win.getSize();
  win.setPosition(Math.round(d.x + (d.width - w) / 2), Math.round(d.y + d.height - h - Math.max(24, d.height * 0.06)));
}

/** 숨겨 둔 창이 다른 가상 데스크톱에 묶여 있으면 true (윈도우만, vdesk.js) */
async function elsewhere(w) {
  if (!isWin || !voice || !w || w.isDestroyed() || w.isVisible()) return false;
  return !(await voice.desk.here(hwndOf(w)));
}

async function show(focus = true) {
  // 창이 앞에 오기 전에, 사용자가 보던 창을 기억 (Aide 자신은 뺌)
  if (focus && !win.isFocused()) target = captureTarget({ command: winTools(), excludePid: process.pid });
  // 다른 가상 데스크톱에서 불렀으면 창을 지금 데스크톱에 새로 만든다 (숨긴 창은 옮길 수 없음)
  if (await elsewhere(win)) {
    slog.write('quick window was on another virtual desktop → recreate');
    const old = win; createWindow(); old.destroy();
    await new Promise(r => win.webContents.once('did-finish-load', r));
  }
  if (!win.isVisible()) place();
  if (focus) { win.show(); win.focus(); win.webContents.send('focus-input'); } else win.showInactive();
}
function toggle() { if (win.isVisible() && win.isFocused()) win.hide(); else show(); }

function registerHotkey(key = settings.get('hotkey')) {
  globalShortcut.unregisterAll();
  try { if (globalShortcut.register(key, toggle)) return true; } catch { /* 잘못된 글자 조합 */ }
  return false;
}

function setProvider(p) {
  if (!PROVIDERS.includes(p)) return;
  settings.set('provider', p);
  core.send({ t: 'provider', provider: p });   // 그 AI 의 최근 방으로 (aide-core 가 방·대화 ID 를 맞춘다)
  broadcast('info', info());
  buildTray();
}

function info() {
  return {
    lang, provider: settings.get('provider'), hotkey: settings.get('hotkey'), openAtLogin: settings.get('openAtLogin'),
    langSetting: settings.get('lang'), platform: process.platform, version: app.getVersion() + ' Beta',
    speak: settings.get('speak'), wake: settings.get('wake'), voiceName: settings.get('voiceName'), holdKey: settings.get('holdKey'),
    holdKeys: Object.keys(KEYS), voiceAvailable: !!(voice && voice.available), localVoice: localVoiceInfo(),
    extConnected: hub ? hub.connected : 0, extDir,
    providers: PROVIDERS.map(id => ({ id, title: TITLES[id] })),
  };
}

function buildTray() {
  const icon = nativeImage.createFromPath(ICON).resize({ width: 16, height: 16 });
  if (!tray) { tray = new Tray(icon); tray.setToolTip('Aide'); tray.on('click', toggle); tray.on('double-click', () => openHome()); }
  const p = settings.get('provider');
  tray.setContextMenu(Menu.buildFromTemplate([
    { label: L('빠른 대화', 'Quick chat') + `   ${settings.get('hotkey')}`, click: () => show() },
    { label: L('Aide 열기…', 'Open Aide…'), click: () => openHome() },
    { label: L('설정…', 'Settings…'), click: () => openHome('settings') },
    { type: 'separator' },
    ...PROVIDERS.map(id => ({ label: TITLES[id], type: 'radio', checked: id === p, click: () => setProvider(id) })),
    { type: 'separator' },
    { label: L('새 대화', 'New conversation'), click: () => core.send({ t: 'new' }) },
    { type: 'separator' },
    ...(updater && updater.ready ? [{ label: L(`⬆︎ 새 버전 설치 (${updater.ready.version})`, `⬆︎ Install update (${updater.ready.version})`), click: () => app.quit() }, { type: 'separator' }] : []),
    { label: `Aide ${app.getVersion()} Beta`, enabled: false },
    { label: L('끝내기', 'Quit'), click: () => app.quit() },
  ]));
}

function applySetting(k, v) {
  if (k === 'hotkey') {
    const old = settings.get('hotkey');
    if (typeof v !== 'string' || !registerHotkey(v.trim())) {
      registerHotkey(old);
      return { ok: false, message: L(`${v} 는 쓸 수 없어요 (잘못된 조합이거나 다른 프로그램이 쓰는 중).`, `Can't use ${v} (invalid, or taken by another app).`) };
    }
    settings.set('hotkey', v.trim());
  } else if (k === 'openAtLogin') {
    if (!settings.set(k, v)) return { ok: false };
    app.setLoginItemSettings({ openAtLogin: v, args: [LOGIN_ARG] });   // 로그인 자동 실행은 트레이로만
  } else if (k === 'lang') {
    if (!settings.set(k, v)) return { ok: false };
    const next = pickLang();
    if (next !== lang) { lang = next; restarts = 0; core.restart(coreEnv()).then(() => { for (const t of ['hello', 'rooms', 'lists', 'config']) core.send({ t }); }); }
  } else if (k === 'setupDone') {
    if (!settings.set(k, v)) return { ok: false };
  } else if (k === 'wake') {
    if (!settings.set(k, v)) return { ok: false };
    if (voice) voice.setWake(v);
  } else if (k === 'speak' || k === 'voiceName') {
    if (!settings.set(k, v)) return { ok: false };
    if (k === 'speak' && !v && voice) voice.send({ type: 'mute' });
  } else if (k === 'holdKey') {
    if (!settings.set(k, v)) return { ok: false };
    if (voice) voice.restartKeys();
  } else return { ok: false };
  buildTray(); broadcast('info', info());
  return { ok: true };
}

/** 묻기: 모든 창에 질문을 먼저 보여 주고 aide-core 로 (빠른 창이면 사용자가 보던 창을 붙인다) */
ipcMain.handle('ask', async (e, text) => {
  const id = crypto.randomUUID();
  const fromQuick = win && e.sender === win.webContents;
  const t = fromQuick ? await target : null;
  broadcast('core', { t: 'ask', id, text });
  core.send(t ? { t: 'ask', id, text, target: t } : { t: 'ask', id, text });
  return id;
});
ipcMain.on('send', (_e, m) => {
  const c = coreCommand(m);
  if (!c) return;
  if (c.t === 'provider') return setProvider(c.provider);
  if (c.t === 'new') broadcast('core', { t: 'clear' });
  core.send(c);
  if (c.t === 'new') core.send({ t: 'rooms' });   // 새 방이 목록에 보이게
});
ipcMain.on('hide', e => { if (win && e.sender === win.webContents) win.hide(); });
ipcMain.on('home', (_e, section) => openHome(section));
ipcMain.on('open-chat', () => show());

/** 브라우저 확장: 확장 파일 깔기 + 127.0.0.1:47821 허브 (맥 Aide 와 같은 포트·토큰 파일 이름) */
function startBrowserHub() {
  try {
    const src = app.isPackaged ? path.join(process.resourcesPath, 'extension') : path.join(__dirname, '..', 'Resources', 'ChromeExtension');
    const token = loadOrCreateToken(path.join(supportDir(), 'chrome-token'));
    extDir = path.join(supportDir(), 'ChromeExtension');
    const build = installExtension(src, extDir, 47821, token);
    hub = new ChromeHub({ port: 47821, token, build, log: d => process.stderr.write('[ext] ' + d) });
    hub.onChange = () => broadcast('info', info());
    hub.start().catch(e => { process.stderr.write(`[ext] hub ${e.message}\n`); hub = null; });
  } catch (e) { process.stderr.write(`[ext] ${e.message}\n`); }
}
ipcMain.on('ext-open', (_e, what) => {
  if (what === 'folder' && extDir) return shell.openPath(extDir);
  if (!isWin) return;
  const target = what === 'edge' ? ['msedge', 'edge://extensions'] : ['chrome', 'chrome://extensions'];
  require('node:child_process').spawn('cmd.exe', ['/c', 'start', '', ...target], { detached: true, stdio: 'ignore', windowsHide: true }).unref();
});

// 시작하기: AI 프로그램 설치·로그인을 사용자가 보는 PowerShell 창에서 (공식 설치 명령, 2026-12 확인). 명령은 여기서만 정한다.
const SETUP = {
  claude: { install: 'irm https://claude.ai/install.ps1 | iex', login: 'claude' },
  codex: { install: 'irm https://chatgpt.com/codex/install.ps1 | iex', login: 'codex login' },
  agy: { install: 'irm https://antigravity.google/cli/install.ps1 | iex', login: 'agy' },
};
ipcMain.on('setup-run', (_e, p, action) => {
  const cmd = SETUP[p] && SETUP[p][action];
  if (!cmd || !isWin) return;
  refreshPath();   // 방금 설치한 프로그램으로 로그인할 수 있게
  // detached = 윈도우에선 자기 콘솔 창을 가짐 → 사용자가 설치·로그인 진행을 본다
  require('node:child_process').spawn('powershell.exe', ['-NoExit', '-ExecutionPolicy', 'Bypass', '-Command', cmd], { detached: true, stdio: 'ignore' }).unref();
});
ipcMain.handle('setup-recheck', async () => {
  refreshPath();
  restarts = 0;
  await core.restart(coreEnv());
  for (const t of ['hello', 'rooms', 'lists', 'config']) core.send({ t });
  return true;
});
ipcMain.on('draw-clear', (_e, kind) => draw && draw.clear(kind === 'board' ? 'board' : 'screen'));
ipcMain.on('draw-mouse', (_e, inside) => drawWins && drawWins.screen.win.setIgnoreMouseEvents(!inside, { forward: true }));
ipcMain.handle('info', () => info());
ipcMain.handle('local-voice-get', () => downloadLocalVoice());
// aide-core 가 만든 wav 를 창에 넘긴다 (창은 blob 으로 재생). aide-tts 임시 폴더 밖 파일은 안 읽음
ipcMain.handle('tts-read', (_e, file) => {
  const dir = path.resolve(ttsOut()) + path.sep;
  const f = path.resolve(String(file || ''));
  if (!f.startsWith(dir) || !f.endsWith('.wav')) return null;
  try { const b = fs.readFileSync(f); fs.rmSync(f, { force: true }); return b; } catch { return null; }
});
ipcMain.handle('setting', (_e, k, v) => applySetting(k, v));

app.on('second-instance', () => openHome());
app.on('window-all-closed', e => e.preventDefault());
app.on('before-quit', () => { quitting = true; });
app.on('will-quit', async e => {
  globalShortcut.unregisterAll();
  if (voice) voice.stop();
  if (hub) hub.stop();
  if (updater && updater.ready && !env.AIDE_SHELL_SHOT) updater.install(process.execPath);   // 끌 때 조용히 설치 → 다시 켜짐
  if (core && core.child) { e.preventDefault(); await core.stop(); app.exit(0); }
});

app.whenReady().then(() => {
  try { startApp(); } catch (e) {
    slog.write(e);
    dialog.showErrorBox('Aide', `Aide 를 켜다가 문제가 생겼어요. / Aide hit a problem while starting.\n\n${e && e.message}\n\n${path.join(app.getPath('userData'), 'aide.log')}`);
  }
  if (env.AIDE_SHELL_SHOT) return;
  const setupDone = !!(settings && settings.get('setupDone'));
  if (opensHomeAtLaunch({ argv: process.argv, setupDone })) {   // 직접 켜면 늘 메인 창 (트레이 아이콘은 윈도우 11 이 ^ 안에 숨겨서 안 보임)
    if (!setupDone && settings) settings.set('lang', settings.get('lang'));
    openHome(setupDone ? undefined : 'start');
  }
  slog.write('ready');
});

function startApp() {
  if (process.platform === 'darwin') app.dock?.hide();
  if (isWin) app.setAppUserModelId('app.aide.desktop');   // 윈도우 알림에 이름·아이콘
  settings = new Settings(path.join(app.getPath('userData'), 'settings.json'));
  lang = pickLang();
  startCore();
  createWindow();
  voice = new VoiceController({
    winTools: winTools(), sttDir: sttDir(), settings, core, broadcast, openChat: () => show(), L, lang: () => lang,
    prefs, log: d => process.stderr.write('[voice] ' + d),
    captureTarget: () => captureTarget({ command: winTools(), excludePid: process.pid }),
  });
  voice.onEsc = () => { if (!voice.busy && draw) draw.clearAll(); };   // 맥: 한가할 때 Esc 는 그림 지우기
  voice.start();
  drawWins = makeWindows({ BrowserWindow, screen, path, prefs });
  draw = new DrawController(drawWins);
  if (process.platform !== 'darwin') startBrowserHub();
  pairs = new PairStore(path.join(app.getPath('userData'), 'remote-pairing.bin'), safeStorage);
  relay = new RelayLink({ core, log: d => process.stderr.write('[phone] ' + d) });
  powerMonitor.on('resume', () => relay.nudge());
  { const qr = pairs.load(); if (qr) core.send({ t: 'remote', qr }); }
  if (app.isPackaged && isWin && !env.AIDE_SHELL_SHOT) {
    updater = new Updater({
      current: app.getVersion(), dir: path.join(app.getPath('userData'), 'update'), log: d => process.stderr.write('[update] ' + d),
      onReady: u => {
        buildTray();
        if (Notification.isSupported()) {
          const n = new Notification({ title: L(`Aide ${u.version} 준비됨`, `Aide ${u.version} is ready`), body: (u.summary ? u.summary + '\n' : '') + L('누르면 지금 설치해요. 아니면 Aide 를 끌 때 설치돼요.', 'Click to install now, or it installs when Aide quits.'), icon: ICON });
          n.on('click', () => app.quit()); n.show();
        }
      },
    });
    updater.start();
  }
  buildTray();
  if (!registerHotkey()) {
    win.webContents.once('did-finish-load', () => broadcast('core', { t: 'notice', text: L(`단축키 ${settings.get('hotkey')} 를 쓸 수 없어요 (다른 프로그램이 쓰는 중). 설정에서 바꿔 주세요.`, `Can't use ${settings.get('hotkey')} (taken by another app). Change it in Settings.`) }));
  }
  if (env.AIDE_SHELL_SHOT) shellTest();
}

/**
 * 사람 없이 시험 (CI): AIDE_SHELL_SHOT=파일 [AIDE_SHELL_ASK=질문] [AIDE_SHELL_HOME=chat|auto|activity|settings]
 * 창을 포커스 없이 띄우고 (질문하고 답이 끝나면) 찍고 끝낸다. HOME 이면 메인 창을 찍는다.
 */
function shellTest() {
  if (env.AIDE_SHELL_VOICE) return voiceTest();
  if (env.AIDE_SHELL_DRAW) return drawTest();
  if (env.AIDE_SHELL_WAKE) return wakeTest();
  const target = env.AIDE_SHELL_HOME ? (openHome(env.AIDE_SHELL_HOME), home) : win;
  target.webContents.once('did-finish-load', async () => {
    if (target === win) show(false); else home.showInactive();
    const shot = async () => { fs.writeFileSync(env.AIDE_SHELL_SHOT, (await target.webContents.capturePage()).toPNG()); app.quit(); };
    if (!env.AIDE_SHELL_ASK) return setTimeout(shot, 1500);
    core.on('message', m => { if (m.t === 'done' || m.t === 'error') setTimeout(shot, 600); });
    setTimeout(() => target.webContents.executeJavaScript(`window.__ask(${JSON.stringify(env.AIDE_SHELL_ASK)})`), 900);
    setTimeout(shot, 90000);
  });
}

/**
 * 말하기 끝까지 시험 (CI): 말하기 키를 누른 것처럼 → AIDE_FAKE_MIC 소리를 녹음 → whisper → aide-core 에 묻기 → 음성 창 찍기.
 * 받아 적은 글은 AIDE_SHELL_HEARD 파일에.
 */
function voiceTest() {
  voice.win.webContents.once('did-finish-load', () => {
    const t0 = Date.now();
    const fake = e => voice.handle(e.e === 'deadline' ? voice.detector.deadline(Date.now()) : voice.detector.feed(e, Date.now()));
    setTimeout(() => fake({ e: 'down', fg: null }), 1500);
    setTimeout(() => fake({ e: 'up' }), 1500 + 3600);
    const shot = async () => { fs.writeFileSync(env.AIDE_SHELL_SHOT, (await voice.win.webContents.capturePage()).toPNG()); app.quit(); };
    core.on('message', m => {
      if (m.t === 'ask' || (m.t !== 'error' && m.t !== 'done')) return;
      setTimeout(shot, 800);
    });
    const orig = voice.send.bind(voice);
    voice.send = v => {
      if (v.type === 'heard' || v.type === 'notice' || v.type === 'quiet') {
        fs.writeFileSync(env.AIDE_SHELL_HEARD || 'heard.txt', JSON.stringify({ ...v, ms: Date.now() - t0 }));
        if (v.type !== 'heard') setTimeout(shot, 600);
      }
      orig(v);
    };
    setTimeout(shot, 120000);
  });
}

/** 그리기 시험 (CI): aide-core 가 보내는 것과 같은 그림 메시지로 칠판을 그려 찍는다 */
function drawTest() {
  drawWins.board.win.webContents.once('did-finish-load', () => {
    setTimeout(() => onCore({ t: 'draw', target: 'board', clear: true, shapes: [
      { type: 'box', rect: [60, 120, 150, 60], color: 'white' }, { type: 'text', at: [135, 150], text: 'Client', color: 'white' },
      { type: 'box', rect: [510, 120, 150, 60], color: 'white' }, { type: 'text', at: [585, 150], text: 'Server', color: 'white' },
      { type: 'arrow', from: [215, 220], to: [505, 220], color: 'yellow' }, { type: 'text', at: [360, 205], text: '① SYN', size: 16, color: 'yellow' },
      { type: 'arrow', from: [505, 280], to: [215, 280], color: 'green' }, { type: 'text', at: [360, 265], text: '② SYN-ACK', size: 16, color: 'green' },
      { type: 'number', at: [40, 40], n: 1, color: 'red' }, { type: 'highlight', rect: [300, 330, 120, 26], color: 'yellow' },
    ] }), 500);
    setTimeout(async () => { fs.writeFileSync(env.AIDE_SHELL_SHOT, (await drawWins.board.win.webContents.capturePage()).toPNG()); app.quit(); }, 1800);
  });
}

/** "하이 에이드" 시험 (CI): 상시 듣기를 켜고 AIDE_FAKE_MIC 소리("하이 에이드, 메모장 열어 줘")를 흘려 → 질문이 가는지. 결과는 AIDE_SHELL_HEARD 에 */
function wakeTest() {
  voice.win.webContents.once('did-finish-load', () => {
    const t0 = Date.now(), seen = [];
    const done = async () => { fs.writeFileSync(env.AIDE_SHELL_HEARD || 'wake.json', JSON.stringify({ seen, ms: Date.now() - t0 })); fs.writeFileSync(env.AIDE_SHELL_SHOT, (await voice.win.webContents.capturePage()).toPNG()); app.quit(); };
    core.on('message', m => {
      if (m.t !== 'wake') return;
      seen.push({ result: m.result, text: m.text, ms: Date.now() - t0 });
      if (m.result === 'ask') setTimeout(done, 1500);
    });
    setTimeout(() => voice.setWake(true), 800);
    setTimeout(done, 150000);
  });
}
