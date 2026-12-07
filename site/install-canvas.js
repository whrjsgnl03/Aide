// "설치는 2분이면 돼요" — HTML-in-Canvas 로 그리는 설치 안내 애니메이션 (story-canvas.js 와 같은 방식).
// 왼쪽: 네 단계 목록(지금 단계만 밝게). 오른쪽: 단계마다 진짜 HTML 로 만든 맥 화면이 띠로 생기고 흩어진다.
//   1 GitHub Releases 에서 Aide.dmg 받기(누르면 막대가 참) → 2 Applications 로 끌기 → 3 시스템 설정 "그래도 열기" → 4 설정 도우미(진행 막대 끝까지)
// 스크롤 = 진행. 지원 안 하면·움직임 줄이기면 원래 설치 패널 그대로.
(() => {
  const sec = document.getElementById("install"), panel = sec && sec.querySelector(".install");
  if (!panel || matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  const probe = document.createElement("canvas"); probe.setAttribute("content", "drawable");
  if (probe.content !== "drawable" || !("drawElementImage" in CanvasRenderingContext2D.prototype)) return;

  const ko = () => document.documentElement.lang === "ko";
  const T = (k, e) => (ko() ? k : e);
  const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
  const ss = (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };
  const lerp = (a, b, t) => a + (b - a) * t;
  const N = 4, BAND = 2.9;   // 단계 하나 = 화면 높이 2.9배 스크롤

  const pin = document.createElement("div"); pin.className = "hic-pin";
  const cv = document.createElement("canvas"); cv.className = "hic-cv"; cv.setAttribute("content", "drawable");
  cv.setAttribute("aria-label", "Aide 설치 안내 애니메이션");
  pin.append(cv); sec.prepend(pin);
  const mk = (cls, html = "") => { const e = document.createElement("div"); e.className = cls; e.setAttribute("drawable", ""); e.innerHTML = html; cv.append(e); return e; };

  const head = mk("ic-head");
  const steps = Array.from({ length: N }, () => mk("ic-step"));
  const scenes = [mk("ic-scene ic-gh"), mk("ic-scene ic-dmg"), mk("ic-scene ic-sec"), mk("ic-scene ic-setup")];
  const appIcon = mk("ic-app", '<img src="assets/icon-512.png" alt="">');
  const toast = mk("ic-toast");

  function fill() {
    const pre = panel.querySelector("#prerelease"), h2 = panel.querySelector("h2"), sub = panel.querySelector(".sub");
    head.innerHTML = (pre && !pre.hidden ? `<p class="pre">${pre.innerHTML}</p>` : "") + `<h2>${h2.innerHTML}</h2><p>${sub.innerHTML}</p>`;
    const lis = [...panel.querySelectorAll(".steps li")];
    steps.forEach((s, i) => { s.innerHTML = `<i>${i + 1}</i><div>${lis[i] ? lis[i].innerHTML : ""}</div>`; });
    scenes[0].innerHTML = `
      <div class="w-bar"><span class="d"><i></i><i></i><i></i></span><span class="url">github.com/whrjsgnl03/Aide/releases</span></div>
      <div class="w-body"><div class="rel"><b>Aide</b> <span class="tag">${T("최신", "Latest")}</span></div>
        <p class="muted">${T("에셋", "Assets")}</p>
        <div class="asset"><span class="fi"></span><span class="nm">Aide.dmg</span><span class="sz">374 MB</span></div>
        <div class="asset dim"><span class="fi"></span><span class="nm">Source code (zip)</span><span class="sz"></span></div></div>`;
    scenes[1].innerHTML = `
      <div class="w-bar"><span class="d"><i></i><i></i><i></i></span><span class="url">Aide</span></div>
      <div class="w-body dmgbody"><div class="slot"><span class="ghost-app"></span><em>Aide</em></div>
        <svg class="arr" viewBox="0 0 60 20"><path d="M2 10h50M44 3l8 7-8 7" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg>
        <div class="slot folder"><span class="fold"></span><em>Applications</em></div></div>`;
    scenes[2].innerHTML = `
      <div class="w-bar"><span class="d"><i></i><i></i><i></i></span><span class="url">${T("시스템 설정", "System Settings")}</span></div>
      <div class="secbody"><div class="side"><span>${T("일반", "General")}</span><span>${T("손쉬운 사용", "Accessibility")}</span><span class="on">${T("개인정보 보호 및 보안", "Privacy & Security")}</span><span>${T("데스크탑 및 Dock", "Desktop & Dock")}</span></div>
        <div class="main"><b>${T("보안", "Security")}</b><p>${T("“Aide”은(는) 확인되지 않은 개발자의 앱이라 사용이 차단되었습니다.", "“Aide” was blocked to protect your Mac.")}</p>
          <span class="open">${T("그래도 열기", "Open Anyway")}</span></div></div>`;
    scenes[3].innerHTML = `<img src="assets/setup-${ko() ? "ko" : "en"}.png" alt=""><div class="prog"><i></i></div>`;
    toast.textContent = ""; dmgBar.last = -1;
  }

  const ctx = cv.getContext("2d");
  let W = 0, H = 0, dpr = 1;
  function size() { dpr = Math.min(devicePixelRatio || 1, 2); W = innerWidth; H = innerHeight; cv.width = Math.round(W * dpr); cv.height = Math.round(H * dpr); }
  const top0 = () => sec.getBoundingClientRect().top + scrollY;
  let ps = null, lastT = performance.now();
  function prog() {
    const now = performance.now(), dt = Math.min(0.1, (now - lastT) / 1000); lastT = now;
    const target = (scrollY - top0()) / (BAND * innerHeight);
    if (ps === null || Math.abs(target - ps) > 2) ps = target; else ps += (target - ps) * Math.min(1, dt * 2);
    return ps;
  }

  function strips(el, x, y, w, n, f) {
    const ew = el.offsetWidth, eh = el.offsetHeight; if (!ew || !eh) return 0;
    const k = w / ew, sh = eh / n, os = []; let still = true;
    for (let i = 0; i < n; i++) { const o = f(i / (n - 1 || 1)); if (Math.abs(o.dx) > 0.05 || Math.abs(o.dy) > 0.05 || o.a < 0.995) still = false; os.push(o); }
    try {
      if (still) ctx.drawElementImage(el, x, y, w, eh * k, { preserveElementGeometry: true });
      else for (let i = 0; i < n; i++) {
        const o = os[i]; if (o.a <= 0.01) continue; ctx.globalAlpha = clamp(o.a);
        const hh = Math.min(sh + 0.5, eh - i * sh);
        ctx.drawElementImage(el, 0, i * sh, ew, hh, x + o.dx, y + i * sh * k + o.dy, w, hh * k, { preserveElementGeometry: true });
      }
    } catch {}
    ctx.globalAlpha = 1; return eh * k;
  }
  const appear = (vin, vout) => s => {
    const a = clamp(vin * 1.7 - s * 0.7), b = clamp(vout * 1.7 - (1 - s) * 0.7);
    return { dx: -((1 - a) ** 2) * 90 + b * b * 140, dy: -b * 24, a: a * (1 - b) };
  };
  const fade = a => () => ({ dx: 0, dy: 0, a });
  function at(el, root, ox, oy, k) { let x = 0, y = 0; for (let e = el; e && e !== root; e = e.offsetParent) { x += e.offsetLeft; y += e.offsetTop; }
    return { x: ox + x * k, y: oy + y * k, w: el.offsetWidth * k, h: el.offsetHeight * k, cx: ox + (x + el.offsetWidth / 2) * k, cy: oy + (y + el.offsetHeight / 2) * k }; }
  function arrowCursor(x, y, down, a) {
    if (a <= 0) return; ctx.save(); ctx.globalAlpha = a; ctx.translate(x, y); const s = down ? 0.85 : 1; ctx.scale(s, s);
    ctx.beginPath(); ctx.moveTo(0, 0); ctx.lineTo(0, 20); ctx.lineTo(5, 15.5); ctx.lineTo(8.5, 22.5); ctx.lineTo(11.5, 21); ctx.lineTo(8, 14); ctx.lineTo(14.5, 14); ctx.closePath();
    ctx.fillStyle = "#fff"; ctx.strokeStyle = "#111"; ctx.lineWidth = 1.3; ctx.shadowColor = "rgba(0,0,0,.5)"; ctx.shadowBlur = 6; ctx.fill(); ctx.shadowBlur = 0; ctx.stroke(); ctx.restore();
  }
  function shadowBox(x, y, w, h, r, a) {
    if (a <= 0.02) return; ctx.save(); ctx.globalAlpha = a * 0.9; ctx.shadowColor = "rgba(0,0,0,.75)"; ctx.shadowBlur = 60; ctx.shadowOffsetY = 24;
    ctx.fillStyle = "#0d0d14"; ctx.beginPath(); ctx.roundRect(x + 6, y + 6, w - 12, h - 12, r); ctx.fill(); ctx.restore();
  }
  const dmgBar = { last: -1 };

  function paint() {
    ctx.reset(); ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    const p = prog(), small = W < 860, cur = clamp(Math.floor(p), 0, N - 1);
    const left = Math.max(24, W / 2 - 540);
    const sw = small ? Math.min(W - 40, 520) : Math.min(600, W * 0.48);
    const sx = small ? (W - sw) / 2 : W - sw - Math.max(56, W / 2 - 540);
    const lw = small ? W - 48 : Math.min(440, sx - left - 48);
    const enter = ss(-0.9, -0.05, p), leave = ss(N - 0.15, N + 0.25, p), vis = enter * (1 - leave);

    // 머리글
    const hy = small ? 76 : H / 2 - 230;
    const hh = strips(head, left, hy, small ? W - 48 : lw, 8, appear(enter, leave));

    // 왼쪽 단계 목록 — 지금 단계만 밝게, 넓은 화면만 (좁으면 지금 단계 하나만 화면 아래)
    if (!small) {
      let y = hy + hh + 26;
      steps.forEach((s, i) => {
        const on = clamp(1 - Math.abs(p - (i + 0.5)) * 1.6 + 0.4), a = (0.32 + 0.68 * on) * vis;
        const h = strips(s, left + on * 10, y, lw, 1, fade(a));
        if (on > 0.05) { ctx.globalAlpha = on * vis; ctx.fillStyle = "#8f78f5"; ctx.beginPath(); ctx.roundRect(left - 14, y + 4, 3, h - 8, 2); ctx.fill(); ctx.globalAlpha = 1; }
        y += h + 14;
      });
    }

    // 오른쪽 장면들
    let sy = 0;
    scenes.forEach((sc, i) => {
      const vin = i === 0 ? enter : ss(i - 0.12, i + 0.15, p), vout = i === N - 1 ? leave : ss(i + 0.85, i + 0.98, p);
      if (vin <= 0 || vout >= 1) return;
      const k = sw / sc.offsetWidth, h = sc.offsetHeight * k;
      const y = small ? hy + hh + 20 : H / 2 - h / 2 + 10; sy = y;
      shadowBox(sx, y, sw, h, 14 * k, vin * (1 - vout));
      strips(sc, sx, y, sw, 22, appear(vin, vout));
      const t = p - i, A = vin * (1 - vout);

      if (i === 0) {   // 받기: 커서가 Aide.dmg 를 누르면 아래 알림 막대가 참
        const row = at(sc.querySelector(".asset"), sc, sx, y, k);
        const c = { x: lerp(sx + sw * 0.7, row.x + row.w * 0.3, ss(0.15, 0.32, t)), y: lerp(y + h + 30, row.cy, ss(0.15, 0.32, t)) };
        sc.querySelector(".asset").classList.toggle("hot", t > 0.3);
        arrowCursor(c.x, c.y, t > 0.32 && t < 0.37, A * ss(0.08, 0.15, t));
        const f = ss(0.38, 0.72, t), pct = Math.round(f * 100);
        if (pct !== dmgBar.last) { dmgBar.last = pct; toast.innerHTML = `<span class="fi"></span><span class="tx"><b>Aide.dmg</b><em>${pct < 100 ? `${Math.round(374 * f)} / 374 MB` : T("다운로드 완료", "Downloaded")}</em></span><span class="bar"><i style="width:${pct}%"></i></span>`; }
        const tw2 = Math.min(sw * 0.7, 340);
        if (t > 0.36) strips(toast, sx + sw - tw2 - 12, y + h + 14, tw2, 4, appear(ss(0.36, 0.46, t) * vin, vout));
      }
      if (i === 1) {   // 끌기: 아이콘이 화살표를 지나 Applications 로
        const from = at(sc.querySelector(".ghost-app"), sc, sx, y, k), to = at(sc.querySelector(".fold"), sc, sx, y, k);
        const f = ss(0.25, 0.62, t), lift = Math.sin(f * Math.PI) * 26 * k;
        const aw = from.w * (1 + 0.12 * Math.sin(f * Math.PI)), ax = lerp(from.cx, to.cx, f) - aw / 2, ay = lerp(from.cy, to.cy, f) - aw / 2 - lift;
        sc.querySelector(".folder").classList.toggle("hot", f > 0.85);
        const inFolder = t > 0.66;
        if (A > 0.01 && !inFolder) strips(appIcon, ax, ay, aw, 1, fade(A));
        arrowCursor(ax + aw * 0.6, ay + aw * 0.65, f > 0 && f < 1, A * ss(0.1, 0.2, t) * (1 - ss(0.72, 0.8, t)));
      }
      if (i === 2) {   // 그래도 열기
        const b = at(sc.querySelector(".open"), sc, sx, y, k);
        const c = { x: lerp(sx + sw * 0.3, b.cx, ss(0.2, 0.42, t)), y: lerp(y + h * 0.9, b.cy, ss(0.2, 0.42, t)) };
        sc.querySelector(".open").classList.toggle("hot", t > 0.45);
        arrowCursor(c.x, c.y, t > 0.44 && t < 0.5, A * ss(0.12, 0.2, t));
      }
      if (i === 3) {   // 설정 도우미: 진행 막대가 끝까지
        const f = ss(0.15, 0.75, t);
        const bar = sc.querySelector(".prog i"), w = Math.round(f * 100) + "%"; if (bar.style.width !== w) bar.style.width = w;
        sc.classList.toggle("done", f >= 1);
      }
    });

    // 좁은 화면: 지금 단계 글을 장면 아래에
    if (small) steps.forEach((s, i) => {
      const vin = i === 0 ? enter : ss(i - 0.12, i + 0.15, p), vout = i === N - 1 ? leave : ss(i + 0.85, i + 0.98, p);
      if (vin <= 0 || vout >= 1) return;
      const sc = scenes[i], h = sc.offsetHeight * sw / sc.offsetWidth;
      strips(s, 24, (sy || hy + hh + 20) + h + (i === 0 ? 96 : 32), W - 48, 6, appear(vin, vout));
    });

    // 진행 점
    if (vis > 0) for (let i = 0; i < N; i++) {
      const on = i === cur, x = small ? W - 14 : W - 28, yy = H / 2 - (N - 1) * 9 + i * 18;
      ctx.globalAlpha = vis * (on ? 1 : 0.35); ctx.fillStyle = on ? "#b9a8ff" : "#fff";
      ctx.beginPath(); ctx.roundRect(x - 3, yy - (on ? 9 : 3), 6, on ? 18 : 6, 3); ctx.fill(); ctx.globalAlpha = 1;
    }
  }

  let near = false, raf = 0;
  cv.onpaint = paint;
  const tick = () => { raf = 0; if (!near) return; cv.requestPaint(); raf = requestAnimationFrame(tick); };
  new IntersectionObserver(([e]) => { near = e.isIntersecting; if (near && !raf) raf = requestAnimationFrame(tick); }, { rootMargin: "200px" }).observe(sec);
  addEventListener("resize", size);
  document.documentElement.classList.add("hic-install-on");
  sec.style.height = `calc(${N * BAND * 100}vh + 100vh)`;
  size(); fill();
  // 출시 여부(머리글 배지)는 늦게 정해진다 → 잠깐 뒤 한 번 더
  setTimeout(fill, 2500);
  window.aideInstall = { relang() { fill(); }, top(i) { return top0() + (i + 0.5) * BAND * innerHeight; } };
})();
