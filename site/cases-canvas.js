// "이런 것도 바로 해요" — 추가 사용 사례 4가지를 HTML-in-Canvas 로 그리는 설명 애니메이션.
// 기존 story-canvas.js · install-canvas.js 는 건드리지 않고, 전혀 다른 4개 시나리오를 보여 준다:
//   1 Chrome 웹페이지 3줄 요약  2 그림판에 TCP 핸드셰이크 그리기  3 Finder 다운로드 폴더 정리  4 코드 오류 짚고 고치기
// 지원 안 하는 브라우저·움직임 줄이기면 원래 2×2 카드(#cases .chaps)가 그대로 보인다.
(() => {
  const sec = document.getElementById("cases");
  if (!sec || matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  const probe = document.createElement("canvas"); probe.setAttribute("content", "drawable");
  if (probe.content !== "drawable" || !("drawElementImage" in CanvasRenderingContext2D.prototype)) return;

  const ko = () => document.documentElement.lang === "ko";
  const T = (k, e) => (ko() ? k : e);
  const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
  const ss = (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };
  const lerp = (a, b, t) => a + (b - a) * t;
  const N = 4, BAND = 3.3;   // story-canvas.js 와 완전히 같은 스크롤 감도

  const pin = document.createElement("div"); pin.className = "hic-pin";
  const cv = document.createElement("canvas"); cv.className = "hic-cv hic-cases"; cv.setAttribute("content", "drawable");
  cv.setAttribute("aria-label", "Aide 추가 사용 사례 애니메이션");
  pin.append(cv); sec.prepend(pin);
  const mk = (cls, html = "") => { const e = document.createElement("div"); e.className = cls; e.setAttribute("drawable", ""); e.innerHTML = html; cv.append(e); return e; };

  const beats = Array.from({ length: N }, () => mk("hc-beat"));
  const scenes = [mk("cs-win cs-chrome"), mk("cs-win cs-board"), mk("cs-win cs-finder"), mk("cs-win cs-code")];
  const says = Array.from({ length: N }, () => mk("hc-say"));

  const SAY_TEXT = () => [
    T("핵심 3줄: ① 병렬 어텐션 잔차 구조 ② 메모리 40% 절감 ③ 8B 모델에서도 동급 정확도예요.",
      "3-line gist: ① parallel residual attention ② 40% less memory ③ matches accuracy even at 8B."),
    T("클라이언트가 SYN을 보내고, 서버가 SYN-ACK로 응답하면 마지막 ACK로 연결돼요.",
      "Client sends SYN, server replies SYN-ACK, and a final ACK completes the connection."),
    T("다운로드 폴더 파일 5개를 날짜별 폴더 3개로 깔끔하게 정리했어요.",
      "Sorted all 5 files in Downloads into 3 dated folders for you."),
    T("14번 줄에서 배열 길이 확인 없이 바로 접근해서 난 오류예요. guard 한 줄만 넣으면 돼요.",
      "Line 14 indexes without a bounds check. Add one guard check and it's fixed."),
  ];

  function fill() {
    const chaps = [...sec.querySelectorAll(".chap")];
    beats.forEach((b, i) => { b.innerHTML = chaps[i] ? chaps[i].innerHTML : ""; });

    // 1. Chrome 웹페이지 요약
    scenes[0].innerHTML = `
      <div class="w-bar"><span class="d"><i></i><i></i><i></i></span><span class="url">arxiv.org/abs/2604.01842</span><span class="cs-pill">Chrome</span></div>
      <div class="cs-body cs-doc">
        <div class="cs-doctitle">${T("효율적인 추론을 위한 잔차 어텐션 연구", "Residual Attention for Fast On-Device Inference")}</div>
        <p class="cs-line" data-l="0">${T("대규모 모델의 KV 캐시 병목을 줄이기 위해 병렬 잔차 경로를 제안한다.", "We introduce a parallel residual path to reduce KV-cache bottlenecks.")}</p>
        <p class="cs-line" data-l="1">${T("긴 문맥에서도 추가 메모리 사용량을 기존 대비 40%까지 절감했다.", "Memory overhead drops by up to 40% across long-context benchmarks.")}</p>
        <p class="cs-line" data-l="2">${T("8B 경량 모델 실험에서 기준선과 동등한 정확도를 유지하며 1.8배 빨라졌다.", "An 8B model keeps baseline accuracy while running 1.8× faster.")}</p>
        <div class="cs-sum">
          <div class="cs-sumh">${T("Aide 요약 · 바로 읽기 완료", "Aide Summary · Direct DOM read")}</div>
          <div class="cs-bul" data-b="0">${T("① 병렬 잔차 경로로 병목 제거", "① Removes bottleneck via parallel residuals")}</div>
          <div class="cs-bul" data-b="1">${T("② 긴 문맥 메모리 40% 절감", "② Cuts long-context memory by 40%")}</div>
          <div class="cs-bul" data-b="2">${T("③ 8B 모델 1.8배 속도 향상", "③ 1.8× faster on 8B models")}</div>
        </div>
      </div>`;

    // 2. 그림판 (TCP 3-way 핸드셰이크)
    scenes[1].innerHTML = `
      <div class="w-bar"><span class="d"><i></i><i></i><i></i></span><span class="url">${T("Aide 그림판 · TCP 3-Way Handshake", "Aide Board · TCP 3-Way Handshake")}</span><span class="cs-x">✕</span></div>
      <div class="cs-body cs-tcp">
        <div class="cs-nodes">
          <div class="cs-node n-cli"><b>Client</b><span>${T("내 맥", "Your Mac")}</span></div>
          <div class="cs-node n-srv"><b>Server</b><span>${T("웹 서버", "Web Server")}</span></div>
        </div>
        <div class="cs-lanes">
          <i class="lane l-left"></i>
          <i class="lane l-right"></i>
          <div class="cs-badge">${T("연결 완료 ✓", "Connected ✓")}</div>
        </div>
      </div>`;

    // 3. Finder 다운로드 폴더 정리
    scenes[2].innerHTML = `
      <div class="w-bar"><span class="d"><i></i><i></i><i></i></span><span class="url">Finder — Downloads</span></div>
      <div class="cs-body cs-files">
        <div class="cs-raw">
          <div class="cs-row"><i class="fi img"></i><span>IMG_4821.png</span><em>12-05</em></div>
          <div class="cs-row"><i class="fi pdf"></i><span>${T("최종_진짜최종.pdf", "final_v3_really.pdf")}</span><em>12-06</em></div>
          <div class="cs-row"><i class="fi img"></i><span>screenshot 2.png</span><em>12-05</em></div>
          <div class="cs-row"><i class="fi doc"></i><span>${T("발표자료.pptx", "slides_deck.pptx")}</span><em>12-06</em></div>
          <div class="cs-row"><i class="fi mov"></i><span>capture.mov</span><em>12-07</em></div>
        </div>
        <div class="cs-sorted">
          <div class="cs-frow"><i class="fo"></i><b>2026-12-05</b><span>${T("이미지 2개", "2 images")}</span></div>
          <div class="cs-frow"><i class="fo"></i><b>2026-12-06</b><span>${T("문서 2개", "2 documents")}</span></div>
          <div class="cs-frow"><i class="fo"></i><b>2026-12-07</b><span>${T("영상 1개", "1 video")}</span></div>
          <div class="cs-done">${T("✓ 5개 파일 날짜별 정리 완료", "✓ 5 files organized by date")}</div>
        </div>
      </div>`;

    // 4. 코드 오류 설명 + 수정 제안
    scenes[3].innerHTML = `
      <div class="w-bar"><span class="d"><i></i><i></i><i></i></span><span class="url">Session.swift</span></div>
      <div class="cs-body cs-editor">
        <div class="cs-cl"><i>12</i><code>func pick(_ items: [String], at index: Int) {</code></div>
        <div class="cs-cl cs-fix"><i>+</i><code>  guard index &lt; items.count else { return }</code></div>
        <div class="cs-cl cs-err-line"><i>14</i><code>  let selected = <span class="cs-tok">items[index]</span></code></div>
        <div class="cs-cl"><i>15</i><code>  render(selected)</code></div>
        <div class="cs-cl"><i>16</i><code>}</code></div>
        <div class="cs-term"><span>Fatal error:</span> Index out of range (index: 4, count: 3)</div>
      </div>`;

    SAY_TEXT().forEach((txt, i) => {
      says[i].className = "hc-say";
      says[i].textContent = txt;
      says[i].dataset.full = txt;
    });
  }

  const ctx = cv.getContext("2d");
  let W = 0, H = 0, dpr = 1;
  function size() {
    dpr = Math.min(devicePixelRatio || 1, 2); W = innerWidth; H = innerHeight;
    cv.width = Math.round(W * dpr); cv.height = Math.round(H * dpr);
  }
  const mouse = { x: -9999, y: -9999, sx: -9999, sy: -9999 };
  pin.addEventListener("pointermove", e => { mouse.x = e.clientX; mouse.y = e.clientY; });
  pin.addEventListener("pointerleave", () => { mouse.x = mouse.y = -9999; });

  const top0 = () => sec.getBoundingClientRect().top + scrollY;
  let ps = null, lastT = performance.now();
  function smoothProg() {
    const now = performance.now(), dt = Math.min(0.1, (now - lastT) / 1000); lastT = now;
    const target = (scrollY - top0()) / (BAND * innerHeight);
    if (ps === null || Math.abs(target - ps) > 2.5) ps = target;
    else ps += (target - ps) * Math.min(1, dt * 2);
    return ps;
  }

  function wobble(cx, cy, x0, x1) {
    if (mouse.sx <= -999) return 0;
    const ox = mouse.sx < x0 ? x0 - mouse.sx : mouse.sx > x1 ? mouse.sx - x1 : 0, oy = cy - mouse.sy;
    return Math.sin(oy / 16) * 9 * Math.exp(-((oy / 70) ** 2)) * Math.exp(-((ox / 90) ** 2));
  }

  function strips(el, x, y, w, n, f, wob) {
    const ew = el.offsetWidth, eh = el.offsetHeight; if (!ew || !eh) return 0;
    const k = w / ew, sh = eh / n, os = [];
    let still = true;
    for (let i = 0; i < n; i++) {
      const o = f(i / (n - 1 || 1)), mid = (i + 0.5) * sh;
      if (wob && mid >= wob[0] && mid <= wob[1]) o.dx += wobble(x + w / 2, y + mid * k + o.dy, x, x + w);
      if (Math.abs(o.dx) > 0.05 || Math.abs(o.dy) > 0.05 || o.a < 0.995) still = false;
      os.push(o);
    }
    try {
      if (still) ctx.drawElementImage(el, x, y, w, eh * k, { preserveElementGeometry: true });
      else for (let i = 0; i < n; i++) {
        const o = os[i]; if (o.a <= 0.01) continue;
        ctx.globalAlpha = clamp(o.a);
        const hh = Math.min(sh + 0.5, eh - i * sh);
        ctx.drawElementImage(el, 0, i * sh, ew, hh, x + o.dx, y + i * sh * k + o.dy, w, hh * k, { preserveElementGeometry: true });
      }
    } catch {}
    ctx.globalAlpha = 1;
    return eh * k;
  }

  const appear = (vin, vout) => k => {
    const a = ss(k * 0.42, k * 0.42 + 0.55, vin), b = ss(k * 0.42, k * 0.42 + 0.55, vout);
    return { dx: (k % 2 ? 1 : -1) * ((1 - a) * 18 + b * 24), dy: (1 - a) * 14 - b * 14, a: a * (1 - b) };
  };

  function at(child, parent, x, y, k) {
    let lx = 0, ly = 0, e = child;
    while (e && e !== parent) { lx += e.offsetLeft; ly += e.offsetTop; e = e.offsetParent; }
    return { x: x + lx * k, y: y + ly * k, w: child.offsetWidth * k, h: child.offsetHeight * k,
             cx: x + (lx + child.offsetWidth / 2) * k, cy: y + (ly + child.offsetHeight / 2) * k };
  }

  function drawArrow(x1, y1, x2, y2, prog, color, label) {
    if (prog <= 0.01) return;
    const ex = lerp(x1, x2, prog), ey = lerp(y1, y2, prog);
    ctx.save();
    ctx.strokeStyle = color; ctx.fillStyle = color; ctx.lineWidth = 2.8; ctx.lineCap = "round"; ctx.lineJoin = "round";
    ctx.shadowColor = color; ctx.shadowBlur = 10;
    ctx.beginPath(); ctx.moveTo(x1, y1); ctx.lineTo(ex, ey); ctx.stroke();
    if (prog > 0.75) {
      const ha = Math.atan2(y2 - y1, x2 - x1), hl = 10 * ss(0.75, 1, prog);
      ctx.beginPath();
      ctx.moveTo(ex, ey); ctx.lineTo(ex - hl * Math.cos(ha - 0.52), ey - hl * Math.sin(ha - 0.52));
      ctx.moveTo(ex, ey); ctx.lineTo(ex - hl * Math.cos(ha + 0.52), ey - hl * Math.sin(ha + 0.52));
      ctx.stroke();
    }
    if (label && prog > 0.25) {
      ctx.shadowBlur = 0; ctx.globalAlpha = ss(0.25, 0.5, prog);
      ctx.font = "600 12.5px -apple-system, BlinkMacSystemFont, sans-serif";
      ctx.textAlign = "center";
      ctx.fillText(label, (x1 + x2) / 2, y1 - 8);
    }
    ctx.restore();
  }

  function paint() {
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0); ctx.clearRect(0, 0, W, H);
    if (mouse.x > -999) {
      mouse.sx = mouse.sx < -999 ? mouse.x : mouse.sx + (mouse.x - mouse.sx) * 0.2;
      mouse.sy = mouse.sy < -999 ? mouse.y : mouse.sy + (mouse.y - mouse.sy) * 0.2;
    } else mouse.sx = mouse.sy = -9999;

    const p = smoothProg();
    const enter = ss(-0.32, 0.04, p), leave = ss(N - 0.14, N + 0.18, p), vis = enter * (1 - leave);
    if (vis <= 0.004) return;

    const small = W < 920;
    const tx = small ? 24 : Math.max(32, (W - 1080) / 2);
    const tw = small ? Math.min(440, W - 72) : 420;
    const sx = small ? Math.max(24, (W - Math.min(540, W - 72)) / 2) : tx + 460;
    const sw = small ? Math.min(540, W - 72) : Math.min(560, W - sx - 56);
    const cur = clamp(Math.floor(p + 0.15), 0, N - 1);

    // 왼쪽(또는 위) 설명 글
    beats.forEach((b, i) => {
      const vin = i === 0 ? enter : ss(i - 0.12, i + 0.16, p);
      const vout = i === N - 1 ? leave : ss(i + 0.84, i + 0.98, p);
      if (vin <= 0 || vout >= 1) return;
      const h2 = b.querySelector("h2"), wob = h2 ? [h2.offsetTop, h2.offsetTop + h2.offsetHeight] : null;
      const by = small ? 84 : Math.max(100, H * 0.5 - b.offsetHeight / 2 - 12);
      strips(b, tx, by, tw, 12, appear(vin, vout), wob);
    });

    // 오른쪽(또는 아래) 사용 사례 화면 + 말풍선
    scenes.forEach((sc, i) => {
      const vin = i === 0 ? enter : ss(i - 0.12, i + 0.16, p);
      const vout = i === N - 1 ? leave : ss(i + 0.84, i + 0.98, p);
      const A = vin * (1 - vout); if (A <= 0.01) return;
      const t = clamp(p - i, 0, 1);

      // 각 장면 DOM 상태 업데이트
      if (i === 0) {
        sc.querySelectorAll(".cs-line").forEach((el, idx) => {
          const hit = t > 0.14 + idx * 0.11 && t < 0.62;
          el.classList.toggle("hl", hit);
        });
        const sum = sc.querySelector(".cs-sum");
        if (sum) sum.classList.toggle("on", t > 0.42);
        sc.querySelectorAll(".cs-bul").forEach((el, idx) => {
          el.classList.toggle("on", t > 0.46 + idx * 0.1);
        });
      }
      if (i === 1) {
        const badge = sc.querySelector(".cs-badge");
        if (badge) badge.classList.toggle("on", t > 0.78);
      }
      if (i === 2) {
        const sorted = t > 0.44;
        sc.classList.toggle("sorted", sorted);
        sc.querySelectorAll(".cs-frow").forEach((el, idx) => {
          el.classList.toggle("on", t > 0.46 + idx * 0.08);
        });
        const done = sc.querySelector(".cs-done");
        if (done) done.classList.toggle("on", t > 0.72);
      }
      if (i === 3) {
        sc.classList.toggle("show-fix", t > 0.52);
      }

      const k = sw / (sc.offsetWidth || 560), eh = sc.offsetHeight * k;
      const sy = small ? Math.min(H * 0.44, 340) : Math.max(96, H * 0.46 - eh / 2);

      // 캔버스 그림자 (CSS box-shadow 바깥 잘림 방지)
      ctx.save(); ctx.globalAlpha = A * 0.55;
      ctx.shadowColor = "rgba(0,0,0,.78)"; ctx.shadowBlur = 46; ctx.shadowOffsetY = 24;
      ctx.fillStyle = "#0e0e17"; ctx.beginPath(); ctx.roundRect(sx + 6, sy + 6, sw - 12, eh - 12, 14); ctx.fill();
      ctx.restore();

      strips(sc, sx, sy, sw, 10, appear(vin, vout));

      // 장면별 캔버스 오버레이 효과
      if (i === 0 && t > 0.12 && t < 0.56) {
        // Chrome 직접 읽기 스캔 빛줄기
        const f = ss(0.12, 0.54, t);
        const ly = sy + 44 * k + f * 110 * k;
        const g = ctx.createLinearGradient(sx, ly - 18, sx, ly + 18);
        g.addColorStop(0, "transparent"); g.addColorStop(0.5, `rgba(84,204,219,${(0.28 * A).toFixed(3)})`); g.addColorStop(1, "transparent");
        ctx.fillStyle = g; ctx.fillRect(sx + 8, ly - 18, sw - 16, 36);
      }
      if (i === 1 && A > 0.5) {
        // TCP 3-way 화살표 3개 순차 드로잉
        const cli = sc.querySelector(".n-cli"), srv = sc.querySelector(".n-srv");
        if (cli && srv) {
          const cR = at(cli, sc, sx, sy, k), sR = at(srv, sc, sx, sy, k);
          const xL = cR.cx, xR = sR.cx, y0 = cR.y + cR.h + 28 * k;
          drawArrow(xL + 8, y0, xR - 8, y0, ss(0.14, 0.36, t), "#54ccdb", "① SYN");
          drawArrow(xR - 8, y0 + 44 * k, xL + 8, y0 + 44 * k, ss(0.36, 0.58, t), "#9f8cff", "② SYN-ACK");
          drawArrow(xL + 8, y0 + 88 * k, xR - 8, y0 + 88 * k, ss(0.58, 0.78, t), "#f585c2", "③ ACK");
        }
      }
      if (i === 3 && A > 0.5) {
        // 코드 오류 토큰 위 빨간 손그림 테두리
        const tok = sc.querySelector(".cs-tok");
        if (tok) {
          const r = at(tok, sc, sx, sy, k);
          const f = ss(0.16, 0.44, t);
          if (f > 0.01) {
            ctx.save(); ctx.strokeStyle = "#ff4d5e"; ctx.lineWidth = 2.6; ctx.lineCap = "round"; ctx.lineJoin = "round";
            ctx.shadowColor = "rgba(255,77,94,.65)"; ctx.shadowBlur = 10;
            const bx = r.x - 6, by = r.y - 3, bw = r.w + 12, bh = r.h + 6;
            const perim = (bw + bh) * 2;
            ctx.setLineDash([perim * f, perim]);
            ctx.beginPath(); ctx.roundRect(bx, by, bw, bh, 7); ctx.stroke();
            ctx.restore();
          }
        }
      }

      // 아래 Aide 말풍선 (한 글자씩 타이핑)
      const say = says[i], full = say.dataset.full || "";
      const typed = Math.round(ss(0.28, 0.76, t) * full.length);
      if (typed > 0) {
        const sub = full.slice(0, typed);
        if (say.textContent !== sub) say.textContent = sub;
        const bw = Math.min(sw, 480), bx = sx + (sw - bw) / 2, by = sy + eh + 16;
        strips(say, bx, by, bw, 4, appear(ss(0.26, 0.36, t) * vin, vout));
      }
    });

    // 오른쪽 진행 점
    for (let i = 0; i < N; i++) {
      const on = i === cur, x = small ? W - 14 : W - 28, yy = H / 2 - (N - 1) * 9 + i * 18;
      ctx.globalAlpha = vis * (on ? 1 : 0.35); ctx.fillStyle = on ? "#54ccdb" : "#fff";
      ctx.beginPath(); ctx.roundRect(x - 3, yy - (on ? 9 : 3), 6, on ? 18 : 6, 3); ctx.fill(); ctx.globalAlpha = 1;
    }
  }

  let near = false, raf = 0;
  cv.onpaint = paint;
  const tick = () => { raf = 0; if (!near) return; cv.requestPaint(); raf = requestAnimationFrame(tick); };
  new IntersectionObserver(([e]) => { near = e.isIntersecting; if (near && !raf) raf = requestAnimationFrame(tick); }, { rootMargin: "200px" }).observe(sec);
  addEventListener("resize", size);
  document.documentElement.classList.add("hic-cases-on");
  sec.style.height = `calc(${N * BAND * 100}vh + 100vh)`;
  size(); fill();
  window.aideCases = { relang() { fill(); }, top(i) { return top0() + (i + 0.5) * BAND * innerHeight; } };
})();
