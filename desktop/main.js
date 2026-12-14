// Aide 윈도우·리눅스판 껍데기: 트레이 아이콘 + 단축키 + 대화 창. 두뇌는 aide-core(Swift) — core.js 로 붙는다.
const { app, BrowserWindow, Tray, Menu, globalShortcut, ipcMain, nativeImage, screen } = require('electron');
const path = require('node:path');
const fs = require('node:fs');
const crypto = require('node:crypto');
const { CoreProcess } = require('./core');
const { Settings, PROVIDERS } = require('./settings');
const { captureTarget } = require('./target');

const env = process.env;
if (env.AIDE_USER_DATA) app.setPath('userData', env.AIDE_USER_DATA);   // 시험용: 설정·기록을 따로
if (!app.requestSingleInstanceLock()) { app.quit(); return; }

const isWin = process.platform === 'win32';
const lang = env.AIDE_LANG || (app.getLocale?.().startsWith('ko') ? 'ko' : (Intl.DateTimeFormat().resolvedOptions().locale.startsWith('ko') ? 'ko' : 'en'));
const L = (ko, en) => (lang === 'ko' ? ko : en);
const TITLES = { claude: 'Claude', codex: 'Codex', agy: 'Antigravity' };

let settings, core, tray, win, quitting = false, restarts = 0;
let target = Promise.resolve(null);   // 창을 열 때 사용자가 보던 창

function coreCommand() {
  if (app.isPackaged) return path.join(process.resourcesPath, 'core', isWin ? 'aide-core.exe' : 'aide-core');
  return env.AIDE_CORE || path.join(__dirname, '..', '.build', 'debug', isWin ? 'aide-core.exe' : 'aide-core');
}

/** 화면 조작 도구 aide-win.exe (윈도우만, aide-core 옆) */
function winTools() {
  if (!isWin) return null;
  const p = env.AIDE_WIN_MCP || path.join(path.dirname(coreCommand()), 'aide-win.exe');
  return fs.existsSync(p) ? p : null;
}

function startCore() {
  const extra = winTools() ? { AIDE_WIN_MCP: winTools() } : {};
  core = new CoreProcess({ command: coreCommand(), env: { AIDE_PROVIDER: settings.get('provider'), AIDE_LANG: lang, ...extra } });
  core.on('message', m => send('core', m));
  core.on('log', d => process.stderr.write('[core] ' + d));
  core.on('exit', code => {
    if (quitting) return;
    send('core', { t: 'notice', text: L(`두뇌(aide-core)가 멈췄어요 (${code}). 다시 켜는 중…`, `aide-core stopped (${code}). Restarting…`) });
    if (restarts++ < 5) setTimeout(() => { core.start(); core.send({ t: 'hello' }); }, 1000);
  });
  core.start();
  core.send({ t: 'hello' });
}

function send(ch, m) { if (win && !win.isDestroyed()) win.webContents.send(ch, m); }

function createWindow() {
  win = new BrowserWindow({
    width: 520, height: 640, minWidth: 380, minHeight: 320, show: false, frame: false,
    alwaysOnTop: true, skipTaskbar: true, backgroundColor: '#0b0b0f', title: 'Aide',
    ...(isWin ? { backgroundMaterial: 'acrylic' } : {}),
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true, sandbox: true },
  });
  win.loadFile(path.join(__dirname, 'ui', 'index.html'));
  win.on('close', e => { if (!quitting) { e.preventDefault(); win.hide(); } });
  win.webContents.on('did-finish-load', () => core.send({ t: 'hello' }));
}

/** 마우스가 있는 화면의 아래 가운데 (맥판 대화 창 자리와 같게) */
function place() {
  const d = screen.getDisplayNearestPoint(screen.getCursorScreenPoint()).workArea;
  const [w, h] = win.getSize();
  win.setPosition(Math.round(d.x + (d.width - w) / 2), Math.round(d.y + d.height - h - Math.max(24, d.height * 0.06)));
}

function show(focus = true) {
  // 창이 앞에 오기 전에, 사용자가 보던 창을 기억 (Aide 자신은 뺌)
  if (!win.isFocused()) target = captureTarget({ command: winTools(), excludePid: process.pid });
  if (!win.isVisible()) place();
  if (focus) { win.show(); win.focus(); send('focus-input'); } else win.showInactive();
}
function toggle() { if (win.isVisible() && win.isFocused()) win.hide(); else show(); }

function registerHotkey() {
  globalShortcut.unregisterAll();
  const key = settings.get('hotkey');
  if (!globalShortcut.register(key, toggle)) {
    send('core', { t: 'notice', text: L(`단축키 ${key} 를 쓸 수 없어요 (다른 프로그램이 쓰는 중). 트레이 아이콘으로 여세요.`, `Can't use ${key} (taken by another app). Open from the tray icon.`) });
  }
}

function setProvider(p) {
  if (!PROVIDERS.includes(p) || p === settings.get('provider')) return;
  settings.set('provider', p);
  restarts = 0;
  core.restart({ AIDE_PROVIDER: p }).then(() => core.send({ t: 'hello' }));
  send('info', info());
  buildTray();
}

function info() {
  return { lang, provider: settings.get('provider'), hotkey: settings.get('hotkey'), providers: PROVIDERS.map(id => ({ id, title: TITLES[id] })) };
}

function buildTray() {
  const icon = nativeImage.createFromPath(path.join(__dirname, 'assets', 'icon.png')).resize({ width: 16, height: 16 });
  if (!tray) { tray = new Tray(icon); tray.setToolTip('Aide'); tray.on('click', toggle); }
  const p = settings.get('provider');
  tray.setContextMenu(Menu.buildFromTemplate([
    { label: L('Aide 열기', 'Open Aide') + `   ${settings.get('hotkey')}`, click: () => show() },
    { type: 'separator' },
    ...PROVIDERS.map(id => ({ label: TITLES[id], type: 'radio', checked: id === p, click: () => setProvider(id) })),
    { type: 'separator' },
    { label: L('새 대화', 'New conversation'), click: () => { core.send({ t: 'new' }); send('core', { t: 'clear' }); } },
    ...(isWin || process.platform === 'darwin' ? [{
      label: L('컴퓨터 켤 때 실행', 'Start at login'), type: 'checkbox', checked: settings.get('openAtLogin'),
      click: i => { settings.set('openAtLogin', i.checked); app.setLoginItemSettings({ openAtLogin: i.checked }); },
    }] : []),
    { type: 'separator' },
    { label: L('끝내기', 'Quit'), click: () => app.quit() },
  ]));
}

ipcMain.handle('ask', async (_e, text) => {
  const id = crypto.randomUUID();
  const t = await target;
  core.send(t ? { t: 'ask', id, text, target: t } : { t: 'ask', id, text });
  return id;
});
ipcMain.on('stop', () => core.send({ t: 'stop' }));
ipcMain.on('new', () => core.send({ t: 'new' }));
ipcMain.on('hide', () => win.hide());
ipcMain.handle('info', () => info());
ipcMain.on('provider', (_e, p) => setProvider(p));

app.on('second-instance', () => show());
app.on('window-all-closed', e => e.preventDefault());
app.on('before-quit', () => { quitting = true; });
app.on('will-quit', async e => {
  globalShortcut.unregisterAll();
  if (core && core.child) { e.preventDefault(); await core.stop(); app.exit(0); }
});

app.whenReady().then(() => {
  if (process.platform === 'darwin') app.dock?.hide();
  settings = new Settings(path.join(app.getPath('userData'), 'settings.json'));
  startCore();
  createWindow();
  buildTray();
  registerHotkey();
  if (env.AIDE_SHELL_SHOT) shellTest();
});

/** 사람 없이 시험: 창을 포커스 없이 띄우고 질문 → 답이 끝나면 창을 찍고 끝낸다 (AIDE_SHELL_SHOT=파일, AIDE_SHELL_ASK=질문) */
function shellTest() {
  win.webContents.once('did-finish-load', async () => {
    show(false);
    const shot = async () => { fs.writeFileSync(env.AIDE_SHELL_SHOT, (await win.webContents.capturePage()).toPNG()); app.quit(); };
    if (!env.AIDE_SHELL_ASK) return setTimeout(shot, 800);
    core.on('message', m => { if (m.t === 'done' || m.t === 'error') setTimeout(shot, 400); });
    setTimeout(() => win.webContents.executeJavaScript(`window.__ask(${JSON.stringify(env.AIDE_SHELL_ASK)})`), 600);
    setTimeout(shot, 90000);
  });
}
