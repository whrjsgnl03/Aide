// 스크롤에 맞춰 "뭐가 달라요?" 를 하나씩 띄우고, 페이지 나머지 요소들도 스크롤로 부드럽게 드러낸다.
// 움직임 줄이기(prefers-reduced-motion)면 아무것도 숨기지 않는다.
(() => {
  if (matchMedia("(prefers-reduced-motion: reduce)").matches) return;

  const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
  const ss = (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };
  const lerp = (a, b, t) => a + (b - a) * t;

  document.documentElement.classList.add("sr-ready");

  // ───────── 1. "뭐가 달라요?" (#compare) 하나씩 등장 ─────────
  const cmpSec = document.getElementById("compare");
  const cmpPin = cmpSec && cmpSec.querySelector(".cmp-pin");
  const cmpTitle = cmpSec && cmpSec.querySelector("h2");
  const cmpCards = cmpSec ? [...cmpSec.querySelectorAll(".cmp > div")] : [];
  const CMP_BAND = 1.45;   // 고정 구간 스크롤 길이 (145vh + 100vh)

  let cmpPinned = false;
  let cmpPs = null;
  let lastT = performance.now();

  function layoutCompare() {
    if (!cmpSec || !cmpPin) return;
    cmpPinned = innerWidth > 860;
    cmpSec.classList.toggle("cmp-pinned", cmpPinned);
    cmpSec.style.height = cmpPinned ? `calc(${CMP_BAND * 100}vh + 100vh)` : "";
    if (!cmpPinned) cmpPs = null;
  }

  function cmpTop0() {
    return cmpSec.getBoundingClientRect().top + scrollY;
  }

  function applyCard(el, p, extraScale = 0.05, dim = 1) {
    if (!el) return;
    const y = lerp(42, 0, p);
    const sc = lerp(1 - extraScale, 1, p);
    const op = p * dim;
    el.style.opacity = op.toFixed(3);
    el.style.transform = `translate3d(0, ${y.toFixed(1)}px, 0) scale(${sc.toFixed(4)})`;
    el.style.pointerEvents = p > 0.2 ? "" : "none";
  }

  function renderCompare(dt) {
    if (!cmpSec || !cmpCards.length) return;
    if (!cmpPinned) {
      // 모바일: 고정 없이 각 카드가 화면에 들어올 때 차례로 등장
      const items = [cmpTitle, ...cmpCards];
      items.forEach((el, idx) => {
        if (!el) return;
        const r = el.getBoundingClientRect();
        const raw = clamp((innerHeight * 0.94 - r.top) / (innerHeight * 0.34));
        const p = ss(0, 1, raw);
        applyCard(el, p, idx === 0 ? 0.02 : 0.04, 1);
        if (el.classList.contains("me")) el.classList.toggle("lit", p > 0.85);
      });
      return;
    }

    const total = CMP_BAND * innerHeight;
    // 섹션이 화면 아래에서 올라오는 순간부터 제목·1번 카드가 자연스럽게 시작
    const raw = (scrollY - cmpTop0() + innerHeight * 0.25) / (total + innerHeight * 0.25);
    const target = clamp(raw, 0, 1);
    if (cmpPs === null || Math.abs(target - cmpPs) > 0.45) cmpPs = target;
    else cmpPs += (target - cmpPs) * Math.min(1, dt * 7);
    const p = cmpPs;

    const pt = ss(0.0, 0.20, p);
    const p0 = ss(0.14, 0.40, p);
    const p1 = ss(0.38, 0.64, p);
    const p2 = ss(0.62, 0.88, p);
    // 마지막 Aide 카드가 떠오르면 앞 두 카드는 살짝 눌러 Aide 에 시선을 모은다
    const focus = ss(0.76, 0.96, p);
    const sideDim = lerp(1, 0.72, focus);

    applyCard(cmpTitle, pt, 0.02, 1);
    applyCard(cmpCards[0], p0, 0.05, sideDim);
    applyCard(cmpCards[1], p1, 0.05, sideDim);
    applyCard(cmpCards[2], p2, 0.06, 1);
    if (cmpCards[2]) cmpCards[2].classList.toggle("lit", focus > 0.35);
  }

  // ───────── 2. 나머지 모든 섹션·요소 스크롤 등장 ─────────
  const reveals = [];
  function addReveal(el, opts = {}) {
    if (!el) return;
    el.setAttribute("data-sr", "");
    reveals.push({
      el,
      dy: opts.dy ?? 28,
      scale: opts.scale ?? 1,
      stagger: opts.stagger ?? 0,   // 같은 줄/그룹 안에서 스크롤 오프셋(px)
      span: opts.span ?? 0.32,      // 등장에 쓰이는 화면 높이 비율
      startAt: opts.startAt ?? 0.95,
      p: 0,
    });
  }

  // 비지원 브라우저 폴백 카드(#story .chap, #install .steps li)도 스크롤 등장 적용
  document.querySelectorAll("#story .chap").forEach((el, i) => addReveal(el, { dy: 30, stagger: (i % 3) * 36 }));
  const instPanel = document.querySelector("#install > .install");
  if (instPanel) {
    addReveal(instPanel, { dy: 28, scale: 0.985, span: 0.28 });
    instPanel.querySelectorAll(".steps li").forEach((el, i) => addReveal(el, { dy: 22, stagger: i * 28 }));
    addReveal(instPanel.querySelector(".shotframe"), { dy: 28, scale: 0.97, stagger: 40 });
  }

  // #workspace (메인 창 & v1.3 기능) — HTML-in-Canvas 애니메이션이 꺼진 폴백일 때만 글래스 패널 등장
  const wsPanel = !document.documentElement.classList.contains("hic-ws-on") && document.querySelector("#workspace .panel");
  if (wsPanel) {
    addReveal(wsPanel, { dy: 72, scale: 0.92, span: 0.36, startAt: 0.90 });
    addReveal(wsPanel.querySelector(".ws-frame"), { dy: 20, stagger: 28, span: 0.28, startAt: 0.88 });
    wsPanel.querySelectorAll(".ws-grid > div").forEach((el, i) => addReveal(el, { dy: 16, stagger: (i % 2) * 24 + Math.floor(i / 2) * 24 + 36, span: 0.26, startAt: 0.88 }));
  }

  // #need ("필요한 것" · "권한과 안전") — 글래스 패널 자체가 크게 떠오르고, 안의 항목이 뒤따라 드러난다
  const needPanel = document.querySelector("#need .panel");
  if (needPanel) {
    addReveal(needPanel, { dy: 72, scale: 0.92, span: 0.36, startAt: 0.90 });
    needPanel.querySelectorAll(".twocol > div").forEach((col, cIdx) => {
      addReveal(col.querySelector("h2"), { dy: 16, stagger: cIdx * 24 + 24, span: 0.28, startAt: 0.88 });
      col.querySelectorAll("li").forEach((li, i) => addReveal(li, { dy: 14, stagger: cIdx * 18 + i * 20 + 36, span: 0.26, startAt: 0.88 }));
    });
  }

  // #android ("밖에서는 폰으로 시켜요") — 같은 방식의 글래스 패널 등장
  const winPanel = document.querySelector("#windows .panel");
  if (winPanel) {
    addReveal(winPanel, { dy: 72, scale: 0.92, span: 0.36, startAt: 0.90 });
    winPanel.querySelectorAll("h2, .sub, li, .cta").forEach((el, i) => addReveal(el, { dy: 14, stagger: i * 18 + 24, span: 0.26, startAt: 0.88 }));
  }
  const androidPanel = document.querySelector("#android .panel");
  if (androidPanel) {
    addReveal(androidPanel, { dy: 72, scale: 0.92, span: 0.36, startAt: 0.90 });
    androidPanel.querySelectorAll("h2, .sub, li, .cta").forEach((el, i) => addReveal(el, { dy: 14, stagger: i * 18 + 24, span: 0.26, startAt: 0.88 }));
  }

  // #faq ("자주 묻는 질문") — 같은 방식의 글래스 패널 등장
  const faqPanel = document.querySelector("#faq .panel");
  if (faqPanel) {
    addReveal(faqPanel, { dy: 72, scale: 0.92, span: 0.36, startAt: 0.90 });
    addReveal(faqPanel.querySelector("h2"), { dy: 16, stagger: 24, span: 0.28, startAt: 0.88 });
    faqPanel.querySelectorAll("details").forEach((d, i) => addReveal(d, { dy: 14, stagger: i * 22 + 36, span: 0.26, startAt: 0.88 }));
  }

  // .final ("한번 불러 보세요.") — 같은 방식의 글래스 패널 등장
  const finalPanel = document.querySelector(".final");
  if (finalPanel) {
    addReveal(finalPanel, { dy: 72, scale: 0.92, span: 0.36, startAt: 0.92 });
    addReveal(finalPanel.querySelector("h2"), { dy: 16, stagger: 20, span: 0.28, startAt: 0.90 });
    addReveal(finalPanel.querySelector(".sub"), { dy: 14, stagger: 36, span: 0.26, startAt: 0.90 });
    addReveal(finalPanel.querySelector(".cta"), { dy: 14, stagger: 52, span: 0.26, startAt: 0.90 });
  }

  // footer
  const footer = document.querySelector("footer");
  if (footer) addReveal(footer, { dy: 36, scale: 0.97, span: 0.26, startAt: 0.98 });

  // 폴백 케이스 카드(#cases .chap)
  document.querySelectorAll("#cases .chap").forEach((el, i) => addReveal(el, { dy: 42, scale: 0.95, stagger: (i % 2) * 32 }));

  function renderReveals() {
    const H = innerHeight;
    const maxY = Math.max(0, document.documentElement.scrollHeight - H);
    // 페이지 맨 아래 220px 안으로 들어오면 하단 글래스 카드·바닥글이 100% 완성되도록 보정
    const bottomBoost = clamp(1 - (maxY - scrollY) / 220, 0, 1);

    for (const item of reveals) {
      // 부모가 숨겨져 있으면(예: HTML-in-Canvas 가 켜져 원본 숨김) 건너뛴다
      if (item.el.offsetParent === null) continue;
      const r = item.el.getBoundingClientRect();
      // 현재 적용된 translateY 를 빼서 원래 자리 기준으로 계산(흔들림 방지)
      const prevY = lerp(item.dy, 0, item.p);
      const naturalTop = r.top - prevY;
      const startY = H * item.startAt - item.stagger;
      const raw = clamp((startY - naturalTop) / (H * item.span), 0, 1);
      const nearEnd = naturalTop < H + 120 ? bottomBoost : 0;
      const p = ss(0, 1, Math.max(raw, nearEnd));
      if (Math.abs(p - item.p) < 0.002) continue;
      item.p = p;
      const y = lerp(item.dy, 0, p);
      const sc = lerp(item.scale, 1, p);
      item.el.style.opacity = p.toFixed(3);
      item.el.style.transform = sc < 0.999
        ? `translate3d(0, ${y.toFixed(1)}px, 0) scale(${sc.toFixed(4)})`
        : `translate3d(0, ${y.toFixed(1)}px, 0)`;
    }
  }

  let raf = 0;
  function frame(now) {
    raf = 0;
    const dt = Math.min(0.1, Math.max(0.001, (now - lastT) / 1000));
    lastT = now;
    renderCompare(dt);
    renderReveals();
    // #compare 부드러운 따라가기가 아직 수렴 중이면 다음 프레임 이어서
    if (cmpPinned && cmpSec) {
      const total = CMP_BAND * innerHeight;
      const target = clamp((scrollY - cmpTop0() + innerHeight * 0.25) / (total + innerHeight * 0.25), 0, 1);
      if (cmpPs !== null && Math.abs(target - cmpPs) > 0.003) kick();
    }
  }

  function kick() {
    if (!raf) { lastT = performance.now(); raf = requestAnimationFrame(frame); }
  }

  addEventListener("scroll", kick, { passive: true });
  addEventListener("resize", () => { layoutCompare(); kick(); });

  layoutCompare();
  kick();

  window.aideCompare = {
    top() {
      if (!cmpSec) return 0;
      if (!cmpPinned) return cmpTop0() - 96;
      // 세 카드 + Aide 강조까지 모두 선명하게 보이는 위치
      return cmpTop0() + CMP_BAND * innerHeight * 0.86;
    },
  };
})();
