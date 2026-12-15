const { app, BrowserWindow } = require('electron');
const fs = require('fs');
const V = {
  ours: { frame: false, alwaysOnTop: true, skipTaskbar: true, backgroundMaterial: 'acrylic' },
  noSkip: { frame: false, alwaysOnTop: true, backgroundMaterial: 'acrylic' },
  noTop: { frame: false, skipTaskbar: true, backgroundMaterial: 'acrylic' },
  noAcrylic: { frame: false, alwaysOnTop: true, skipTaskbar: true },
  plain: {},
};
const hw = w => { const b = w.getNativeWindowHandle(); return (b.length >= 8 ? b.readBigUInt64LE(0) : BigInt(b.readUInt32LE(0))).toString(); };
app.whenReady().then(async () => {
  const ws = {};
  for (const [k, o] of Object.entries(V)) { ws[k] = new BrowserWindow({ width: 300, height: 200, show: false, ...o }); ws[k].loadURL('data:text/html,<h1>' + k); }
  await new Promise(r => setTimeout(r, 1500));
  for (const w of Object.values(ws)) w.show();
  await new Promise(r => setTimeout(r, 1500));
  for (const w of Object.values(ws)) w.hide();
  fs.writeFileSync(process.env.OUT, Object.entries(ws).map(([k, w]) => `${k} ${hw(w)}`).join('\n'));
  while (!fs.existsSync(process.env.GO)) await new Promise(r => setTimeout(r, 200));
  for (const k of Object.keys(V)) { ws[k].show(); ws[k].focus(); await new Promise(r => setTimeout(r, 400)); }
  fs.writeFileSync(process.env.GO + '.done', 'x');
  await new Promise(r => setTimeout(r, 4000));
  app.exit(0);
});
