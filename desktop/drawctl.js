// 그리기 (메인 프로세스): aide-core 의 {t:'draw'} 를 화면 층·칠판 창으로. 맥 DrawingController 와 같은 규칙 —
// 그림은 새 질문에도 남고, ✕ · Esc · AI 의 clear 로만 지운다.
class DrawController {
  /** wins: { screen, board } — 각각 send(d)·show(bool) 를 가진 것 (진짜는 makeWindows 가 만든다) */
  constructor(wins) { this.wins = wins; this.count = { screen: 0, board: 0 }; }

  onCore(m) {
    if (m.t !== 'draw') return;
    const k = m.target === 'board' ? 'board' : 'screen', w = this.wins[k];
    if (!w) return;
    if (m.clear) this.count[k] = 0;
    this.count[k] += m.shapes.length;
    w.send({ clear: !!m.clear, shapes: m.shapes });
    w.show(this.count[k] > 0);
  }

  clear(k) { const w = this.wins[k]; if (!w) return; this.count[k] = 0; w.send({ clear: true, shapes: [] }); w.show(false); }
  clearAll() { this.clear('board'); this.clear('screen'); }
  get any() { return this.count.screen + this.count.board > 0; }
}

/** 진짜 창 두 개 (Electron) */
function makeWindows({ BrowserWindow, screen, path, prefs }) {
  const disp = () => screen.getPrimaryDisplay();
  const sw = new BrowserWindow({
    ...disp().bounds, show: false, frame: false, transparent: true, resizable: false, movable: false, focusable: false,
    skipTaskbar: true, hasShadow: false, alwaysOnTop: true, title: 'Aide drawing', webPreferences: prefs,
  });
  sw.setAlwaysOnTop(true, 'screen-saver');
  sw.setIgnoreMouseEvents(true, { forward: true });
  sw.loadFile(path.join(__dirname, 'ui', 'draw.html'), { query: { kind: 'screen', scale: String(disp().scaleFactor) } });

  const bw = new BrowserWindow({
    width: 720, height: 474, show: false, frame: false, transparent: true, resizable: false, focusable: false,
    skipTaskbar: true, alwaysOnTop: true, title: 'Aide board', webPreferences: prefs,
  });
  bw.loadFile(path.join(__dirname, 'ui', 'draw.html'), { query: { kind: 'board' } });
  let placed = false;   // 끌어 옮긴 자리는 앱을 끌 때까지 기억 (맥과 같음)

  const wrap = (w, onShow) => ({
    win: w,
    send: d => w.webContents.send('draw', { ...d, scale: disp().scaleFactor }),
    show: v => {
      if (v && !w.isVisible()) { onShow(); w.showInactive(); }
      if (!v && w.isVisible()) w.hide();
    },
  });
  return {
    screen: wrap(sw, () => { sw.setBounds(disp().bounds); }),
    board: wrap(bw, () => {
      if (placed) return;
      const a = disp().workArea;
      bw.setPosition(Math.round(a.x + (a.width - 720) / 2), Math.round(a.y + a.height - 474 - 140));
      placed = true;
    }),
  };
}

module.exports = { DrawController, makeWindows };
