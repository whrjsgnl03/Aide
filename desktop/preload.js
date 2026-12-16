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
  localVoiceGet: () => ipcRenderer.invoke('local-voice-get'),   // 내장 목소리 모델 받기 (약 390MB)
  ttsRead: file => ipcRenderer.invoke('tts-read', file),       // 내장 목소리 wav 바이트
  onLocalVoice: f => ipcRenderer.on('local-voice', (_e, p) => f(p)),
  setting: (k, v) => ipcRenderer.invoke('setting', k, v),
  onCore: f => ipcRenderer.on('core', (_e, m) => f(m)),
  onInfo: f => ipcRenderer.on('info', (_e, m) => f(m)),
  onFocus: f => ipcRenderer.on('focus-input', () => f()),
  // 음성 창
  onVoice: f => ipcRenderer.on('voice', (_e, v) => f(v)),
  voiceAudio: a => ipcRenderer.invoke('voice-audio', a),
  voiceShown: show => ipcRenderer.send('voice-shown', show),
  voiceMouse: inside => ipcRenderer.send('voice-mouse', inside),
  openChat: () => ipcRenderer.send('open-chat'),
  // 그림 창
  phone: () => ipcRenderer.invoke('phone'),
  phonePair: () => ipcRenderer.invoke('phone-pair'),
  phoneQr: () => ipcRenderer.invoke('phone-qr'),
  phoneUnpair: () => ipcRenderer.invoke('phone-unpair'),
  onPhone: f => ipcRenderer.on('phone', (_e, p) => f(p)),
  extOpen: what => ipcRenderer.send('ext-open', what),
  setupRun: (provider, action) => ipcRenderer.send('setup-run', provider, action),
  setupRecheck: () => ipcRenderer.invoke('setup-recheck'),
  onGaze: f => ipcRenderer.on('gaze', (_e, p) => f(p)),
  wakeAudio: a => ipcRenderer.invoke('wake-audio', a),
  onDraw: f => ipcRenderer.on('draw', (_e, d) => f(d)),
  drawClear: kind => ipcRenderer.send('draw-clear', kind),
  drawMouse: inside => ipcRenderer.send('draw-mouse', inside),
  onSection: f => ipcRenderer.on('section', (_e, s) => f(s)),
});
