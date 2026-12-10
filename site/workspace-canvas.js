// "한눈에 보고, 이름 하나로 반복해요" — HTML-in-Canvas 로 그리는 메인 창·v1.3 핵심 기능 애니메이션.
// story-canvas.js · cases-canvas.js · install-canvas.js 와 동일한 엔진·속도(장면당 약 4.2초):
//   1 루틴 · 예약 (실제 메인 창 + 에이전트 커서가 실행 클릭 + 파동)
//   2 한 일 · 되돌리기 (실제 타임라인 + 에이전트 커서가 되돌리기 클릭)
//   3 내장 초고속 접근성 · Chrome/Aside · 에이전트 커서 (요소 하이라이트 + 이중 파동 + 52ms)
//   4 설정 · AI 전환 & GPU 컴패니언 (실제 설정 창 + AI 전환 하이라이트 + 60~120fps)
// 지원 안 하는 브라우저·움직임 줄이기면 원래 유리판(#workspace > .ws)이 그대로 보인다.
(() => {
  const sec = document.getElementById("workspace"), panel = sec && sec.querySelector(".ws");
  if (!panel || matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  const probe = document.createElement("canvas"); probe.setAttribute("content", "drawable");
  if (probe.content !== "drawable" || !("drawElementImage" in CanvasRenderingContext2D.prototype)) return;

  const ko = () => document.documentElement.lang === "ko";
  const T = (k, e) => (ko() ? k : e);
  const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
  const ss = (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };
  const lerp = (a, b, t) => a + (b - a) * t;
  const N = 4, BAND = 2.9;   // install-canvas.js 와 동일 (auto-scroll 0.685H/s → 장면당 4.23초 통일)

  const pin = document.createElement("div"); pin.className = "hic-pin";
  const cv = document.createElement("canvas"); cv.className = "hic-cv hic-ws"; cv.setAttribute("content", "drawable");
  cv.setAttribute("aria-label", "Aide 메인 창 및 v1.3 기능 애니메이션");
  pin.append(cv); sec.prepend(pin);
  const mk = (cls, html = "") => { const e = document.createElement("div"); e.className = cls; e.setAttribute("drawable", ""); e.innerHTML = html; cv.append(e); return e; };

  const head = mk("ic-head ws-head");
  const steps = Array.from({ length: N }, () => mk("ic-step ws-step"));
  const scenes = [
    mk("ic-scene ws-scene"),
    mk("ic-scene ws-scene"),
    mk("ic-scene ws-scene ws-fast"),
    mk("ic-scene ws-scene"),
  ];
  const pill = mk("ws-pill");

  function fill() {
    const badge = panel.querySelector(".vbadge"), h2 = panel.querySelector("h2"), sub = panel.querySelector(".sub");
    head.innerHTML = (badge ? `<span class="vbadge">${badge.innerHTML}</span>` : "")
      + `<h2>${h2 ? h2.innerHTML : ""}</h2><p>${sub ? sub.innerHTML : ""}</p>`;

    const items = [
      [
        T("루틴 · 예약 자동 실행", "Routines & scheduled jobs"),
        T("“아침 정리 해 줘” 한마디로 실행하고, 시간 예약 알림·반복 작업도 말로 걸어요.",
          "Run saved workflows with a word, or schedule reminders and daily jobs by voice."),
      ],
      [
        T("한 일 타임라인 & 되돌리기", "Activity timeline & Undo"),
        T("Aide가 대신 클릭하고 바꾼 내역이 시간순으로 남고, 버튼 한 번으로 되돌려요.",
          "Every click and edit Aide ran is logged in order — revert any action with one click."),
      ],
      [
        T("초고속 접근성 · Chrome/Aside · 에이전트 커서", "Built-in Accessibility · Chrome/Aside · Agent cursor"),
        T("별도 드라이버 없이 화면을 바로 읽고 뒤에서 클릭해요. 물방울 색 커서와 파동으로 위치만 살짝 알려 줘요.",
          "Reads apps and Chrome/Aside directly in the background with no extra drivers, showing a subtle droplet cursor."),
      ],
      [
        T("AI 자유 전환 · 메뉴바 숨기기 · GPU 컴패니언", "Switch AI · Dock-only · GPU companion"),
        T("Claude·Codex·Antigravity를 자유롭게 바꾸고, 60~120fps 친근한 Aide 캐릭터는 CPU를 거의 안 써요.",
          "Switch Claude, Codex, or Antigravity anytime. The friendly floating Aide runs smoothly on GPU with minimal CPU."),
      ],
    ];
    steps.forEach((s, i) => {
      s.innerHTML = `<i>${i + 1}</i><div><b>${items[i][0]}</b><span>${items[i][1]}</span></div>`;
    });

    const lg = ko() ? "ko" : "en";
    scenes[0].innerHTML = `<img src="assets/main-auto-${lg}.png" alt="">`;
    scenes[1].innerHTML = `<img src="assets/main-activity-${lg}.png" alt="">`;
    scenes[2].innerHTML = `
      <div class="w-bar"><span class="d"><i></i><i></i><i></i></span><span class="url">${T("내장 접근성 · Chrome/Aside 직독", "Native Accessibility · Direct Browser DOM")}</span><span class="cs-pill">⚡ 52ms</span></div>
      <div class="ws-axbody">
        <div class="ws-axrow" data-ax="0"><span class="ws-ref">[e1]</span><b>${T("button \"문서 저장\"", "button \"Save document\"")}</b><em>AXPress</em></div>
        <div class="ws-axrow" data-ax="1"><span class="ws-ref">[127]</span><b>${T("textbox \"팀 채팅에 메시지 보내기\"", "textbox \"Message #team-chat\"")}</b><em>chrome_type</em></div>
        <div class="ws-axrow" data-ax="2"><span class="ws-ref">[e4]</span><b>${T("checkbox \"자동 백업 켜기\"", "checkbox \"Auto-backup\"")}</b><em>mac_batch</em></div>
        <div class="ws-axfoot">
          <span class="ws-tag">${T("마우스·초점 유지", "Mouse & focus untouched")}</span>
          <span class="ws-tag t2">${T("드라이버 설치 0개", "Zero extra drivers")}</span>
        </div>
      </div>`;
    scenes[3].innerHTML = `<img src="assets/main-settings-${lg}.png" alt="">`;
    pill.innerHTML = "";
    pillState.key = "";
  }

  const ctx = cv.getContext("2d");
  let W = 0, H = 0, dpr = 1;
  function size() {
    dpr = Math.min(devicePixelRatio || 1, 2); W = innerWidth; H = innerHeight;
    cv.width = Math.round(W * dpr); cv.height = Math.round(H * dpr);
  }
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
    for (let i = 0; i < n; i++) {
      const o = f(i / (n - 1 || 1));
      if (Math.abs(o.dx) > 0.05 || Math.abs(o.dy) > 0.05 || o.a < 0.995) still = false;
      os.push(o);
    }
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

  function shadowBox(x, y, w, h, r, a) {
    if (a <= 0.02) return;
    ctx.save(); ctx.globalAlpha = a * 0.9; ctx.shadowColor = "rgba(0,0,0,.78)"; ctx.shadowBlur = 60; ctx.shadowOffsetY = 24;
    ctx.fillStyle = "#0d0d14"; ctx.beginPath(); ctx.roundRect(x + 6, y + 6, w - 12, h - 12, r); ctx.fill(); ctx.restore();
  }

  // 실제 Aide v1.3 에이전트 커서 스타일 (다크 글래스 + 청록→보라→분홍 테두리 + 뱃지)
  function dropletCursor(x, y, down, a, label) {
    if (a <= 0.01) return;
    ctx.save(); ctx.globalAlpha = a; ctx.translate(x, y);
    const s = down ? 0.84 : 1; ctx.scale(s, s);
    const g = ctx.createLinearGradient(0, 0, 15, 22);
    g.addColorStop(0, "#54ccdb"); g.addColorStop(0.55, "#8f78f5"); g.addColorStop(1, "#f585c2");
    ctx.beginPath();
    ctx.moveTo(0, 0); ctx.lineTo(0, 19.5); ctx.lineTo(4.8, 15.0);
    ctx.lineTo(8.1, 22.2); ctx.lineTo(11.2, 20.8); ctx.lineTo(7.9, 13.6); ctx.lineTo(14.5, 13.6);
    ctx.closePath();
    ctx.shadowColor = "rgba(115, 148, 245, .65)"; ctx.shadowBlur = 10;
    ctx.fillStyle = "rgba(22, 24, 38, .92)"; ctx.fill();
    ctx.shadowBlur = 0; ctx.strokeStyle = g; ctx.lineWidth = 1.9; ctx.lineJoin = "round"; ctx.stroke();
    if (label) {
      ctx.font = "600 10.5px -apple-system, BlinkMacSystemFont, sans-serif";
      const tw = ctx.measureText(label).width;
      const bw = tw + 20, bh = 20, bx = 14, by = 18;
      ctx.fillStyle = "rgba(18, 20, 34, .88)"; ctx.strokeStyle = "rgba(143, 120, 245, .6)"; ctx.lineWidth = 1;
      ctx.beginPath(); ctx.roundRect(bx, by, bw, bh, 10); ctx.fill(); ctx.stroke();
      ctx.fillStyle = g; ctx.beginPath(); ctx.arc(bx + 9, by + 10, 3, 0, Math.PI * 2); ctx.fill();
      ctx.fillStyle = "rgba(255,255,255,.94)"; ctx.textBaseline = "middle";
      ctx.fillText(label, bx + 15, by + 10.5);
    }
    ctx.restore();
  }

  // 물방울 색 이중 파동 링 (t: 0..1)
  function dropletRipple(x, y, t, a) {
    if (t <= 0 || t >= 1 || a <= 0.01) return;
    ctx.save();
    const r1 = 4 + 34 * (1 - (1 - t) ** 3);
    ctx.globalAlpha = (1 - t) * 0.9 * a;
    ctx.strokeStyle = "#54ccdb"; ctx.lineWidth = 2.4 * (1 - t * 0.6);
    ctx.beginPath(); ctx.arc(x, y, r1, 0, Math.PI * 2); ctx.stroke();
    const t2 = clamp((t - 0.14) / 0.86);
    if (t2 > 0) {
      const r2 = 3 + 48 * (1 - (1 - t2) ** 3);
      ctx.globalAlpha = (1 - t2) * 0.65 * a;
      ctx.strokeStyle = "#f585c2"; ctx.lineWidth = 1.8 * (1 - t2 * 0.6);
      ctx.beginPath(); ctx.arc(x, y, r2, 0, Math.PI * 2); ctx.stroke();
    }
    ctx.restore();
  }

  function glowBox(x, y, w, h, r, a, color = "#54ccdb") {
    if (a <= 0.01) return;
    ctx.save(); ctx.globalAlpha = a;
    ctx.strokeStyle = color; ctx.lineWidth = 2; ctx.shadowColor = color; ctx.shadowBlur = 14;
    ctx.fillStyle = color === "#54ccdb" ? "rgba(84,204,219,.10)" : "rgba(143,120,245,.12)";
    ctx.beginPath(); ctx.roundRect(x, y, w, h, r); ctx.fill(); ctx.stroke(); ctx.restore();
  }

  const pillState = { key: "" };
  function showPill(key, text, x, y, w, vin, vout) {
    if (pillState.key !== key) { pillState.key = key; pill.innerHTML = text; }
    strips(pill, x, y, w, 3, appear(vin, vout));
  }

  function paint() {
    ctx.reset(); ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    const p = prog(), small = W < 860, cur = clamp(Math.floor(p), 0, N - 1);
    const left = Math.max(24, W / 2 - 540);
    const sw = small ? Math.min(W - 40, 540) : Math.min(600, W * 0.49);
    const sx = small ? (W - sw) / 2 : W - sw - Math.max(48, W / 2 - 540);
    const lw = small ? W - 48 : Math.min(430, sx - left - 44);
    const enter = ss(-0.9, -0.05, p), leave = ss(N - 0.15, N + 0.25, p), vis = enter * (1 - leave);

    // 머리글
    const hy = small ? 74 : H / 2 - 245;
    const hh = strips(head, left, hy, small ? W - 48 : lw, 8, appear(enter, leave));

    // 왼쪽 4단계 목록
    if (!small) {
      let y = hy + hh + 24;
      steps.forEach((s, i) => {
        const on = clamp(1 - Math.abs(p - (i + 0.5)) * 1.6 + 0.4), a = (0.30 + 0.70 * on) * vis;
        const h = strips(s, left + on * 10, y, lw, 1, fade(a));
        if (on > 0.05) {
          const g = ctx.createLinearGradient(0, y, 0, y + h);
          g.addColorStop(0, "#54ccdb"); g.addColorStop(0.55, "#8f78f5"); g.addColorStop(1, "#f585c2");
          ctx.globalAlpha = on * vis; ctx.fillStyle = g;
          ctx.beginPath(); ctx.roundRect(left - 14, y + 4, 3, h - 8, 2); ctx.fill(); ctx.globalAlpha = 1;
        }
        y += h + 14;
      });
    }

    // 오른쪽 장면들
    let sy = 0, lastH = 0;
    scenes.forEach((sc, i) => {
      const vin = i === 0 ? enter : ss(i - 0.12, i + 0.15, p), vout = i === N - 1 ? leave : ss(i + 0.85, i + 0.98, p);
      if (vin <= 0 || vout >= 1) return;
      const ew = sc.offsetWidth || 600, eh = sc.offsetHeight || 396;
      const k = sw / ew, h = eh * k;
      const y = small ? hy + hh + 18 : H / 2 - h / 2 + 8; sy = y; lastH = h;
      shadowBox(sx, y, sw, h, 14 * k, vin * (1 - vout));
      strips(sc, sx, y, sw, 22, appear(vin, vout));
      const t = p - i, A = vin * (1 - vout);

      if (i === 0) {
        // 루틴 · 예약: "아침 정리" 실행 버튼 클릭 + 파동 + 상태 배지
        const bx = sx + sw * 0.545, by = y + h * 0.295;
        const cx = lerp(sx + sw * 0.76, bx, ss(0.14, 0.36, t));
        const cy = lerp(y + h * 0.78, by, ss(0.14, 0.36, t));
        dropletRipple(bx, by, ss(0.37, 0.72, t), A);
        dropletCursor(cx, cy, t > 0.36 && t < 0.44, A * ss(0.08, 0.16, t), T("Aide · 실행", "Aide · Run"));
        if (t > 0.42) {
          showPill("s0", `<b>✓</b> ${T("“아침 정리” 루틴 실행 중…", "Running “Morning cleanup”…")}`,
            sx + sw - Math.min(sw * 0.72, 320) - 10, y + h + 14, Math.min(sw * 0.72, 320), ss(0.42, 0.52, t) * vin, vout);
        }
      }
      if (i === 1) {
        // 한 일 · 되돌리기: 되돌리기 버튼 클릭 + 파동 + 복원 배지
        const bx = sx + sw * 0.935, by = y + h * 0.23;
        const cx = lerp(sx + sw * 0.55, bx, ss(0.15, 0.38, t));
        const cy = lerp(y + h * 0.72, by, ss(0.15, 0.38, t));
        dropletRipple(bx, by, ss(0.39, 0.74, t), A);
        dropletCursor(cx, cy, t > 0.38 && t < 0.46, A * ss(0.08, 0.16, t), T("Aide · 되돌리기", "Aide · Undo"));
        if (t > 0.44) {
          showPill("s1", `<b>↩</b> ${T("방금 수정한 작업을 되돌렸어요", "Reverted the recent action")}`,
            sx + sw - Math.min(sw * 0.72, 320) - 10, y + h + 14, Math.min(sw * 0.72, 320), ss(0.44, 0.54, t) * vin, vout);
        }
      }
      if (i === 2) {
        // 내장 접근성 + Chrome/Aside + 에이전트 커서: 행 0 → 행 1 순차 클릭 + 이중 파동
        const rows = sc.querySelectorAll(".ws-axrow");
        rows.forEach((r, idx) => r.classList.toggle("on", (idx === 0 && t > 0.22 && t < 0.56) || (idx === 1 && t >= 0.52)));
        const p1 = { x: sx + sw * 0.46, y: y + h * 0.31 };
        const p2 = { x: sx + sw * 0.54, y: y + h * 0.52 };
        const m1 = ss(0.10, 0.28, t), m2 = ss(0.46, 0.64, t);
        const cx = m2 > 0 ? lerp(p1.x, p2.x, m2) : lerp(sx + sw * 0.82, p1.x, m1);
        const cy = m2 > 0 ? lerp(p1.y, p2.y, m2) : lerp(y + h * 0.85, p1.y, m1);
        dropletRipple(p1.x, p1.y, ss(0.28, 0.58, t), A);
        dropletRipple(p2.x, p2.y, ss(0.64, 0.94, t), A);
        const lbl = m2 > 0.3 ? T("Aide · 입력", "Aide · Type") : T("Aide · 누르기", "Aide · Press");
        dropletCursor(cx, cy, (t > 0.28 && t < 0.35) || (t > 0.64 && t < 0.71), A * ss(0.06, 0.14, t), lbl);
      }
      if (i === 3) {
        // 설정 · AI 전환 & GPU 컴패니언: 좌상단 AideCompanion 빛 강조 + AI 카드 전환 커서
        const pulse = 0.5 + 0.5 * Math.sin(t * Math.PI * 3);
        glowBox(sx + sw * 0.015, y + h * 0.085, sw * 0.072, h * 0.115, 12, A * (0.45 + 0.45 * pulse), "#54ccdb");
        const c1 = { x: sx + sw * 0.37, y: y + h * 0.30 };
        const c2 = { x: sx + sw * 0.60, y: y + h * 0.30 };
        const c3 = { x: sx + sw * 0.84, y: y + h * 0.30 };
        const m1 = ss(0.12, 0.32, t), m2 = ss(0.42, 0.64, t);
        const cx = m2 > 0 ? lerp(c2.x, c3.x, m2) : lerp(c1.x, c2.x, m1);
        const cy = c1.y;
        dropletRipple(c2.x, c2.y, ss(0.32, 0.58, t), A);
        dropletRipple(c3.x, c3.y, ss(0.64, 0.90, t), A);
        dropletCursor(cx, cy, (t > 0.32 && t < 0.38) || (t > 0.64 && t < 0.70), A * ss(0.08, 0.16, t), T("Aide · 전환", "Aide · Switch"));
        if (t > 0.34) {
          showPill("s3", `<b>✦</b> ${T("60~120fps GPU 컴패니언 · 대기 CPU ~2.5%", "60–120fps GPU companion · ~2.5% idle CPU")}`,
            sx + sw - Math.min(sw * 0.78, 350) - 10, y + h + 14, Math.min(sw * 0.78, 350), ss(0.34, 0.44, t) * vin, vout);
        }
      }
    });

    // 좁은 화면: 지금 단계 글 하나를 장면 아래에
    if (small && vis > 0.02) {
      strips(steps[cur], 24, sy + lastH + 22, W - 48, 4, fade(vis));
    }

    // 아래쪽 진행 점
    if (vis > 0.02) {
      const y = H - 24, x0 = W / 2 - (N - 1) * 9;
      ctx.globalAlpha = vis;
      for (let i = 0; i < N; i++) {
        const on = i === cur;
        ctx.fillStyle = on ? "#f2f3f7" : "rgba(255,255,255,.26)";
        ctx.beginPath(); ctx.roundRect(x0 + i * 18 - (on ? 10 : 3), y - 3, on ? 20 : 6, 6, 3); ctx.fill();
      }
      ctx.globalAlpha = 1;
    }
  }

  cv.addEventListener("paint", paint);
  let raf = 0;
  function tick() {
    raf = requestAnimationFrame(tick);
    const r = sec.getBoundingClientRect();
    if (r.bottom < -200 || r.top > innerHeight + 200) return;
    cv.requestPaint();
  }
  function layout() { size(); sec.style.minHeight = (N * BAND * 100 + 100) + "vh"; cv.requestPaint(); }

  document.documentElement.classList.add("hic-ws-on");
  fill(); layout();
  addEventListener("resize", layout);
  tick();
  window.aideWorkspace = {
    relang() { fill(); cv.requestPaint(); },
    top(i) { return top0() + (i + 0.55) * BAND * innerHeight; },
  };
})();
