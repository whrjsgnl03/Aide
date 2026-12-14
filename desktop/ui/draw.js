// 그림 창 하나 = 화면 위 층 또는 칠판. 메인이 {target, clear, shapes} 를 보낸다. 화면 좌표는 실제 픽셀 → 창 안 좌표로 나눔(scale).
(() => {
  const A = window.aide;
  const q = new URLSearchParams(location.search), kind = q.get('kind') || 'screen';
  let scale = Number(q.get('scale') || 1), lang = 'ko';
  document.body.className = kind;
  const T = (ko, en) => (lang === 'ko' ? ko : en);
  const svg = document.getElementById('svg');
  function words() {
    document.getElementById('title').textContent = T('그림판', 'Board');
    document.getElementById('close').textContent = kind === 'screen' ? T('✕ 그림 지우기', '✕ Clear drawing') : '✕';
  }
  A.onDraw(d => {
    if (d.scale) scale = d.scale;
    if (d.clear) svg.innerHTML = '';
    svg.insertAdjacentHTML('beforeend', d.shapes.map(s => window.AideDraw.svg(s, kind === 'screen' ? 1 / scale : 1)).join(''));
    document.getElementById('bar').hidden = !svg.childElementCount;
  });
  A.onInfo(i => { lang = i.lang; words(); });
  A.info().then(i => { lang = i.lang; words(); });
  const close = document.getElementById('close');
  close.onclick = () => A.drawClear(kind);
  // 화면 층은 클릭이 뒤로 — 지우기 버튼 위에서만 마우스를 받는다
  if (kind === 'screen') {
    close.addEventListener('mouseenter', () => A.drawMouse(true));
    close.addEventListener('mouseleave', () => A.drawMouse(false));
  }
})();
