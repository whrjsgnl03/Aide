// 기본 자동 스크롤: 페이지가 열리면 부드럽게 아래로 흐르며 설명·설치 애니메이션을 보여 준다.
// 사용자가 직접 스크롤하거나 조작하면 즉시 멈추고, 오른쪽에 "자동 스크롤" 버튼이 나타난다.
// 버튼을 누르면 다시 자동 스크롤을 이어간다(맨 아래라면 처음부터).
(() => {
  const btn = document.getElementById("autoScrollBtn");
  if (!btn) return;

  const ko = () => document.documentElement.lang === "ko";
  const labelEl = btn.querySelector("span");
  const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;

  const storyEl = document.getElementById("story");
  const casesEl = document.getElementById("cases");
  const compareEl = document.getElementById("compare");
  const workspaceEl = document.getElementById("workspace");
  const installEl = document.getElementById("install");
  const phoneEl = document.getElementById("phone");

  let active = false;
  let raf = 0;
  let lastT = 0;
  let pos = scrollY;
  let lastAppliedY = scrollY;
  let curSpeed = 0;
  let startTimer = 0;

  function updateLabel() {
    const label = ko() ? "자동 스크롤" : "Auto-scroll";
    if (labelEl) labelEl.textContent = label;
    btn.setAttribute("aria-label", label);
  }

  function setButtonVisible(visible) {
    btn.classList.toggle("on", visible);
    btn.setAttribute("aria-hidden", visible ? "false" : "true");
    btn.tabIndex = visible ? 0 : -1;
  }

  function inPinnedRange(el, activeClass) {
    if (!el) return false;
    if (activeClass && !document.documentElement.classList.contains(activeClass) && !el.classList.contains(activeClass)) return false;
    const r = el.getBoundingClientRect();
    return r.top <= 40 && r.bottom >= innerHeight + 40;
  }

  function targetSpeed() {
    // 1번(#story)·2번(#cases)·메인창(#workspace)·설치(#install) 모두 장면당 동일하게 약 4.2초로 통일
    if (inPinnedRange(storyEl, "hic-on")) return innerHeight * 0.78;
    if (inPinnedRange(casesEl, "hic-cases-on")) return innerHeight * 0.78;
    if (inPinnedRange(compareEl, "cmp-pinned")) return innerHeight * 0.40;
    if (inPinnedRange(workspaceEl, "hic-ws-on")) return innerHeight * 0.685;
    if (inPinnedRange(installEl, "hic-install-on")) return innerHeight * 0.685;
    if (inPinnedRange(phoneEl, "ph-on")) return innerHeight * 0.685;
    // 일반 읽기 구간
    return 235;
  }

  function maxScroll() {
    return Math.max(0, document.documentElement.scrollHeight - innerHeight);
  }

  function stop(showButton = true) {
    clearTimeout(startTimer);
    startTimer = 0;
    active = false;
    if (raf) { cancelAnimationFrame(raf); raf = 0; }
    curSpeed = 0;
    if (showButton) setButtonVisible(true);
  }

  function step(now) {
    raf = 0;
    if (!active) return;
    const dt = Math.min(0.05, Math.max(0, (now - lastT) / 1000));
    lastT = now;

    // 가속을 부드럽게 따라가서 섹션 전환 때 툭 튀지 않게
    const want = targetSpeed();
    curSpeed += (want - curSpeed) * Math.min(1, dt * 6);
    pos += curSpeed * dt;

    const max = maxScroll();
    if (pos >= max - 1) {
      scrollTo({ top: max, behavior: "instant" });
      lastAppliedY = max;
      stop(true);
      return;
    }

    const clamped = Math.min(max, Math.max(0, pos));
    lastAppliedY = clamped;
    scrollTo({ top: clamped, behavior: "instant" });
    raf = requestAnimationFrame(step);
  }

  function start(delayMs = 0) {
    clearTimeout(startTimer);
    if (active) return;
    setButtonVisible(false);
    const go = () => {
      if (maxScroll() - scrollY <= 4) {
        // 맨 아래에서 다시 누르면 맨 위부터 재생
        scrollTo({ top: 0, behavior: "instant" });
      }
      pos = scrollY;
      lastAppliedY = pos;
      curSpeed = 0;
      active = true;
      lastT = performance.now();
      raf = requestAnimationFrame(step);
    };
    if (delayMs > 0) startTimer = setTimeout(go, delayMs);
    else go();
  }

  // 사용자 직접 스크롤 감지 (휠·터치·스크롤 키·스크롤바 드래그)
  const pauseByUser = () => {
    if (active || startTimer) stop(true);
  };

  addEventListener("wheel", pauseByUser, { passive: true });
  addEventListener("touchstart", pauseByUser, { passive: true });
  addEventListener("touchmove", pauseByUser, { passive: true });

  const SCROLL_KEYS = new Set(["ArrowDown", "ArrowUp", "PageDown", "PageUp", "Home", "End", " "]);
  addEventListener("keydown", e => {
    const a = document.activeElement;
    const inInput = a && (a.tagName === "INPUT" || a.tagName === "TEXTAREA" || a.isContentEditable);
    if (e.key === "Alt" || (!inInput && SCROLL_KEYS.has(e.key))) pauseByUser();
  });

  // 스크롤바 직접 드래그 감지 (우리 scrollTo 와 차이가 클 때만)
  addEventListener("scroll", () => {
    if (!active) return;
    if (Math.abs(scrollY - lastAppliedY) > 36) stop(true);
  }, { passive: true });

  // 메뉴 이동·체험판 조작·입력 시에도 자동 스크롤을 멈춰 방해하지 않는다
  document.addEventListener("click", e => {
    if (e.target.closest("#autoScrollBtn")) return;
    if (e.target.closest('a[href^="#"], #try, #aideDock, #wsTabs, details summary')) pauseByUser();
  });
  document.addEventListener("focusin", e => {
    if (e.target.closest("input, textarea")) pauseByUser();
  });

  btn.addEventListener("click", () => start(0));

  updateLabel();
  window.aideAutoScroll = {
    relang: updateLabel,
    start: () => start(0),
    stop: () => stop(true),
    isActive: () => active,
  };

  // 기본값: 자동 스크롤 켜짐 (움직임 줄이기 설정 시에는 버튼만 표시)
  if (reduce) {
    setButtonVisible(true);
  } else {
    // 첫 화면을 잠깐 본 뒤 부드럽게 시작
    start(700);
  }
})();
