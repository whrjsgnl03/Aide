// "할 수 있는 일" — HTML-in-Canvas(Chrome 157+: <canvas content="drawable"> + ctx.drawElementImage) 로 그리는 설명 애니메이션.
// 진짜 HTML(글·맥 화면 모형)을 캔버스 안에 두고, 가로 띠로 잘라 그려서 글자가 생기고·바뀌고·흩어진다.
// 마우스를 대면 띠가 물처럼 밀리고, 누르면 물결이 퍼진다. 스크롤 = 진행(되감기 가능).
// 지원 안 하는 브라우저·움직임 줄이기면 아무것도 안 하고 원래 여섯 칸 카드가 그대로 보인다.
(() => {
  const story = document.getElementById("story");
  if (!story || matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  const probe = document.createElement("canvas"); probe.setAttribute("content", "drawable");
  if (probe.content !== "drawable" || !("drawElementImage" in CanvasRenderingContext2D.prototype)) return;

  const ko = () => document.documentElement.lang === "ko";
  const T = (k, e) => (ko() ? k : e);
  const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
  const ss = (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };
  const N = 6, BAND = 3.3;   // 장면 하나 = 화면 높이 3.3배 스크롤 (0.9·1.5·2.2·2.8 은 너무 민감했음)

  // ───────── 캔버스 안의 진짜 HTML ─────────
  const pin = document.createElement("div"); pin.className = "hic-pin";
  const cv = document.createElement("canvas"); cv.id = "hicCanvas"; cv.setAttribute("content", "drawable");
  cv.setAttribute("aria-label", "Aide 설명 애니메이션");
  pin.append(cv); story.prepend(pin);
  const mk = (cls, html = "") => { const e = document.createElement("div"); e.className = cls; e.setAttribute("drawable", ""); e.innerHTML = html; cv.append(e); return e; };

  const beats = Array.from({ length: N }, () => mk("hc-beat"));
  const mock = mk("hc-mock");
  const key = mk("hc-key", "<span>⌥</span><small>option</small>");
  const says = Array.from({ length: N }, () => mk("hc-say"));
  const ais = ["Claude", "Codex", "Antigravity"].map(n => mk("hc-ai", n));
  const hint = mk("hc-hint");

  const REPLY = () => T("네, 참석할게요. 금요일 3시에 뵙겠습니다!", "Yes, I'll be there. See you Friday at 3!");
  const SAY = () => [
    null,
    ["s-you", T("🎙 “이 메일 답장 써 줘”", "🎙 “Draft a reply to this email”")],
    ["s-aide", T("메일 읽는 중…", "Reading the email…")],
    ["s-aide s-ask", T("답장 썼어요. 보내기 전에 물어볼게요 — 보낼까요?", "Reply drafted. I'll ask before sending — send it?")],
    ["s-aide", T("설정은 오른쪽 위 톱니바퀴예요.", "Settings is the gear, top right.")],
    ["s-aide", T("오늘은 Claude, 내일은 Codex — 메뉴에서 바꿔요.", "Claude today, Codex tomorrow — switch from the menu.")],
  ];
  function fill() {
    const chaps = [...story.querySelectorAll(".chap")];
    beats.forEach((b, i) => { b.innerHTML = chaps[i] ? chaps[i].innerHTML : ""; });
    mock.innerHTML = `
      <div class="hm-bar"><span class="hm-apple"></span><b>${T("메일", "Mail")}</b><span class="hm-sp"></span><img class="m-aide" src="assets/icon-512.png" alt=""><span>9:41</span></div>
      <div class="hm-win">
        <div class="hm-tools"><span class="hm-dots"><i></i><i></i><i></i></span><span class="hm-title">${T("받은 편지함", "Inbox")}</span>
          <span class="m-gear"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3M4.9 4.9 7 7M17 17l2.1 2.1M4.9 19.1 7 17M17 7l2.1-2.1"/></svg></span></div>
        <div class="hm-mail"><div class="hm-from"><b>${T("김하늘", "Sky Kim")}</b> · ${T("금요일 회의", "Friday meeting")}</div>
          <p>${T("안녕하세요! 금요일 오후 3시 회의, 참석 가능하신가요? 장소는 3층 회의실이에요.", "Hi! Can you make the meeting on Friday at 3 PM? It's in the 3rd-floor room.")}</p></div>
        <div class="m-reply"><span class="ph">${T("답장…", "Reply…")}</span></div>
        <div class="hm-act"><span class="m-send">${T("보내기", "Send")}</span></div>
      </div>`;
    SAY().forEach((s, i) => { says[i].className = "hc-say " + (s ? s[0] : ""); says[i].textContent = s ? s[1] : ""; says[i].dataset.full = s ? s[1] : ""; });
    hint.textContent = T("제목에 마우스를 대 보세요", "Hover over the headline");
    lastReply = -1;
  }
  let lastReply = -1;

  // ───────── 상태 ─────────
  const ctx = cv.getContext("2d");
  let W = 0, H = 0, dpr = 1;
  function size() {
    dpr = Math.min(devicePixelRatio || 1, 2); W = innerWidth; H = innerHeight;
    cv.width = Math.round(W * dpr); cv.height = Math.round(H * dpr);
  }
  const mouse = { x: -9999, y: -9999, sx: -9999, sy: -9999 };
  pin.addEventListener("pointermove", e => { mouse.x = e.clientX; mouse.y = e.clientY; });
  pin.addEventListener("pointerleave", () => { mouse.x = mouse.y = -9999; });

  const top0 = () => story.getBoundingClientRect().top + scrollY;
  const prog = () => (scrollY - top0()) / (BAND * innerHeight);
  // 스크롤을 그대로 따라가지 않고 부드럽게 쫓아간다 — 휠을 확 굴려도 장면이 툭 건너뛰지 않게
  let ps = null, lastT = performance.now();
  function smoothProg() {
    const now = performance.now(), dt = Math.min(0.1, (now - lastT) / 1000); lastT = now;
    const target = prog();
    if (ps === null || Math.abs(target - ps) > 3) ps = target;   // 멀리 점프(메뉴 링크 등)는 바로
    else ps += (target - ps) * Math.min(1, dt * 2);
    return ps;
  }

  // 띠 하나의 흔들림: 마우스 근처 글자만 물처럼 밀린다 (테두리 있는 상자는 안 흔듦 — 테두리가 끊겨 보임)
  function wobble(cx, cy, x0, x1) {
    let dx = 0;
    if (mouse.sx > -999) {
      const ox = mouse.sx < x0 ? x0 - mouse.sx : mouse.sx > x1 ? mouse.sx - x1 : 0, oy = cy - mouse.sy;
      dx += Math.sin(oy / 16) * 10 * Math.exp(-((oy / 70) ** 2)) * Math.exp(-((ox / 90) ** 2));
    }
    return dx;
  }
  // 요소를 가로 띠 n 개로 잘라 그린다. f(k) → { dx, dy, a } (k: 0..1, 위→아래)
  // wob: 흔들어도 되는 세로 구간 [y0, y1] (요소 안 좌표) — 없으면 안 흔듦
  function strips(el, x, y, w, n, f, wob) {
    const ew = el.offsetWidth, eh = el.offsetHeight; if (!ew || !eh) return;
    const k = w / ew, sh = eh / n, os = [];
    let still = true;
    for (let i = 0; i < n; i++) {
      const o = f(i / (n - 1 || 1)), mid = (i + 0.5) * sh;
      if (wob && mid >= wob[0] && mid <= wob[1]) o.dx += wobble(x + w / 2, y + mid * k + o.dy, x, x + w);
      if (Math.abs(o.dx) > 0.05 || Math.abs(o.dy) > 0.05 || o.a < 0.995) still = false;
      os.push(o);
    }
    try {
      if (still) { ctx.drawElementImage(el, x, y, w, eh * k, { preserveElementGeometry: true }); return; }
      for (let i = 0; i < n; i++) {
        const o = os[i]; if (o.a <= 0.01) continue;
        ctx.globalAlpha = clamp(o.a);
        const hh = Math.min(sh + 0.5, eh - i * sh);
        ctx.drawElementImage(el, 0, i * sh, ew, hh, x + o.dx, y + i * sh * k + o.dy, w, hh * k, { preserveElementGeometry: true });
      }
    } catch {}
    ctx.globalAlpha = 1;
  }
  // 나타남(in 0→1)·사라짐(out 0→1)을 띠마다 시간차로
  const appear = (vin, vout, dir = 1) => s => {
    const a = clamp(vin * 1.7 - s * 0.7), b = clamp(vout * 1.7 - (1 - s) * 0.7);
    return { dx: -((1 - a) ** 2) * 90 * dir + b * b * 140, dy: -b * 24, a: a * (1 - b) };
  };
  function offIn(el) { let x = 0, y = 0; for (let e = el; e && e !== mock; e = e.offsetParent) { x += e.offsetLeft; y += e.offsetTop; } return { x, y, w: el.offsetWidth, h: el.offsetHeight }; }

  function scribble(c, rx, ry, f) {
    const s = -2.4, e = s + (Math.PI * 2 + 0.5) * f, n = 60;
    ctx.beginPath();
    for (let i = 0; i <= n; i++) { const t = s + (e - s) * i / n, j = 1 + Math.sin(t * 3 + 1.3) * 0.02 + (i / n - 0.5) * 0.06 * f;
      const px = c.x + rx * j * Math.cos(t), py = c.y + ry * j * Math.sin(t); i ? ctx.lineTo(px, py) : ctx.moveTo(px, py); }
    ctx.strokeStyle = "#ff4d5e"; ctx.lineWidth = 3.5; ctx.lineCap = "round"; ctx.shadowColor = "rgba(255,77,94,.6)"; ctx.shadowBlur = 10; ctx.stroke(); ctx.shadowBlur = 0;
  }
  function arrowCursor(x, y, down) {
    ctx.save(); ctx.translate(x, y); const s = down ? 0.85 : 1; ctx.scale(s, s);
    ctx.beginPath(); ctx.moveTo(0, 0); ctx.lineTo(0, 20); ctx.lineTo(5, 15.5); ctx.lineTo(8.5, 22.5); ctx.lineTo(11.5, 21); ctx.lineTo(8, 14); ctx.lineTo(14.5, 14); ctx.closePath();
    ctx.fillStyle = "#fff"; ctx.strokeStyle = "#111"; ctx.lineWidth = 1.3; ctx.shadowColor = "rgba(0,0,0,.5)"; ctx.shadowBlur = 6; ctx.fill(); ctx.shadowBlur = 0; ctx.stroke();
    ctx.restore();
  }

  // ───────── 한 장면 그리기 ─────────
  function paint() {
    ctx.reset(); ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    mouse.sx += (mouse.x - mouse.sx) * 0.18; mouse.sy += (mouse.y - mouse.sy) * 0.18;
    if (mouse.x < -999) mouse.sx = mouse.sy = -9999;
    const p = smoothProg(), small = W < 860;

    // 자리: 넓으면 왼쪽 글 · 오른쪽 맥 화면, 좁으면 위 화면 · 아래 글
    const mw = small ? Math.min(W - 40, 520) : Math.min(560, W * 0.46);
    const mh = mock.offsetHeight * mw / (mock.offsetWidth || 1);
    const mx = small ? (W - mw) / 2 : Math.max(W / 2 + 10, W - mw - Math.max(56, W / 2 - 540));
    const my = small ? 84 : H / 2 - mh / 2 - 30;
    const tw = small ? W - 52 : Math.min(440, mx - Math.max(24, W / 2 - 540) - 40);
    const tx = small ? 20 : Math.max(24, W / 2 - 540);
    const k = mw / (mock.offsetWidth || 1);
    const at = el => { const o = offIn(el); return { x: mx + o.x * k, y: my + o.y * k, w: o.w * k, h: o.h * k, cx: mx + (o.x + o.w / 2) * k, cy: my + (o.y + o.h / 2) * k }; };

    // 맥 화면: 들어올 때 띠로 모이고, 끝나면 흩어짐 / 2번 장면엔 훑는 빛
    const mIn = ss(-0.9, -0.05, p), mOut = ss(N - 0.15, N + 0.25, p);
    const scanY = p > 2 && p < 3 ? my + mh * ss(2.1, 2.75, p) : -1;
    const mVis = mIn * (1 - mOut);
    if (mVis > 0.02) { ctx.save(); ctx.globalAlpha = mVis * 0.9; ctx.shadowColor = "rgba(0,0,0,.75)"; ctx.shadowBlur = 60; ctx.shadowOffsetY = 24;
      ctx.fillStyle = "#0d0d14"; ctx.beginPath(); ctx.roundRect(mx + 6, my + 6, mw - 12, mh - 12, 16 * k); ctx.fill(); ctx.restore(); }
    strips(mock, mx, my, mw, 26, s => {
      const o = appear(mIn, mOut, -1)(s);
      if (scanY > 0) { const d = (my + s * mh - scanY) / 40; o.dx += Math.exp(-d * d) * 10 * (1 - ss(2.7, 2.82, p)); }
      return o;
    });
    if (scanY > 0) {
      ctx.globalAlpha = ss(2.05, 2.15, p) * (1 - ss(2.7, 2.82, p));
      const g = ctx.createLinearGradient(0, scanY - 40, 0, scanY + 6);
      g.addColorStop(0, "rgba(84,204,219,0)"); g.addColorStop(1, "rgba(84,204,219,.35)");
      ctx.fillStyle = g; ctx.fillRect(mx, scanY - 40, mw, 46);
      ctx.fillStyle = "rgba(160,240,255,.9)"; ctx.fillRect(mx, scanY, mw, 1.5);
      ctx.globalAlpha = 1;
    }

    // 0: 메뉴바의 Aide 가 조용히 숨 쉼
    const ai = at(mock.querySelector(".m-aide"));
    const glow = ss(-0.3, 0.2, p) * (1 - ss(0.8, 1.1, p));
    if (glow > 0) {
      const r = ai.w * (1.2 + 0.25 * Math.sin(performance.now() / 380));
      const g = ctx.createRadialGradient(ai.cx, ai.cy, 0, ai.cx, ai.cy, r * 1.8);
      g.addColorStop(0, `rgba(143,120,245,${0.7 * glow})`); g.addColorStop(1, "rgba(143,120,245,0)");
      ctx.fillStyle = g; ctx.beginPath(); ctx.arc(ai.cx, ai.cy, r * 1.8, 0, 7); ctx.fill();
    }

    // 3: 답장 글자가 실제로 입력됨 (DOM 이 바뀌면 다음 프레임 그림에 반영)
    const rep = mock.querySelector(".m-reply"), full = REPLY();
    const typed = Math.round([...full].length * ss(3.2, 3.62, p));
    if (typed !== lastReply) { lastReply = typed; rep.innerHTML = typed ? [...full].slice(0, typed).join("") + (typed < [...full].length ? '<i class="car"></i>' : "") : `<span class="ph">${T("답장…", "Reply…")}</span>`; rep.classList.toggle("focus", p > 3.15 && p < 3.9); }
    mock.querySelector(".m-send").classList.toggle("hold", p > 3.68 && p < 4.05);

    // 왼쪽(아래) 글: 장면마다 생기고, 다음 장면에서 흩어진다
    beats.forEach((b, i) => {
      const vin = i === 0 ? ss(-0.7, -0.1, p) : ss(i - 0.12, i + 0.18, p);
      const vout = i === N - 1 ? ss(N - 0.1, N + 0.3, p) : ss(i + 0.8, i + 0.98, p);
      if (vin <= 0 || vout >= 1) return;
      const by = small ? my + mh + 96 : H / 2 - b.offsetHeight * (tw / b.offsetWidth) / 2;
      const h2 = b.querySelector("h2");
      strips(b, tx, by, tw, 22, appear(vin, vout), h2 ? [h2.offsetTop - 6, h2.offsetTop + h2.offsetHeight + 6] : null);
    });

    // ⌥ 키: 1번 장면에서 눌림
    const kIn = ss(0.85, 1.15, p), kOut = ss(1.8, 2.05, p);
    if (kIn > 0 && kOut < 1) {
      const down = p > 1.15 && p < 1.75;
      key.classList.toggle("down", down);
      const kw = 92 * (small ? 0.8 : 1), kh = kw * 84 / 92, sw0 = Math.min(mw * 0.86, 440);
      const kx = small ? mx + mw / 2 - kw / 2 : Math.max(mx - kw * 0.5, mx + (mw - sw0) / 2 - kw - 16);
      const ky = small ? my + mh * 0.5 - kh / 2 : my + mh + 16 + 24 - kh / 2;
      const kv = kIn * (1 - kOut);
      if (down && kv > 0.5) {   // 눌린 키 뒤 보라 빛 (CSS 그림자 대신)
        const g = ctx.createRadialGradient(kx + kw / 2, ky + kh / 2, kw * 0.2, kx + kw / 2, ky + kh / 2, kw * 1.1);
        g.addColorStop(0, `rgba(143,120,245,${0.55 * kv})`); g.addColorStop(1, "rgba(143,120,245,0)");
        ctx.fillStyle = g; ctx.fillRect(kx - kw, ky - kh, kw * 3, kh * 3);
      }
      strips(key, kx, ky, kw, 10, appear(kIn, kOut));
    }

    // 말풍선: 장면마다 한 글자씩 쓰이고 바뀜
    const sw = Math.min(mw * 0.86, 440);
    says.forEach((s, i) => {
      if (!s.dataset.full) return;
      const vin = ss(i + 0.05, i + 0.2, p), vout = ss(i + 0.82, i + 0.97, p);
      if (vin <= 0 || vout >= 1) return;
      const chars = [...s.dataset.full], n = Math.max(1, Math.round(chars.length * ss(i + 0.08, i + 0.4, p)));
      const want = chars.slice(0, n).join(""); if (s.textContent !== want) s.textContent = want;
      const sh = s.offsetHeight * sw / (s.offsetWidth || 1);
      strips(s, mx + (mw - sw) / 2, my + mh + 16, sw, 6, appear(vin, vout));
      void sh;
    });

    // 커서: 3번 장면은 답장칸 → 보내기, 4번은 톱니바퀴
    if (p > 3 && p < 4.95) {
      const rp = at(rep), sd = at(mock.querySelector(".m-send")), gr = at(mock.querySelector(".m-gear"));
      const start = { x: mx + mw * 0.5, y: my + mh + 30 };
      let c = start;
      const lerp = (a, b, t) => ({ x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t });
      if (p < 3.2) c = lerp(start, { x: rp.x + 30, y: rp.cy }, ss(3.02, 3.18, p));
      else if (p < 3.65) c = { x: rp.x + 30, y: rp.cy };
      else if (p < 4) c = lerp({ x: rp.x + 30, y: rp.cy }, { x: sd.cx, y: sd.cy }, ss(3.62, 3.74, p));
      else c = lerp({ x: sd.cx, y: sd.cy }, { x: gr.cx + 4, y: gr.cy + 4 }, ss(4.05, 4.25, p));
      ctx.globalAlpha = ss(3, 3.06, p) * (1 - ss(4.85, 4.95, p));
      arrowCursor(c.x, c.y, (p > 3.15 && p < 3.2) || (p > 3.72 && p < 3.8));
      ctx.globalAlpha = 1;
      // 4: 톱니바퀴에 동그라미
      const f = ss(4.25, 4.55, p) * (1 - ss(4.85, 4.97, p));
      if (f > 0) { ctx.globalAlpha = 1 - ss(4.85, 4.97, p); scribble({ x: gr.cx, y: gr.cy }, gr.w * 1.25 + 8, gr.h * 1.25 + 8, ss(4.25, 4.55, p)); ctx.globalAlpha = 1; }
    }

    // 5: AI 이름이 띠로 바뀐다 Claude → Codex → Antigravity
    if (p > 5 && p < N + 0.3) {
      const veil = ss(5.02, 5.15, p) * (1 - ss(N - 0.1, N + 0.2, p));
      ctx.fillStyle = `rgba(8,8,16,${0.72 * veil})`; ctx.beginPath(); ctx.roundRect(mx + 1, my + 30 * k, mw - 2, mh - 31 * k, 14 * k); ctx.fill();
      ais.forEach((a, i) => {
        const s0 = 5.1 + i * 0.27, vin = ss(s0, s0 + 0.1, p), vout = i === 2 ? ss(N - 0.1, N + 0.2, p) : ss(s0 + 0.22, s0 + 0.3, p);
        if (vin <= 0 || vout >= 1) return;
        const aw = Math.min(mw * 0.8, a.offsetWidth * (small ? 0.7 : 1));
        const ah = a.offsetHeight * aw / a.offsetWidth;
        strips(a, mx + (mw - aw) / 2, my + mh / 2 - ah / 2, aw, 14, appear(vin, vout), [0, 1e4]);
      });
    }

    // 진행 점 + 안내
    const cur = clamp(Math.floor(p), 0, N - 1), vis = ss(-0.4, 0, p) * (1 - ss(N - 0.1, N + 0.2, p));
    if (vis > 0) {
      for (let i = 0; i < N; i++) {
        const on = i === cur, x = small ? W - 14 : W - 28, y = H / 2 - (N - 1) * 9 + i * 18;
        ctx.globalAlpha = vis * (on ? 1 : 0.35); ctx.fillStyle = on ? "#b9a8ff" : "#fff";
        ctx.beginPath(); ctx.roundRect(x - 3, y - (on ? 9 : 3), 6, on ? 18 : 6, 3); ctx.fill();
      }
      if (!small) { const hw = Math.min(360, hint.offsetWidth); strips(hint, tx + 4, Math.min(H - 90, H / 2 + 170), hw, 2, () => ({ dx: 0, dy: 0, a: vis * 0.7 })); }
      ctx.globalAlpha = 1;
    }
  }

  // ───────── 돌리기 ─────────
  let near = false, raf = 0;
  cv.onpaint = paint;
  const tick = () => { raf = 0; if (!near) return; cv.requestPaint(); raf = requestAnimationFrame(tick); };
  new IntersectionObserver(([e]) => { near = e.isIntersecting; if (near && !raf) raf = requestAnimationFrame(tick); }, { rootMargin: "200px" }).observe(story);
  addEventListener("resize", size);

  document.documentElement.classList.add("hic-on");
  story.style.height = `calc(${N * BAND * 100}vh + 100vh)`;
  size(); fill();
  window.aideStory = {
    relang() { fill(); },
    top(i) { return top0() + (i + 0.45) * BAND * innerHeight; },
  };
})();
