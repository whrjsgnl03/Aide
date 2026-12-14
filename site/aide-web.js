// 이 페이지 안에서 진짜로 움직이는 Aide 체험판.
// 앱과 같은 순서: ⌥ 를 누른 채 말하기(또는 입력) → 떼면 생각 → 페이지를 스크롤하고, 커서를 옮기고, 누르고, 그리고 → 답.
// 되돌릴 수 없는 일(바깥 링크 열기)은 먼저 묻는다. Esc 는 멈추고 그림을 지운다. 빈 소리로 짧게 누른 건 조용히 닫는다.
// 서버도 AI 도 없다 — 이 페이지에 대한 질문만 낱말로 알아듣는다. 모르는 말엔 할 수 있는 예를 보여 준다.
(() => {
  const $ = s => document.querySelector(s);
  const ko = () => document.documentElement.lang === "ko";
  const T = (k, e) => (ko() ? k : e);
  const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  const vis = el => { if (!el) return false; const r = el.getBoundingClientRect(); return r.width > 0 && r.height > 0; };
  const first = sel => [...document.querySelectorAll(sel)].find(vis) || null;

  const keyBtn = $("#aideKey"), chipsEl = $("#aideChips"), form = $("#aideForm"), input = $("#aideInput");
  const dock = $("#aideDock"), bubble = $("#aideBubble"), icon = $("#aideIcon"), cursor = $("#aideCursor"), marksEl = $("#aideMarks");
  if (!keyBtn || !dock) return;

  // ───────── 화면에 그리기 (요소를 따라다님: 스크롤해도 제자리) ─────────
  let marks = [];
  function scribble(w, h) {   // 손으로 그린 듯한 동그라미 — 시작과 끝이 살짝 엇갈린다
    const cx = w / 2, cy = h / 2, rx = w / 2 - 6, ry = h / 2 - 6, n = 64, s = -2.4, e = s + Math.PI * 2 + 0.5;
    let d = "";
    for (let i = 0; i <= n; i++) {
      const t = s + (e - s) * i / n, j = 1 + Math.sin(t * 3 + 1.3) * 0.02 + (i / n - 0.5) * 0.06;
      d += (i ? "L" : "M") + (cx + rx * j * Math.cos(t)).toFixed(1) + " " + (cy + ry * j * Math.sin(t)).toFixed(1);
    }
    return d;
  }
  function place(m) {
    const r = m.el.getBoundingClientRect();
    if (m.kind === "num") { m.node.style.transform = `translate(${r.left - 14}px, ${r.top - 14}px)`; return; }
    m.node.style.transform = `translate(${r.left + r.width / 2 - m.w / 2}px, ${r.top + r.height / 2 - m.h / 2}px)`;
  }
  function draw(el, kind = "auto") {
    const r = el.getBoundingClientRect();
    const wide = kind === "box" || (kind === "auto" && r.width / r.height > 2.6);
    const w = wide ? r.width + 22 : Math.max(r.width, r.height * 0.8) * 1.3 + 22, h = wide ? r.height + 18 : r.height * 1.35 + 22;
    const node = document.createElementNS("http://www.w3.org/2000/svg", "svg");
    node.setAttribute("class", "amark"); node.setAttribute("width", w); node.setAttribute("height", h);
    node.innerHTML = wide
      ? `<rect x="4" y="4" width="${w - 8}" height="${h - 8}" rx="12" pathLength="1"/>`
      : `<path d="${scribble(w, h)}" pathLength="1"/>`;
    marksEl.append(node);
    const m = { el, node, w, h, kind: "shape" }; marks.push(m); place(m);
    requestAnimationFrame(() => node.classList.add("on"));
    track();
  }
  function number(el, n) {
    const node = document.createElement("b"); node.className = "anum"; node.textContent = n;
    marksEl.append(node);
    const m = { el, node, kind: "num" }; marks.push(m); place(m);
    requestAnimationFrame(() => node.classList.add("on"));
    track();
  }
  let tracking = false;
  function track() {
    if (tracking) return; tracking = true;
    const loop = () => { if (!marks.length) { tracking = false; return; } marks.forEach(place); requestAnimationFrame(loop); };
    requestAnimationFrame(loop);
  }
  function clearMarks() { marks.forEach(m => m.node.remove()); marks = []; }

  // ───────── 커서 · 스크롤 · 클릭 ─────────
  let cx = 0, cy = 0;
  function cursorFromDock() {
    const r = icon.getBoundingClientRect(); cx = r.left + r.width / 2; cy = r.top;
    cursor.style.transition = "none"; cursor.style.transform = `translate(${cx}px, ${cy}px)`;
    cursor.getBoundingClientRect(); cursor.style.transition = "";
  }
  async function point(el, fx = 0.5, fy = 0.55) {
    const r = el.getBoundingClientRect();
    cx = r.left + r.width * fx; cy = r.top + r.height * fy;
    cursor.classList.add("on"); cursor.style.transform = `translate(${cx}px, ${cy}px)`;
    await sleep(reduce ? 50 : 700);
  }
  async function press(el) {
    await point(el);
    const ring = document.createElement("i"); ring.className = "aring"; ring.style.transform = `translate(${cx}px, ${cy}px)`;
    marksEl.append(ring); setTimeout(() => ring.remove(), 700);
    cursor.classList.add("down"); await sleep(140); cursor.classList.remove("down");
    el.click(); await sleep(250);
  }
  async function settle() {
    let last = -1, same = 0;
    for (let i = 0; i < 90 && same < 4; i++) { await new Promise(requestAnimationFrame); same = scrollY === last ? same + 1 : 0; last = scrollY; }
  }
  async function go(el, where = "center") {
    const r = el.getBoundingClientRect();
    const top = where === "start" ? scrollY + r.top - 84 : scrollY + r.top + r.height / 2 - innerHeight * 0.45;
    if (Math.abs(top - scrollY) < 30) return;
    scrollTo({ top: Math.max(0, top), behavior: reduce ? "auto" : "smooth" });
    await settle();
  }

  // ───────── 말풍선 ─────────
  let typing = 0;
  function show(state, text = "", extra = "") {
    dock.className = "adock on " + state;
    const id = ++typing;
    if (state !== "answer" || reduce) { bubble.innerHTML = text + extra; return; }
    const chars = [...text]; bubble.textContent = "";
    (async () => {
      for (let i = 1; i <= chars.length; i++) { if (id !== typing) return; bubble.textContent = chars.slice(0, i).join(""); await sleep(16); }
      if (extra && id === typing) bubble.insertAdjacentHTML("beforeend", extra);
    })();
  }
  function idle() {
    clearTimeout(idleTimer);
    const away = !heroVisible;
    dock.className = "adock" + (away ? " on idle" : "");
    bubble.innerHTML = T("<kbd>⌥</kbd> 길게 눌러 이 페이지에 물어보기", "Hold <kbd>⌥</kbd> to ask about this page");
  }
  let idleTimer = 0;

  // ───────── 알아듣는 말 → 하는 일 ─────────
  const has = (q, words) => words.some(w => q.includes(w));
  let pending = null;   // 되묻는 중: { yes, no }
  const L = {
    gh: () => first('#navlinks a[href$="/Aide"]') || first('footer a[href$="/Aide"]'),
  };
  const INTENTS = [
    { k: ["영어", "english", "한국어", "korean", "언어", "language", "영문", "한글"], async run() {
        const b = $("#lang"); await press(b);
        return T("한국어로 바꿨어요.", "Switched to English."); } },
    { k: ["깃허브", "깃헙", "github", "소스", "코드", "source", "code", "repo"], async run() {
        const a = L.gh(); await point(a); draw(a);
        pending = { yes: () => { window.open("https://github.com/whrjsgnl03/Aide", "_blank", "noopener"); return T("새 탭에 열었어요.", "Opened it in a new tab."); } };
        return T("코드는 전부 GitHub에 있어요. 페이지를 벗어나니까 먼저 물어볼게요 — 열까요?", "All the code is on GitHub. That leaves this page, so I'm asking first — open it?"); } },
    { k: ["요약", "정리", "summar", "tldr", "한마디"], async run() {
        await go($(".hero"), "start");
        number($(".hero h1"), 1); await sleep(250); number(first(".hero .dl"), 2); await sleep(250); number($(".hero .fine"), 3);
        return T("① ⌥ 누르고 말하면 화면을 보고 대신 해 줘요. ② 무료·오픈소스이고, 쓰던 AI 구독으로 돌아가요. ③ 애플 실리콘 맥이면 설치 2분이에요.",
                 "① Hold ⌥ and talk — it sees your screen and does it for you. ② Free and open source, on the AI subscription you already have. ③ Apple Silicon Mac, two-minute setup."); } },
    { k: ["윈도우", "윈도", "windows", "exe", "pc"], async run() {
        const b = $("#winexe2") || $("#windows"); await go($("#windows"), "start"); if (b) { await point(b); draw(b); }
        return T("윈도우 10/11 베타가 있어요. 이 버튼으로 받아서 실행하면 시작하기 화면이 도와줘요.",
                 "There's a Windows 10/11 beta. Get it with this button — Get started walks you through the rest."); } },
    { k: ["폰", "휴대폰", "핸드폰", "안드로이드", "갤럭시", "apk", "android", "phone", "mobile", "밖에서", "원격", "remote"], async run() {
        if (window.aidePhone) {   // 폰 앱 애니메이션 첫 장면으로
          scrollTo({ top: window.aidePhone.top(0), behavior: reduce ? "auto" : "smooth" }); await settle();
          return T("안드로이드 앱이 있어요. QR 한 번 찍으면 밖에서도 폰으로 집 맥에 시킬 수 있어요. 스크롤하면 어떻게 되는지 보여 줘요.",
                   "There's an Android app. Scan one QR and you can ask your Mac at home from your phone. Scroll to see how it works.");
        }
        const b = $("#apk") || $("#android"); await go($("#android"), "start"); if (b) { await point(b); draw(b); }
        return T("안드로이드 앱은 여기서 받아요. 맥 Aide 설정 › 폰 연결의 QR 을 찍으면 연결돼요.",
                 "Get the Android app here, then scan the QR in Aide › Settings › Phone on your Mac."); } },
    { k: ["다운", "받을", "받아", "받으", "dmg", "download", "getit", "어디서구"], async run() {
        const b = first(".hero .dl") || first(".dl"); await go(b); await point(b); draw(b);
        const soon = b.classList.contains("soon");
        return soon ? T("이 버튼이에요. 아직 첫 버전을 준비 중이라, 지금은 누르면 GitHub에서 출시 알림을 받을 수 있어요.",
                        "It's this button. The first version is still being prepared, so for now it lets you get notified on GitHub.")
                    : T("이 버튼이에요. 받아서 Applications로 끌어 놓으면 설정 도우미가 나머지를 안내해요.",
                        "It's this button. Drag the app to Applications and the setup guide walks you through the rest."); } },
    { k: ["설치", "install", "setup", "시작하", "어떻게써", "어떻게사용", "getstarted"], async run() {
        if (window.aideInstall) {   // 설치 애니메이션이 켜져 있으면 1단계로 데려간다
          scrollTo({ top: window.aideInstall.top(0), behavior: reduce ? "auto" : "smooth" }); await settle();
          return T("네 단계예요. 받기 → Applications로 끌기 → 처음 한 번 “그래도 열기” → 도우미 따라가기. 스크롤하면 하나씩 보여 줘요.",
                   "Four steps: download → drag to Applications → “Open Anyway” once → follow the setup guide. Scroll to see each one.");
        }
        await go($("#install"), "start");
        const steps = [...document.querySelectorAll("#install .steps li")];
        for (const li of steps) await point(li.querySelector("b") || li, 0.5, 0.5);
        draw($("#install .steps"), "box");
        return T("네 단계예요. 받기 → Applications로 끌기 → 처음 한 번 “그래도 열기” → 도우미 따라가기. 여기 표시해 뒀어요.",
                 "Four steps: download → drag to Applications → “Open Anyway” once → follow the setup guide. Marked here."); } },
    { k: ["무료", "공짜", "가격", "얼마", "돈", "요금", "유료", "free", "price", "cost", "pay"], run: () => faq(1,
        T("네, 무료예요(MIT). AI는 이미 내고 있는 구독을 그대로 써요. Gemini·OpenAI 목소리를 고를 때만 API 요금이 따로 들어요.",
          "Yes, it's free (MIT). It uses the AI subscription you already pay for. Only the Gemini/OpenAI voices cost extra API fees.")) },
    { k: ["인텔", "intel"], run: () => faq(4, T("아직은 M1 이상 애플 실리콘 맥에서만 돼요.", "Not yet — Apple Silicon (M1 or later) only.")) },
    { k: ["업데이트", "update"], run: () => faq(5, T("알아서 돼요. 안 쓰고 있을 때 설치하고 다시 켜져요.", "Automatically — it installs while you're not using it and restarts.")) },
    { k: ["그래도열기", "공증", "notar", "openanyway", "막혀"], run: () => faq(2,
        T("개인이 만든 앱이라 아직 Apple 공증 전이에요. 서명은 되어 있고 코드는 전부 공개돼 있어요.",
          "It's made by one person and isn't notarized yet. It is signed, and all the code is public.")) },
    { k: ["시리", "siri", "챗gpt", "chatgpt", "차이", "달라", "다른점", "different", "vs", "비교"], async run() {
        const me = $("#compare .me");
        if (window.aideCompare) { scrollTo({ top: window.aideCompare.top(), behavior: reduce ? "auto" : "smooth" }); await settle(); }
        else await go(me);
        await point(me); draw(me, "box");
        return T("Siri는 정해진 일만, 챗봇은 대화창 안에서만 해요. Aide는 지금 보고 있는 화면에서 직접 누르고 입력해요 — 지금처럼요.",
                 "Siri does set tasks; chatbots stay in their window. Aide clicks and types right in the screen you're looking at — like it's doing now."); } },
    { k: ["루틴", "예약", "알람", "알림", "자동화", "routine", "schedul", "remind"], async run() {
        if (window.aideWorkspace) { scrollTo({ top: window.aideWorkspace.top(0), behavior: reduce ? "auto" : "smooth" }); await settle(); }
        else { const b = $('#wsTabs button[data-tab="auto"]'); const sec = $("#workspace .panel"); if (sec) await go(sec); if (b) await press(b); const f = $("#wsShot"); if (f) draw(f, "box"); }
        return T("자주 시키는 일은 루틴으로 저장해 이름 하나로 실행하고, 알림·작업 예약도 말로 걸 수 있어요.",
                 "Save recurring tasks as named routines, and schedule reminders or daily jobs just by asking."); } },
    { k: ["되돌리", "한일", "기록", "타임라인", "undo", "activit", "history"], async run() {
        if (window.aideWorkspace) { scrollTo({ top: window.aideWorkspace.top(1), behavior: reduce ? "auto" : "smooth" }); await settle(); }
        else { const b = $('#wsTabs button[data-tab="activity"]'); const sec = $("#workspace .panel"); if (sec) await go(sec); if (b) await press(b); const f = $("#wsShot"); if (f) draw(f, "box"); }
        return T("Aide가 대신 누르고 바꾼 내역이 시간순으로 남아요. 여기서 버튼 한 번으로 되돌리기를 부탁할 수 있어요.",
                 "Every action Aide took is logged in order. Click Undo here to have Aide reverse it."); } },
    { k: ["속도", "빠르", "빨라", "마우스", "커서", "접근성", "크롬", "aside", "어사이드", "브라우저", "캐릭터", "cpu", "fast", "speed", "cursor", "mouse", "chrome", "browser"], async run() {
        if (window.aideWorkspace) { scrollTo({ top: window.aideWorkspace.top(2), behavior: reduce ? "auto" : "smooth" }); await settle(); }
        else { const sec = $("#workspace .panel"); if (sec) await go(sec); const grid = $("#workspace .ws-grid"); if (grid) { await point(grid, 0.5, 0.8); draw(grid, "box"); } }
        return T("별도 드라이버 없이 macOS 접근성과 Chrome·Aside 확장이 화면을 바로 읽어 마우스를 안 뺏고 초고속으로 처리해요. 작업 위치는 물방울 색 커서로 살짝 보여 줘요.",
                 "Built-in macOS Accessibility and the Chrome/Aside extension read screens directly for fast background actions without stealing your mouse, showing a subtle droplet cursor where Aide acted."); } },
    { k: ["메인창", "메인화면", "메뉴바숨", "독", "dock", "mainwindow", "menubar"], async run() {
        if (window.aideWorkspace) { scrollTo({ top: window.aideWorkspace.top(3), behavior: reduce ? "auto" : "smooth" }); await settle(); }
        else { const b = $('#wsTabs button[data-tab="settings"]'); const sec = $("#workspace .panel"); if (sec) await go(sec); if (b) await press(b); const f = $("#wsShot"); if (f) draw(f, "box"); }
        return T("⌘O로 메인 창을 열 수 있어요. 설정에서 메뉴바 아이콘을 숨기고 Dock으로만 쓰는 것도 가능해요.",
                 "Press ⌘O to open the main window. You can also hide the menu bar icon in Settings and keep Aide in the Dock."); } },
    { k: ["권한", "안전", "보안", "개인정보", "privacy", "safe", "secur", "permission", "데이터", "data"], async run() {
        const col = $("#need .twocol > div:last-child") || $("#need"); await go(col); await point(col, 0.2, 0.12); draw(col, "box");
        return T("질문과 화면은 내가 고른 AI에만 가요. 서버가 없고, 키는 맥 키체인에만 있어요. 되돌릴 수 없는 일은 먼저 물어봐요.",
                 "Your question and screen go only to the AI you chose. There's no server, keys stay in your Keychain, and it asks before anything irreversible."); } },
    { k: ["필요", "사양", "요구", "어떤맥", "되나", "돼요", "require", "need", "spec", "compatib"], async run() {
        const col = $("#need .twocol > div:first-child") || $("#need"); await go(col); await point(col, 0.2, 0.12); draw(col, "box");
        return T("애플 실리콘 맥(M1 이상), macOS 14 이상, 그리고 Claude·ChatGPT·Google 중 AI 구독 하나면 돼요. 별도 화면 도구 설치는 필요 없어요.",
                 "An Apple Silicon Mac (M1+), macOS 14 or later, and one AI subscription — Claude, ChatGPT or Google. No extra screen driver needed."); } },
    { k: ["도우미", "스크린샷", "wizard", "screenshot", "설정화면"], async run() {
        if (window.aideInstall) { scrollTo({ top: window.aideInstall.top(3), behavior: reduce ? "auto" : "smooth" }); await settle();
          return T("처음 켜면 이 설정 도우미가 떠요. 필수 3단계만 순서대로 누르면 바로 준비가 끝나요.", "This setup guide opens the first time. Finish the 3 required steps and you're ready to go."); }
        const s = $("#shot"); await go(s); await point(s); draw(s, "box");
        return T("처음 켜면 이 설정 도우미가 떠요. 필수 3단계만 순서대로 누르면 바로 준비가 끝나요.", "This setup guide opens the first time. Finish the 3 required steps and you're ready to go."); } },
    { k: ["예시", "데모", "작동", "보여", "demo", "example", "show"], async run() {
        if (window.aideStory) { scrollTo({ top: window.aideStory.top(3) + innerHeight * 0.5, behavior: reduce ? "auto" : "smooth" }); await settle(); }
        else await go($("#story"), "start");
        return T("여기서 메일 답장을 대신 쓰는 장면을 볼 수 있어요. 스크롤하면 다음 장면으로 넘어가요.", "Here's Aide drafting an email reply. Scroll to move through the rest."); } },
    { k: ["뭘할", "무엇을", "할수있", "기능", "뭐해", "뭐야", "뭔데", "whatcan", "whatdoes", "feature", "whatis"], async run() {
        if (window.aideStory) {   // 설명 애니메이션이 켜져 있으면 5번 장면(그려서 알려 주기)으로 데려간다
          scrollTo({ top: window.aideStory.top(4) + innerHeight * 0.36, behavior: reduce ? "auto" : "smooth" }); await settle();
          return T("여섯 가지예요: 어디서든 부르기, 말로 묻기, 화면 같이 보기, 대신 클릭·입력, 화면에 그리기, 쓰던 구독 그대로. 지금 보이는 게 5번 — 동그라미로 알려 주기예요.",
                   "Six things: call it anywhere, ask by voice, it sees your screen, it clicks and types, it draws to explain, and it runs on your subscription. This is number 5 — circling things for you.");
        }
        const chaps = [...document.querySelectorAll("#story .chap")];
        await go(chaps[0], "start");
        const five = chaps[4]?.querySelector("h2"); if (five) { await go(five); await point(five); draw(five); }
        return T("여섯 가지예요: 어디서든 부르기, 말로 묻기, 화면 같이 보기, 대신 클릭·입력, 화면에 그리기, 쓰던 구독 그대로. 지금 이 동그라미가 5번이에요.",
                 "Six things: call it anywhere, ask by voice, it sees your screen, it clicks and types, it draws to explain, and it runs on your subscription. This circle is number 5."); } },
    { k: ["만든", "누가", "개발자", "whomade", "who", "author"], async run() {
        const m = $("footer .maker"); await go(m); await point(m, 0.2); draw(m, "box");
        return T("개인 개발자가 만들었어요. 문의와 버그는 GitHub Issues로 받아요.", "An independent developer made it. Questions and bugs go to GitHub Issues."); } },
    { k: ["맨위", "처음으로", "위로", "top"], async run() { await go($(".hero"), "start"); return T("맨 위로 왔어요.", "Back to the top."); } },
    { k: ["고마", "감사", "thank", "땡큐"], async run() { return T("천만에요.", "You're welcome."); } },
    { k: ["안녕", "하이", "hello", "hey"], async run() { return T("안녕하세요! ⌥ 누른 채 “다운로드 어디야?”처럼 물어보세요.", "Hi! Hold ⌥ and ask something like “Where's the download?”"); } },
  ];
  async function faq(n, answer) {
    const d = document.querySelectorAll("#faq details")[n - 1]; if (!d) return answer;
    await go(d); const s = d.querySelector("summary");
    if (!d.open) await press(s); else await point(s);
    await sleep(120); draw(d, "box");
    return answer;
  }
  const YES = ["응", "네", "예", "어", "열어", "좋아", "그래", "ㅇㅇ", "yes", "yeah", "yep", "sure", "ok", "open"];
  const NO = ["아니", "싫어", "됐어", "취소", "no", "nope", "cancel", "don't"];

  // ───────── 묻기 ─────────
  let run = 0;
  async function ask(raw) {
    const text = (raw || "").trim();
    const id = ++run;
    clearTimeout(idleTimer);
    if (!text) { idle(); return; }
    const q = text.toLowerCase().replace(/[\s?.!,~'"“”‘’]/g, "");
    clearMarks(); cursorFromDock();
    show("think", `<span class="aq">“${text.replace(/</g, "&lt;")}”</span><span class="dots"> ···</span>`);
    await sleep(reduce ? 50 : 420); if (id !== run) return;

    let answer, extra = "";
    if (pending && has(q, YES) && !has(q, NO)) { const p = pending; pending = null; answer = p.yes(); }
    else if (pending && has(q, NO)) { pending = null; answer = T("알겠어요, 안 열게요.", "Okay, I won't."); }
    else {
      pending = null;
      const it = INTENTS.find(i => has(q, i.k));
      if (it) { try { answer = await it.run(); } catch { answer = T("앗, 그건 지금 못 했어요.", "Oops, I couldn't do that one."); } }
      else answer = T("이 체험판은 이 페이지 안에서만 움직여요(진짜 Aide는 맥의 모든 앱에서 해요). 이렇게 물어보세요:",
                      "This web demo only works on this page (the real Aide works in every app on your Mac). Try:");
      if (!it) extra = `<span class="asug">${chips().slice(0, 3).map(c => `<button type="button" data-q="${c}">${c}</button>`).join("")}</span>`;
    }
    if (id !== run) return;
    if (pending) extra = `<span class="asug"><button type="button" data-q="${T("응", "yes")}">${T("열기", "Open")}</button><button type="button" data-q="${T("아니", "no")}">${T("아니요", "No")}</button></span>`;
    setTimeout(() => cursor.classList.remove("on"), 900);
    show("answer", answer, extra);
    idleTimer = setTimeout(() => { if (id === run && !pending) idle(); }, 14000);
  }
  bubble.addEventListener("click", e => { const b = e.target.closest("button[data-q]"); if (b) ask(b.dataset.q); });

  // ───────── 듣기 (⌥ 길게 · 키캡 길게 · 휴대폰은 꾹) ─────────
  const SR = window.SpeechRecognition || window.webkitSpeechRecognition;
  let rec = null, heard = "", holding = false, holdAt = 0, viaKey = false;
  let armT = 0, armed = false;
  function startHold(fromKey) {   // 앱처럼 0.25초 넘게 눌러야 듣기 시작 — 그냥 ⌥ 톡 친 건 마이크도 안 건드린다
    if (holding) return;
    holding = true; viaKey = fromKey; holdAt = performance.now(); heard = ""; armed = false;
    keyBtn.classList.add("down");
    clearTimeout(armT); armT = setTimeout(() => { if (holding) { armed = true; listen(); } }, 250);
  }
  function listen() {
    ++run; clearMarks(); cursor.classList.remove("on");
    keyBtn.classList.add("down"); icon.classList.add("listen");
    show("listen", T("듣고 있어요…", "Listening…"));
    if (!SR) return;
    try {
      rec = new SR(); rec.lang = ko() ? "ko-KR" : "en-US"; rec.interimResults = true; rec.continuous = true;
      rec.onresult = e => { heard = [...e.results].map(r => r[0].transcript).join(""); if (holding) show("listen", `<span class="aq">${heard.replace(/</g, "&lt;")}</span>`); };
      rec.onerror = e => { if (e.error === "not-allowed" || e.error === "service-not-allowed") { rec = null; noMic(T("마이크 권한이 없어요", "No microphone permission")); } };
      rec.onend = () => { if (!holding && rec) { rec = null; finish(); } };
      rec.start();
    } catch { rec = null; }
  }
  function endHold() {
    if (!holding) return;
    holding = false; keyBtn.classList.remove("down"); icon.classList.remove("listen"); clearTimeout(armT);
    if (!armed) { if (!viaKey) { show("answer", T("꾹 누른 채로 말하고 떼세요. 아니면 아래 예시를 눌러도 돼요.", "Press and hold while you talk, then let go. Or tap an example below.")); idleTimer = setTimeout(idle, 6000); } return; }
    if (rec) { try { rec.stop(); } catch { rec = null; finish(); } } else finish();
  }
  function finish() {
    if (heard.trim()) { ask(heard); return; }
    if (!SR) { noMic(T("이 브라우저는 음성 인식이 안 돼요", "This browser can't do speech recognition")); return; }
    idle();   // 실수로 짧게 누름 / 아무 말 없음 → 조용히 닫기 (앱과 같음)
  }
  function noMic(why) {
    holding = false; keyBtn.classList.remove("down"); icon.classList.remove("listen");
    show("answer", why + T(" — 대신 글로 물어보세요.", " — type your question instead."));
    if (heroVisible) input.focus({ preventScroll: true }); else openDockInput();
  }
  function openDockInput() {
    show("answer", "", `<form class="aform"><input placeholder="${T("이 페이지에 대해 물어보세요", "Ask about this page")}" autocomplete="off"><button aria-label="ask">↵</button></form>`);
    setTimeout(() => { const f = bubble.querySelector("form"); if (!f) return; const i = f.querySelector("input"); i.focus();
      f.onsubmit = e => { e.preventDefault(); ask(i.value); }; }, 0);
  }

  const typingInField = () => { const a = document.activeElement; return a && (a.tagName === "INPUT" || a.tagName === "TEXTAREA" || a.isContentEditable); };
  addEventListener("keydown", e => {
    if (e.key === "Alt" && !e.repeat && !e.metaKey && !e.ctrlKey && !e.shiftKey && !typingInField()) { e.preventDefault(); startHold(true); return; }
    if (holding && viaKey && e.key !== "Alt") { holding = false; if (rec) { const r = rec; rec = null; try { r.abort(); } catch {} } keyBtn.classList.remove("down"); icon.classList.remove("listen"); idle(); return; }   // ⌥+다른 키 = 단축키였음
    if (e.key === "Escape") { ++run; pending = null; clearMarks(); cursor.classList.remove("on"); if (holding) { holding = false; if (rec) { const r = rec; rec = null; try { r.abort(); } catch {} } } keyBtn.classList.remove("down"); icon.classList.remove("listen"); idle(); }
  });
  addEventListener("keyup", e => { if (e.key === "Alt" && viaKey) endHold(); });
  addEventListener("blur", () => { if (holding) endHold(); });
  for (const el of [keyBtn, icon]) {
    el.addEventListener("pointerdown", e => { e.preventDefault(); el.setPointerCapture?.(e.pointerId); startHold(false); });
    el.addEventListener("pointerup", () => endHold());
    el.addEventListener("pointercancel", () => endHold());
    el.addEventListener("contextmenu", e => e.preventDefault());
    el.addEventListener("keydown", e => { if (e.key === " " || e.key === "Enter") { e.preventDefault(); if (!holding) startHold(false); } });
    el.addEventListener("keyup", e => { if (e.key === " " || e.key === "Enter") endHold(); });
  }
  form.addEventListener("submit", e => { e.preventDefault(); const v = input.value; input.value = ""; input.blur(); ask(v); });

  // ───────── 예시 칩 ─────────
  const chips = () => ko()
    ? ["다운로드 버튼 어디야?", "설치 어떻게 해?", "정말 무료야?", "Siri랑 뭐가 달라?", "영어로 바꿔 줘", "이 페이지 요약해 줘"]
    : ["Where's the download button?", "How do I install it?", "Is it really free?", "How is it different from Siri?", "Switch to Korean", "Summarize this page"];
  function renderChips() {
    chipsEl.innerHTML = chips().map(c => `<button type="button">${c}</button>`).join("");
    chipsEl.querySelectorAll("button").forEach(b => b.onclick = () => ask(b.textContent));
    input.placeholder = T("또는 직접 입력해 보세요", "Or type your own");
  }

  let heroVisible = true;
  new IntersectionObserver(([en]) => { heroVisible = en.isIntersecting; if (dock.classList.contains("idle") || !dock.classList.contains("on")) idle(); },
    { threshold: 0.15 }).observe($(".stage"));

  window.aideWeb = { relang() { renderChips(); if (!dock.classList.contains("on") || dock.classList.contains("idle")) idle(); }, ask };
  renderChips(); idle();
})();
