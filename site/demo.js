// "이렇게 시켜요" — 실제 명령 5개를 맥 창 모형 안에서 재현한다 (말하기 → 보기 → 클릭·입력·그리기 → 답하기).
// 시간으로 재생하지 않고 **스크롤 위치로** 그린다: 동영상 재생 막대를 손으로 끄는 것처럼
// 빨리 스크롤하면 빨리 넘어가고, 거꾸로 올리면 되감긴다. 장면마다 상태를 처음부터 다시 계산(멱등)하므로 어느 위치로 튀어도 맞다.
// 진짜 녹화본이 아니라 동작을 단순하게 다시 그린 예시라고 화면에 밝힌다.
(() => {
  const $ = s => document.querySelector(s);
  const root = $("#demo"); if (!root) return;
  const cmdsEl = $("#cmds"), screen = $("#mscreen"), cursor = $("#mcursor"), drop = $("#mdrop"), bubble = $("#mbubble"), title = $("#macTitle");
  const panel = root.querySelector(".demo-panel");
  const lang = () => (document.documentElement.lang === "ko" ? "ko" : "en");
  const T = o => o[lang()];
  const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
  const seg = (t, a, b) => clamp((t - a) / (b - a));          // t 가 [a,b] 에서 0→1
  const cut = (text, f) => [...text].slice(0, Math.round([...text].length * f)).join("");
  const lines = n => Array.from({ length: n }, (_, i) => `<i class="m-l" style="width:${[92, 84, 96, 70, 88, 64, 90, 78, 58][i % 9]}%"></i>`).join("");

  // 장면: screen() = 처음 화면, act(c, a) = 행동 단계 진행도 a(0→1)에 맞는 상태로 맞춤
  const S = [
    {
      cmd: { ko: "이 페이지 세 줄로 요약해 줘", en: "Summarize this page in three lines" },
      win: "Chrome — news.example.com",
      screen: () => `<div class="m-browser"><div class="m-url">news.example.com/launch</div>
        <h4>${T({ ko: "새 기능 발표 — 다음 주 출시", en: "Launch notes — shipping next week" })}</h4>${lines(9)}</div>`,
      act(c, a) { c.all(".m-l").forEach((l, i, all) => l.classList.toggle("read", a * all.length > i)); },
      ans: { ko: "세 가지예요. 새 기능은 다음 주에 나오고, 가격은 그대로고, 베타 신청은 금요일까지예요.",
             en: "Three things: it ships next week, the price stays the same, and beta sign-ups close Friday." },
    },
    {
      cmd: { ko: "설정 버튼 어디 있어?", en: "Where's the settings button?" },
      win: "Notes",
      screen: () => `<div class="m-app"><div class="m-tools"><b></b><b></b><b></b><span></span><b></b><b class="gear">
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3M4.9 4.9 7 7M17 17l2.1 2.1M4.9 19.1 7 17M17 7l2.1-2.1"/></svg></b></div>
        <div class="m-doc">${lines(7)}</div></div>`,
      act(c, a) { c.circle(".gear", 1.5, seg(a, 0.25, 0.85)); },
      ans: { ko: "오른쪽 위 톱니바퀴예요. 동그라미 쳐 뒀어요.", en: "It's the gear at the top right. I've circled it." },
    },
    {
      cmd: { ko: "이 양식 내 정보로 채워 줘", en: "Fill in this form with my details" },
      win: "Chrome — signup.example.com",
      screen: () => `<div class="m-form"><h4>${T({ ko: "행사 참가 신청", en: "Event sign-up" })}</h4>
        ${[["이름", "Name"], ["이메일", "Email"], ["전화", "Phone"]].map(([k, e]) => `<label>${T({ ko: k, en: e })}<span class="m-in"></span></label>`).join("")}
        <span class="m-btn">${T({ ko: "제출", en: "Submit" })}</span></div>`,
      act(c, a) {
        const vals = T({ ko: ["김하늘", "sky@example.com", "010-1234-5678"], en: ["Sky Kim", "sky@example.com", "(555) 123-4567"] });
        const ins = c.all(".m-in"), per = 0.85 / ins.length;
        let at = null;
        ins.forEach((el, i) => {
          const f = seg(a, i * per + per * 0.25, (i + 1) * per);   // 앞 1/4 은 커서 이동, 나머지는 입력
          el.textContent = cut(vals[i], f);
          const live = a > 0 && a >= i * per && a < (i + 1) * per;
          el.classList.toggle("focus", live);
          if (live) at = el;
        });
        const btn = c.one(".m-btn");
        btn.classList.toggle("hold", a >= 0.9);
        if (a >= 0.85) c.cursor(btn, 0.3, true); else c.cursor(at, 0.15, !!at);
      },
      ans: { ko: "다 채웠어요. 제출은 되돌릴 수 없으니 먼저 물어볼게요 — 제출할까요?",
             en: "All filled in. Submitting can't be undone, so I'm asking first — submit it?" },
      ask: true,
    },
    {
      cmd: { ko: "다운로드 폴더 사진들 날짜순으로 이름 바꿔 줘", en: "Rename the photos in Downloads by date" },
      win: "Finder — Downloads",
      names: ["IMG_4821.jpg", "IMG_0193.jpg", "photo (3).jpg", "IMG_7720.jpg", "screenshot.jpg"],
      screen() { return `<div class="m-files">${this.names.map(n => `<div class="m-f"><i></i><span>${n}</span><em>${T({ ko: "사진", en: "Photo" })}</em></div>`).join("")}</div>`; },
      act(c, a) {
        const days = ["11-02", "11-02", "11-08", "11-15", "11-21"];
        c.all(".m-f span").forEach((r, i) => {
          const done = a * 5.4 > i + 0.4;
          r.parentElement.classList.toggle("flash", done);
          r.textContent = done ? `2026-${days[i]} ${T({ ko: "사진", en: "photo" })} ${i + 1}.jpg` : this.names[i];
        });
      },
      ans: { ko: "사진 5장을 찍은 날짜순으로 이름 바꿨어요.", en: "Renamed 5 photos in the order they were taken." },
    },
    {
      cmd: { ko: "이 오류 뭐야?", en: "What's this error?" },
      win: "Terminal — zsh",
      screen: () => `<div class="m-term"><p>$ python3 app.py</p><p>Traceback (most recent call last):</p><p>  File "app.py", line 1, in &lt;module&gt;</p>
        <p>    import requests</p><p><span class="err">ModuleNotFoundError: No module named 'requests'</span></p><p>$ <span class="caret"></span></p></div>`,
      act(c, a) { c.one(".err").classList.toggle("hl", a > 0.15); c.circle(".err", 1, seg(a, 0.3, 0.9)); },
      ans: { ko: "requests 패키지가 없어서 나는 오류예요. pip install requests 로 설치하면 돼요. 실행할까요?",
             en: "The requests package isn't installed. Run pip install requests to fix it. Want me to run it?" },
      ask: true,
    },
  ];

  // 한 장면 안의 시간표 (t: 0→1)
  const TL = { say: [0.04, 0.28], act: [0.34, 0.66], ans: [0.7, 0.94] };

  const kScale = () => (screen.getBoundingClientRect().width / screen.offsetWidth) || 1;
  const ctx = {
    one: s => screen.querySelector(s), all: s => [...screen.querySelectorAll(s)],
    cursor(el, fx, on) {
      cursor.classList.toggle("on", !!(el && on));
      if (!el) return;
      const r = el.getBoundingClientRect(), b = screen.getBoundingClientRect(), k = kScale();
      cursor.style.left = (r.left - b.left + r.width * fx) / k + "px"; cursor.style.top = (r.top - b.top + r.height * 0.55) / k + "px";
    },
    circle(sel, pad, prog) {   // 한 번 만들고, 진행도만큼 선을 그린다
      let svg = screen.querySelector(`svg.m-circle[data-for="${sel}"]`);
      if (!svg) {
        const el = screen.querySelector(sel), b = screen.getBoundingClientRect(), k = kScale(), r0 = el.getBoundingClientRect();
        const r = { left: (r0.left - b.left) / k, top: (r0.top - b.top) / k, width: r0.width / k, height: r0.height / k };
        // 거의 정사각형이면 동그라미, 길쭉하면 둥근 네모(납작한 타원은 어색하다)
        const wide = r.width / r.height > 2.2;
        const w = wide ? r.width + 20 : r.width * pad + 16, h = wide ? r.height + 14 : r.height * pad + 14;
        svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
        svg.setAttribute("class", "m-circle"); svg.dataset.for = sel; svg.setAttribute("width", w); svg.setAttribute("height", h);
        svg.style.left = (r.left + r.width / 2 - w / 2) + "px"; svg.style.top = (r.top + r.height / 2 - h / 2) + "px";
        svg.innerHTML = wide
          ? `<rect x="3" y="3" width="${w - 6}" height="${h - 6}" rx="9" pathLength="1"/>`
          : `<ellipse cx="${w / 2}" cy="${h / 2}" rx="${w / 2 - 4}" ry="${h / 2 - 4}" pathLength="1"/>`;
        screen.append(svg);
      }
      svg.firstElementChild.style.strokeDashoffset = String(1 - prog);
      svg.style.opacity = prog > 0 ? 1 : 0;
    },
  };

  let shown = -1;
  function setScene(i) {
    if (i === shown) return;
    shown = i;
    const s = S[i];
    screen.innerHTML = s.screen(); title.textContent = s.win;
    cursor.classList.remove("on");
    cmdsEl.querySelectorAll("li").forEach((li, k) => {
      li.classList.toggle("on", k === i); li.classList.toggle("done", k < i);
      const bar = li.querySelector("i"); if (bar) bar.style.transform = `scaleX(${k < i ? 1 : 0})`;
    });
  }
  // 장면 i 를 진행도 t 상태로 그린다
  function render(i, t) {
    setScene(i);
    const s = S[i];
    const sayF = seg(t, ...TL.say), actF = seg(t, ...TL.act), ansF = seg(t, ...TL.ans);
    s.act(ctx, actF);
    if (t >= TL.act[1]) cursor.classList.remove("on");
    // 물방울: 듣기 → 생각 → 말하기
    const phase = t < TL.say[0] ? "" : t < TL.say[1] + 0.03 ? " on listen" : t < TL.act[1] + 0.02 ? " on think" : t < TL.ans[1] ? " on talk" : " on";
    if (drop.className !== "mdrop" + phase) drop.className = "mdrop" + phase;
    // 말풍선: 내 말 → (행동 중엔 숨김) → Aide 답
    if (t >= TL.ans[0]) { bubble.className = "mbubble on aide" + (s.ask ? " ask" : ""); bubble.textContent = cut(T(s.ans), ansF); }
    else if (t >= TL.say[0] && t < TL.act[0]) { bubble.className = "mbubble on you"; bubble.textContent = cut(T(s.cmd), sayF); }
    else bubble.className = "mbubble";
    const bar = cmdsEl.children[i]?.querySelector("i");
    if (bar) bar.style.transform = `scaleX(${t.toFixed(3)})`;
  }

  // 명령 목록 — 누르면 그 장면으로 가서 저절로 끝까지 (스크롤하면 바로 멈춤)
  function renderCmds() {
    cmdsEl.innerHTML = S.map((s, i) => `<li><button type="button" data-i="${i}"><span>“${T(s.cmd)}”</span><i></i></button></li>`).join("");
    cmdsEl.querySelectorAll("button").forEach(b => b.onclick = () => jump(+b.dataset.i));
    shown = -1;
  }

  const pin = !reduce;
  const BAND = 0.8;   // 장면 하나 = 화면 높이의 80% 만큼 스크롤
  const top0 = () => root.getBoundingClientRect().top + scrollY;
  const span = () => S.length * BAND * innerHeight;
  function fit() {   // 패널이 화면보다 크면 줄여서 한 화면에 다 보이게
    panel.style.transform = "";
    if (!pin) return;
    const room = innerHeight - 64 - 24, k = Math.min(1, room / panel.offsetHeight);
    panel.style.transform = k < 1 ? `scale(${k})` : "";
  }
  function frame() {
    const p = clamp((scrollY - top0()) / span(), 0, 0.99999) * S.length;
    const i = Math.floor(p);
    render(i, p - i);
  }

  let auto = null;
  function jump(i) {
    if (!pin) { render(i, 1); return; }
    const from = top0() + i * BAND * innerHeight, to = from + BAND * innerHeight * 0.97;
    const go = y => scrollTo({ top: y, behavior: "instant" });   // 페이지의 부드러운 스크롤과 겹치지 않게
    go(from);
    const t0 = performance.now(), dur = 2600;
    const step = now => {
      if (auto !== step) return;
      const f = clamp((now - t0) / dur);
      go(from + (to - from) * f);
      if (f < 1) requestAnimationFrame(step); else auto = null;
    };
    auto = step; requestAnimationFrame(step);
  }
  const stopAuto = () => { auto = null; };

  if (pin) {
    document.documentElement.classList.add("demo-pinned");
    root.style.height = `calc(${S.length * BAND * 100}vh + 100vh)`;
    let queued = false;
    addEventListener("scroll", () => { if (!queued) { queued = true; requestAnimationFrame(() => { queued = false; frame(); }); } }, { passive: true });
    addEventListener("resize", () => { fit(); shown = -1; frame(); });
    addEventListener("load", () => { fit(); frame(); });
    ["wheel", "touchstart", "keydown"].forEach(ev => addEventListener(ev, stopAuto, { passive: true }));
  }

  window.aideDemo = { relang() { renderCmds(); fit(); pin ? frame() : render(0, 1); } };
  renderCmds(); fit();
  pin ? frame() : render(0, 1);   // 움직임 줄이기: 고정 없이 첫 장면 완성 화면, 명령을 누르면 그 장면 완성 화면
})();
