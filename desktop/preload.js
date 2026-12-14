// 창(웹 화면) ↔ 메인 프로세스 다리 — 창에는 이것만 보인다
const { contextBridge, ipcRenderer } = require('electron');
contextBridge.exposeInMainWorld('aide', {
  ask: text => ipcRenderer.invoke('ask', text),
  send: m => ipcRenderer.send('send', m),            // aide-core 명령 (bridge.js 가 거른다)
  stop: () => ipcRenderer.send('send', { t: 'stop' }),
  newChat: () => ipcRenderer.send('send', { t: 'new' }),
  setProvider: p => ipcRenderer.send('send', { t: 'provider', provider: p }),
  hide: () => ipcRenderer.send('hide'),
  openHome: section => ipcRenderer.send('home', section),
  info: () => ipcRenderer.invoke('info'),
  setting: (k, v) => ipcRenderer.invoke('setting', k, v),
  onCore: f => ipcRenderer.on('core', (_e, m) => f(m)),
  onInfo: f => ipcRenderer.on('info', (_e, m) => f(m)),
  onFocus: f => ipcRenderer.on('focus-input', () => f()),
  onSection: f => ipcRenderer.on('section', (_e, s) => f(s)),
});
