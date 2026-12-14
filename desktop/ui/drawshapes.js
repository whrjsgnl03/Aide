// 도형 JSON(aide-core 가 보내는 것, 좌표 확정) → SVG 조각. 브라우저·node 시험 둘 다.
(function (root) {
  const COLORS = { red: '#ff4d5e', yellow: '#ffd23f', blue: '#4f9dff', green: '#3fd68a', white: '#ffffff', orange: '#ff9f40' };
  const esc = t => String(t).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
  const n = v => Math.round(Number(v) * 10) / 10;

  function svg(s, k = 1) {
    const c = COLORS[s.color] || COLORS.yellow, W = 4;
    const P = p => [n(p[0] * k), n(p[1] * k)];
    switch (s.type) {
      case 'arrow': {
        const [x1, y1] = P(s.from), [x2, y2] = P(s.to), a = Math.atan2(y2 - y1, x2 - x1), h = 16;
        const l = [x2 - h * Math.cos(a - 0.45), y2 - h * Math.sin(a - 0.45)], r = [x2 - h * Math.cos(a + 0.45), y2 - h * Math.sin(a + 0.45)];
        return `<g><line x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}" stroke="${c}" stroke-width="${W}" stroke-linecap="round"/>` +
               `<path d="M${n(l[0])},${n(l[1])} L${x2},${y2} L${n(r[0])},${n(r[1])}" fill="none" stroke="${c}" stroke-width="${W}" stroke-linecap="round" stroke-linejoin="round"/></g>`;
      }
      case 'circle': { const [x, y] = P(s.center); return `<g><circle cx="${x}" cy="${y}" r="${n(s.radius * k)}" fill="none" stroke="${c}" stroke-width="${W}"/></g>`; }
      case 'box': { const [x, y] = P(s.rect), [w, h] = [n(s.rect[2] * k), n(s.rect[3] * k)];
        return `<g><rect x="${x}" y="${y}" width="${w}" height="${h}" rx="6" fill="none" stroke="${c}" stroke-width="${W}"/></g>`; }
      case 'highlight': { const [x, y] = P(s.rect), [w, h] = [n(s.rect[2] * k), n(s.rect[3] * k)];
        return `<g><rect x="${x}" y="${y}" width="${w}" height="${h}" rx="3" fill="${c}" fill-opacity=".32"/></g>`; }
      case 'text': { const [x, y] = P(s.at), size = n((s.size || 18) * k);
        return `<g><text x="${x}" y="${y}" font-size="${size}" font-weight="700" text-anchor="middle" dominant-baseline="central" fill="${c}" stroke="#000" stroke-opacity=".55" stroke-width="3" paint-order="stroke">${esc(s.text)}</text></g>`; }
      case 'number': { const [x, y] = P(s.at), r = n(14 * k);
        return `<g><circle cx="${x}" cy="${y}" r="${r}" fill="${c}"/><text x="${x}" y="${y}" font-size="${n(16 * k)}" font-weight="800" text-anchor="middle" dominant-baseline="central" fill="#111">${esc(s.n)}</text></g>`; }
      case 'line': { const pts = (s.points || []).map(P).map(p => p.join(',')).join(' ');
        return `<g><polyline points="${pts}" fill="none" stroke="${c}" stroke-width="${W}" stroke-linecap="round" stroke-linejoin="round"/></g>`; }
      default: return '';
    }
  }
  const api = { svg, COLORS };
  if (typeof module !== 'undefined') module.exports = api; else root.AideDraw = api;
})(this);
