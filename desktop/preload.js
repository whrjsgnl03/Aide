// 창(웹 화면) ↔ 메인 프로세스 다리 — 창에는 이것만 보인다
const { contextBridge, ipcRenderer } = require('electron');
contextBridge.exposeInMainWorld('aide', {
  ask: text => ipcRenderer.invoke('ask', text),
  stop: () => ipcRenderer.send('stop'),
  newChat: () => ipcRenderer.send('new'),
  hide: () => ipcRenderer.send('hide'),
  setProvider: p => ipcRenderer.send('provider', p),
  info: () => ipcRenderer.invoke('info'),
  onCore: f => ipcRenderer.on('core', (_e, m) => f(m)),
  onInfo: f => ipcRenderer.on('info', (_e, m) => f(m)),
  onFocus: f => ipcRenderer.on('focus-input', () => f()),
});
