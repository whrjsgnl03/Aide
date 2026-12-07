// "이렇게 시켜요" — 실제 명령 5개를 맥 창 모형 안에서 재현한다 (말하기 → 보기 → 클릭·입력·그리기 → 답하기).
// 진짜 녹화본이 아니라 동작을 단순하게 다시 그린 예시라고 화면에 밝힌다.
(() => {
  const $ = s => document.querySelector(s);
  const root = $("#demo"); if (!root) return;
  const cmdsEl = $("#cmds"), screen = $("#mscreen"), cursor = $("#mcursor"), drop = $("#mdrop"), bubble = $("#mbubble"), title = $("#macTitle");
  const lang = () => (document.documentElement.lang === "ko" ? "ko" : "en");
  const T = o => o[lang()];
  const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const lines = (n, cls = "m-l") => Array.from({ length: n }, (_, i) => `<i class="${cls}" style="width:${[92, 84, 96, 70, 88, 64, 90, 78, 58][i % 9]}%"></i>`).join("");

  const S = [
    {
      cmd: { ko: "이 페이지 세 줄로 요약해 줘", en: "Summarize this page in three lines" },
      win: "Chrome — news.example.com",
      screen: () => `<div class="m-browser"><div class="m-url">news.example.com/launch</div>
        <h4>${T({ ko: "새 기능 발표 — 다음 주 출시", en: "Launch notes — shipping next week" })}</h4>${lines(9)}</div>`,
      async act(c) { for (const l of c.all(".m-l")) { l.classList.add("read"); await c.wait(150); } },
      ans: { ko: "세 가지예요. 새 기능은 다음 주에 나오고, 가격은 그대로고, 베타 신청은 금요일까지예요.",
             en: "Three things: it ships next week, the price stays the same, and beta sign-ups close Friday." },
    },
    {
      cmd: { ko: "설정 버튼 어디 있어?", en: "Where's the settings button?" },
      win: "Notes",
      screen: () => `<div class="m-app"><div class="m-tools"><b></b><b></b><b></b><span></span><b></b><b class="gear">
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3M4.9 4.9 7 7M17 17l2.1 2.1M4.9 19.1 7 17M17 7l2.1-2.1"/></svg></b></div>
        <div class="m-doc">${lines(7)}</div></div>`,
      async act(c) { await c.wait(400); c.circle(".gear"); await c.wait(900); },
      ans: { ko: "오른쪽 위 톱니바퀴예요. 동그라미 쳐 뒀어요.", en: "It's the gear at the top right. I've circled it." },
    },
    {
      cmd: { ko: "이 양식 내 정보로 채워 줘", en: "Fill in this form with my details" },
      win: "Chrome — signup.example.com",
      screen: () => `<div class="m-form"><h4>${T({ ko: "행사 참가 신청", en: "Event sign-up" })}</h4>
        ${[["이름", "Name"], ["이메일", "Email"], ["전화", "Phone"]].map(([k, e]) => `<label>${T({ ko: k, en: e })}<span class="m-in"></span></label>`).join("")}
        <span class="m-btn">${T({ ko: "제출", en: "Submit" })}</span></div>`,
      async act(c) {
        const vals = T({ ko: ["김하늘", "sky@example.com", "010-1234-5678"], en: ["Sky Kim", "sky@example.com", "(555) 123-4567"] });
        const ins = c.all(".m-in");
        for (let i = 0; i < ins.length; i++) { await c.cursorTo(ins[i]); c.click(); await c.type(ins[i], vals[i]); }
        await c.cursorTo(c.one(".m-btn"), 0.3); c.one(".m-btn").classList.add("hold");
      },
      ans: { ko: "다 채웠어요. 제출은 되돌릴 수 없으니 먼저 물어볼게요 — 제출할까요?",
             en: "All filled in. Submitting can't be undone, so I'm asking first — submit it?" },
      ask: true,
    },
    {
      cmd: { ko: "다운로드 폴더 사진들 날짜순으로 이름 바꿔 줘", en: "Rename the photos in Downloads by date" },
      win: "Finder — Downloads",
      screen: () => `<div class="m-files">${["IMG_4821.jpg", "IMG_0193.jpg", "photo (3).jpg", "IMG_7720.jpg", "screenshot.jpg"]
        .map(n => `<div class="m-f"><i></i><span>${n}</span><em>${T({ ko: "사진", en: "Photo" })}</em></div>`).join("")}</div>`,
      async act(c) {
        const days = ["11-02", "11-02", "11-08", "11-15", "11-21"];
        let i = 0;
        for (const r of c.all(".m-f span")) { await c.wait(320); r.parentElement.classList.add("flash"); r.textContent = `2026-${days[i]} ${T({ ko: "사진", en: "photo" })} ${++i}.jpg`; }
      },
      ans: { ko: "사진 5장을 찍은 날짜순으로 이름 바꿨어요.", en: "Renamed 5 photos in the order they were taken." },
    },
    {
      cmd: { ko: "이 오류 뭐야?", en: "What's this error?" },
      win: "Terminal — zsh",
      screen: () => `<div class="m-term"><p>$ python3 app.py</p><p>Traceback (most recent call last):</p><p>  File "app.py", line 1, in &lt;module&gt;</p>
        <p>    import requests</p><p class="err">ModuleNotFoundError: No module named 'requests'</p><p>$ <span class="caret"></span></p></div>`,
      async act(c) { await c.wait(500); c.one(".err").classList.add("hl"); c.circle(".err", 1.08); await c.wait(900); },
      ans: { ko: "requests 패키지가 없어서 나는 오류예요. pip install requests 로 설치하면 돼요. 실행할까요?",
             en: "The requests package isn't installed. Run pip install requests to fix it. Want me to run it?" },
      ask: true,
    },
  ];

  // 명령 목록
  function renderCmds() {
    cmdsEl.innerHTML = S.map((s, i) => `<li><button type="button" data-i="${i}"><span>“${T(s.cmd)}”</span><i></i></button></li>`).join("");
    cmdsEl.querySelectorAll("button").forEach(b => b.onclick = () => play(+b.dataset.i, true));
  }

  const kScale = () => (screen.getBoundingClientRect().width / screen.offsetWidth) || 1;

  // ── 재생
  let run = 0, cur = 0, auto = true, visible = false;
  class Stop extends Error {}
  function ctx(my) {
    const alive = () => { if (my !== run) throw new Stop(); };
    const c = {
      wait: async ms => { await new Promise(r => setTimeout(r, reduce ? ms * 0.3 : ms)); alive(); },
      one: s => screen.querySelector(s), all: s => [...screen.querySelectorAll(s)],
      async cursorTo(el, fx = 0.15) {
        const r = el.getBoundingClientRect(), b = screen.getBoundingClientRect(), k = kScale();
        cursor.style.left = (r.left - b.left + r.width * fx) / k + "px"; cursor.style.top = (r.top - b.top + r.height * 0.55) / k + "px";
        cursor.classList.add("on"); await c.wait(650);
      },
      click() { cursor.classList.remove("click"); void cursor.offsetWidth; cursor.classList.add("click"); },
      async type(el, text) { el.classList.add("focus"); for (const ch of text) { el.textContent += ch; await c.wait(45); } el.classList.remove("focus"); },
      circle(sel, pad = 1.5) {
        const el = screen.querySelector(sel), b = screen.getBoundingClientRect(), k = kScale(), r0 = el.getBoundingClientRect();
        const r = { left: (r0.left - b.left) / k + b.left, top: (r0.top - b.top) / k + b.top, width: r0.width / k, height: r0.height / k };
        const w = r.width * pad + 16, h = r.height * pad + 14;
        const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
        svg.setAttribute("class", "m-circle"); svg.setAttribute("width", w); svg.setAttribute("height", h);
        svg.style.left = (r.left - b.left + r.width / 2 - w / 2) + "px"; svg.style.top = (r.top - b.top + r.height / 2 - h / 2) + "px";
        svg.innerHTML = `<ellipse cx="${w / 2}" cy="${h / 2}" rx="${w / 2 - 4}" ry="${h / 2 - 4}" pathLength="1"/>`;
        screen.append(svg); requestAnimationFrame(() => svg.classList.add("draw"));
      },
      async say(text, cls) {
        bubble.className = "mbubble on " + cls; bubble.textContent = "";
        for (const ch of text) { bubble.textContent += ch; await c.wait(cls === "you" ? 38 : 26); }
      },
    };
    return c;
  }
  async function play(i, byUser) {
    const my = ++run; cur = i; if (byUser) auto = true;
    cmdsEl.querySelectorAll("li").forEach((li, k) => { li.classList.toggle("on", k === i); li.classList.remove("done"); });
    const s = S[i], c = ctx(my);
    try {
      screen.innerHTML = s.screen(); title.textContent = s.win;
      cursor.className = "mcursor"; bubble.className = "mbubble"; drop.className = "mdrop";
      await c.wait(500);
      drop.className = "mdrop on listen";                       // ⌥ 누르고 말하기
      await c.say(T(s.cmd), "you");
      await c.wait(350);
      drop.className = "mdrop on think"; bubble.className = "mbubble";
      await s.act(c);                                            // 화면 보고 하기
      cursor.classList.remove("on");
      drop.className = "mdrop on talk";                          // 답하기
      await c.say(T(s.ans), "aide" + (s.ask ? " ask" : ""));
      drop.className = "mdrop on";
      cmdsEl.children[i].classList.add("done");
      seenNow.add(i); updateSkip();
      if (locked && seenNow.size >= S.length) { await c.wait(2200); unlock(true); return; }
      await c.wait(locked ? 1500 : s.ask ? 3200 : 2600);
      if (locked) { const nx = [...S.keys()].map(k => (i + 1 + k) % S.length).find(k => !seenNow.has(k)); play(nx ?? (i + 1) % S.length); }
      else if (auto && visible) play((i + 1) % S.length);
    } catch (e) { if (!(e instanceof Stop)) throw e; }
  }

  // ── 고정: 섹션 맨 위가 화면 맨 위에 닿으면 멈추고(아래로만 막음), 다섯 장면을 다 보면 풀린다.
  //    위로는 언제든 갈 수 있고, "건너뛰기"·Esc 로 바로 빠져나간다. 움직임 줄이기면 고정하지 않는다.
  const pin = !reduce, panel = root.querySelector(".demo-panel"), skip = $("#demoSkip");
  const seenNow = new Set();
  let locked = false, done = false, lastY = scrollY, navJump = 0;
  const lockY = () => root.getBoundingClientRect().top + scrollY;
  function fit() {   // 패널이 화면보다 크면 줄여서 한 화면에 다 보이게
    if (!pin) return;
    panel.style.transform = "";
    const room = innerHeight - 64 - 24, k = Math.min(1, room / panel.offsetHeight);
    panel.style.transform = k < 1 ? `scale(${k})` : "";
  }
  function updateSkip() {
    skip.hidden = !locked;
    skip.textContent = (lang() === "ko" ? "건너뛰기 ↓ · " : "Skip ↓ · ") + `${Math.min(seenNow.size + 1, S.length)}/${S.length}`;
  }
  function lock() {   // 멈추는 순간 첫 장면부터 다시 — 다섯 개를 처음부터 끝까지 보게
    locked = true; scrollTo(0, lockY()); seenNow.clear(); visible = true; updateSkip(); play(0);
  }
  function unlock(finished) { locked = false; done = true; updateSkip(); if (finished) scrollBy({ top: innerHeight * 0.4, behavior: "smooth" }); }
  if (pin) {
    document.documentElement.classList.add("demo-pinned");
    fit(); addEventListener("resize", fit); addEventListener("load", fit);
    document.addEventListener("click", e => { const a = e.target.closest('a[href^="#"]'); if (a) navJump = performance.now(); });
    addEventListener("scroll", () => {
      const y = scrollY, L = lockY();
      if (!locked && !done && performance.now() - navJump > 1200 && lastY < L - 1 && y >= L - 1) lock();
      else if (locked && y > L + 1) scrollTo(0, L);                       // 아래로는 못 감
      else if (locked && y < L - innerHeight * 0.25) { locked = false; updateSkip(); }   // 위로 나가면 풀림(다시 오면 또 멈춤)
      lastY = scrollY;
    }, { passive: true });
    const down = dy => locked && dy > 0;
    addEventListener("wheel", e => { if (down(e.deltaY)) e.preventDefault(); }, { passive: false });
    let ty = 0;
    addEventListener("touchstart", e => { ty = e.touches[0].clientY; }, { passive: true });
    addEventListener("touchmove", e => { if (down(ty - e.touches[0].clientY)) e.preventDefault(); }, { passive: false });
    addEventListener("keydown", e => {
      if (!locked) return;
      if (e.key === "Escape") { unlock(false); return; }
      if ([" ", "PageDown", "ArrowDown", "End"].includes(e.key) && !e.target.closest("input,textarea,button")) e.preventDefault();
    });
    skip.onclick = () => { unlock(false); scrollBy({ top: innerHeight * 0.7, behavior: "smooth" }); };
  }

  new IntersectionObserver(([e]) => {
    const was = visible; visible = e.isIntersecting;
    if (visible && !was) play(cur);
    if (!visible) run++;                                         // 화면 밖이면 멈춤
  }, { threshold: 0.35 }).observe(root.querySelector(".mac"));

  // 재생 전에도 빈 상자로 보이지 않게 첫 장면 화면을 미리 깔아 둔다
  const still = () => { if (!visible) { screen.innerHTML = S[cur].screen(); title.textContent = S[cur].win; } };
  window.aideDemo = { relang() { renderCmds(); still(); updateSkip(); fit(); if (visible) play(cur); } };
  renderCmds(); still();
})();
