// "밖에서는 폰으로" 소개 애니메이션 — 폰 ↔ 중계 서버 ↔ 집에 있는 맥.
// 다섯 장면: ① QR 한 번 찍어 연결 ② 폰에서 시키기 ③ 잠근 채로 건너가기(중계는 못 읽음) ④ 맥이 직접 하기 ⑤ 답·화면·파일이 폰으로.
// 스크롤 = 진행 (다른 설명 애니메이션과 같은 속도·감도). 실험 기능(HTML-in-Canvas) 없이 보통 HTML 이라 모든 브라우저에서 돈다.
// 움직임 줄이기면 아무것도 안 하고 아래 "밖에서는 폰으로 시켜요" 패널만 남는다.
(() => {
  const sec = document.getElementById("phone");
  if (!sec || matchMedia("(prefers-reduced-motion: reduce)").matches) {
    // 애니메이션이 없으면 메뉴의 "폰 앱"은 아래 안내 패널로
    document.querySelectorAll('a[href="#phone"]').forEach((a) => a.setAttribute("href", "#android"));
    return;
  }

  const ko = () => document.documentElement.lang === "ko";
  const T = (k, e) => (ko() ? k : e);
  const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
  const ss = (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };
  const lerp = (a, b, t) => a + (b - a) * t;
  const N = 5, BAND = 2.9;   // 장면 하나 = 화면 높이 2.9배 스크롤 (#install 과 같음)
  const SW = 700, SH = 500;  // 무대 좌표

  // 가짜 QR (모양만): 세 귀퉁이 찾기 무늬 + 정해진 씨앗의 점들
  function qrSVG(seed = 7) {
    const n = 25; let s = seed, out = "";
    const rnd = () => ((s = (Math.imul(s, 1103515245) + 12345) >>> 0) / 4294967296);
    const finder = (x, y) => x < 7 && y < 7 || x > n - 8 && y < 7 || x < 7 && y > n - 8;
    for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) {
      let on;
      if (finder(x, y)) { const fx = x > n - 8 ? x - (n - 7) : x, fy = y > n - 8 ? y - (n - 7) : y;
        on = fx === 0 || fx === 6 || fy === 0 || fy === 6 || (fx >= 2 && fx <= 4 && fy >= 2 && fy <= 4); }
      else if ((x === 7 || y === 7) && (x < 8 && y < 8 || x > n - 9 && y < 8 || x < 8 && y > n - 9)) on = false;
      else on = rnd() > 0.52;
      if (on) out += `<rect x="${x}" y="${y}" width="1.02" height="1.02"/>`;
    }
    return `<svg viewBox="-2 -2 ${n + 4} ${n + 4}" shape-rendering="crispEdges"><rect x="-2" y="-2" width="${n + 4}" height="${n + 4}" fill="#fff"/><g fill="#0b0b12">${out}</g></svg>`;
  }

  const pin = document.createElement("div"); pin.className = "ph-pin";
  pin.innerHTML = `
    <div class="ph-copy" aria-live="off"></div>
    <div class="ph-stagewrap"><div class="ph-stage" role="img">
      <svg class="ph-wire" viewBox="0 0 ${SW} ${SH}" aria-hidden="true">
        <path class="w-a" d="M192 250 C 240 250, 250 96, 300 96"/>
        <path class="w-b" d="M300 96 C 350 96, 360 243, 404 243"/>
        <path class="w-a lit" d="M192 250 C 240 250, 250 96, 300 96"/>
        <path class="w-b lit" d="M300 96 C 350 96, 360 243, 404 243"/>
      </svg>
      <div class="ph-relay"><span class="cloud"></span><b></b><em></em></div>
      <div class="ph-mac">
        <div class="lid"><div class="scr">
          <div class="mc mc-set"></div>
          <div class="mc mc-desk"></div>
          <div class="mc mc-app"></div>
        </div></div>
        <div class="base"></div>
        <span class="tag"></span>
      </div>
      <div class="ph-phone">
        <div class="ph-screen">
          <div class="sb"><span>9:41</span><span class="sig"></span></div>
          <div class="pv pv-cam"></div>
          <div class="pv pv-chat"></div>
          <div class="notif"></div>
        </div>
        <span class="tag"></span>
      </div>
      <div class="ph-pkt"><i></i><span></span></div>
    </div></div>
    <div class="ph-dots"></div>`;
  sec.append(pin);

  const $ = (q) => pin.querySelector(q);
  const copy = $(".ph-copy"), stage = $(".ph-stage"), wrap = $(".ph-stagewrap");
  const relay = $(".ph-relay"), mac = $(".ph-mac"), phone = $(".ph-phone"), pkt = $(".ph-pkt"), dots = $(".ph-dots");
  const pathA = pin.querySelectorAll(".w-a"), pathB = pin.querySelectorAll(".w-b");
  const litA = pathA[1], litB = pathB[1];
  const LA = litA.getTotalLength(), LB = litB.getTotalLength();
  [litA, litB].forEach((p, i) => { const L = i ? LB : LA; p.style.strokeDasharray = `${L} ${L}`; p.style.strokeDashoffset = L; });

  const ASK = () => T("발표 자료 PDF로 만들어서 보내 줘", "Export my slides as a PDF and send it to me");
  const beats = () => [
    { n: "PHONE 01", h: T("QR 한 번이면 연결돼요", "One QR scan and you're paired"),
      p: T("맥 Aide 설정 › 폰 연결의 QR 을 폰 앱으로 찍으면 끝이에요. 계정도 로그인도 없어요.", "Scan the QR in Aide › Settings › Phone on your Mac. No account, no login.") },
    { n: "PHONE 02", h: T("밖에서 폰으로 시켜요", "Ask from anywhere"),
      p: T("말하거나 글로 써요. 일은 집에 있는 맥이 해요.", "Speak or type on your phone. The Mac at home does the work."), ex: `“${ASK()}”` },
    { n: "PHONE 03", h: T("가는 길은 끝까지 잠가요", "Locked the whole way"),
      p: T("맥과 폰만 아는 열쇠로 잠가서 보내요. 가운데 중계 서버는 내용을 볼 수 없어요.", "Messages are sealed with a key only your Mac and phone know. The relay in the middle can't read them.") },
    { n: "PHONE 04", h: T("맥이 직접 해요", "Your Mac does it"),
      p: T("평소 ⌥ 로 시킬 때처럼 Aide 가 맥 화면을 보고 누르고 입력해요.", "Just like when you hold ⌥, Aide looks at the Mac's screen, clicks and types.") },
    { n: "PHONE 05", h: T("답·화면·파일이 폰으로 와요", "Answers, screens and files come back"),
      p: T("끝나면 알림이 와요. 답과 맥 화면 사진, 만든 파일(100MB까지)을 바로 받아요.", "You get a notification when it's done, with the answer, a screenshot and the file it made (up to 100 MB).") },
  ];

  let copies = [], typed = -1, cipherShown = "";
  function fill() {
    const B = beats();
    stage.setAttribute("aria-label", T("폰에서 시키면 암호화된 채로 중계 서버를 지나 집에 있는 맥이 일하고, 결과가 폰으로 돌아오는 모습", "A request from the phone travels encrypted through the relay to the Mac at home, and the result comes back to the phone"));
    copy.innerHTML = B.map((b) => `<div class="beat"><span class="num">${b.n}</span><h2>${b.h}</h2><p>${b.p}</p>${b.ex ? `<p class="ex">${b.ex}</p>` : ""}</div>`).join("");
    copies = [...copy.children];
    dots.innerHTML = B.map(() => "<i></i>").join("");
    relay.querySelector("b").textContent = T("중계 서버", "Relay");
    relay.querySelector("em").textContent = T("내용은 못 봐요", "Can't read it");
    mac.querySelector(".tag").textContent = T("집에 있는 맥", "Mac at home");
    phone.querySelector(".tag").textContent = T("밖에 있는 나", "You, out and about");
    $(".mc-set").innerHTML = `
      <div class="mwin"><div class="mbar"><span class="d"><i></i><i></i><i></i></span><span>Aide</span></div>
        <div class="setb"><div class="qr">${qrSVG()}</div>
          <div class="st"><b>${T("폰 연결", "Phone")}</b><p>${T("안드로이드 Aide 앱에서 찍어 주세요", "Scan with the Aide app on Android")}</p>
            <span class="state"><i></i><em class="wait">${T("폰을 기다리는 중", "Waiting for phone")}</em><em class="ok">${T("폰 연결됨", "Phone connected")}</em></span></div></div></div>`;
    $(".mc-desk").innerHTML = `
      <div class="menubar"><span></span><span class="orb"></span></div>
      <div class="deskmsg"><span class="orb big"></span><p></p></div>`;
    $(".mc-app").innerHTML = `
      <div class="mwin"><div class="mbar"><span class="d"><i></i><i></i><i></i></span><span>${T("발표자료.key", "Slides.key")}</span>
          <span class="menu">${T("파일", "File")}</span></div>
        <div class="appb"><div class="thumbs"><i></i><i></i><i></i></div><div class="slide"><b>${T("1분기 결과", "Q1 results")}</b><span></span><span></span><span class="short"></span></div></div>
        <div class="drop"><span>${T("공유…", "Share…")}</span><span class="pdf">${T("PDF로 내보내기…", "Export to PDF…")}</span><span>${T("인쇄…", "Print…")}</span></div>
        <div class="exp"><span>${T("PDF로 내보내는 중", "Exporting PDF")}</span><div class="bar"><i></i></div></div>
        <div class="said"><span class="orb"></span>${T("PDF로 만들어서 폰으로 보냈어요.", "Made the PDF and sent it to your phone.")}</div></div>
      <span class="acur"></span>`;
    $(".pv-cam").innerHTML = `<div class="vf"><span class="c tl"></span><span class="c tr"></span><span class="c bl"></span><span class="c br"></span>
        <div class="qr">${qrSVG()}</div><span class="scan"></span></div>
      <p class="hint">${T("맥에 뜬 QR 을 비춰 주세요", "Point at the QR on your Mac")}</p>
      <p class="done">✓ ${T("연결됐어요", "Paired")}</p>`;
    $(".pv-chat").innerHTML = `
      <div class="hd"><span class="orb"></span><div><b>Aide</b><em><i></i>${T("맥 연결됨", "Mac connected")}</em></div></div>
      <div class="list">
        <div class="m me"></div>
        <div class="m wait"><i></i><i></i><i></i><span>${T("맥이 하는 중", "Mac is working")}</span></div>
        <div class="m ai">${T("PDF로 만들었어요. 맥 화면도 같이 보낼게요.", "Here's the PDF, plus a look at the Mac's screen.")}</div>
        <div class="m file"><span class="fi">PDF</span><div><b>${T("발표자료.pdf", "Slides.pdf")}</b><em>2.4 MB</em></div></div>
        <div class="m shot"><div class="mini"><i></i><i></i><i></i></div><em>${T("맥 화면", "Mac screen")}</em></div>
      </div>
      <div class="in"><span class="tx"></span><span class="caret"></span><span class="mic"></span></div>`;
    $(".notif").innerHTML = `<span class="orb"></span><div><b>Aide</b><p>${T("작업이 끝났어요", "All done")}</p></div>`;
    typed = -1; cipherShown = "";
  }

  // 진행 (다른 애니메이션과 같은 부드러운 따라가기)
  const top0 = () => sec.getBoundingClientRect().top + scrollY;
  let ps = null, lastT = performance.now();
  function prog() {
    const now = performance.now(), dt = Math.min(0.1, (now - lastT) / 1000); lastT = now;
    const target = (scrollY - top0()) / (BAND * innerHeight);
    if (ps === null || Math.abs(target - ps) > 2) ps = target; else ps += (target - ps) * Math.min(1, dt * 2);
    return ps;
  }

  const set = (el, k, v) => { if (el.style[k] !== v) el.style[k] = v; };
  const show = (el, a, dy = 0) => { set(el, "opacity", String(+a.toFixed(3))); set(el, "transform", dy ? `translateY(${(dy * (1 - a)).toFixed(1)}px)` : ""); };
  const tog = (el, cls, on) => el.classList.toggle(cls, !!on);
  const GLYPH = "0123456789abcdef";
  function cipher(seed, len) { let s = (seed * 2654435761) >>> 0, o = ""; for (let i = 0; i < len; i++) { s = (Math.imul(s, 1103515245) + 12345) >>> 0; o += GLYPH[(s >>> 16) & 15]; if (i % 4 === 3 && i < len - 1) o += "·"; } return o; }
  function placePkt(path, L, f) { const pt = path.getPointAtLength(clamp(f) * L); set(pkt, "left", `${pt.x}px`); set(pkt, "top", `${pt.y}px`); }

  function layout() {
    const small = innerWidth < 860;
    const availW = small ? innerWidth - 24 : Math.min(innerWidth * 0.6, 820);
    const availH = small ? innerHeight * 0.56 : innerHeight * 0.82;
    const k = Math.min(1.25, availW / SW, availH / SH);
    set(stage, "transform", `scale(${k.toFixed(4)})`);
    set(wrap, "width", `${SW * k}px`); set(wrap, "height", `${SH * k}px`);
  }

  function frame() {
    const p = prog();
    const cur = clamp(Math.floor(p), 0, N - 1);
    const vis = ss(-0.5, -0.05, p) * (1 - ss(N - 0.02, N + 0.45, p));
    set(pin, "opacity", vis.toFixed(3));
    // 글: 장면마다 겹쳐 바뀜
    copies.forEach((c, i) => {
      const a = (i === 0 ? 1 : ss(i, i + 0.12, p)) * (i === N - 1 ? 1 : 1 - ss(i + 0.86, i + 0.98, p));   // 앞 글이 다 사라진 뒤 다음 글
      show(c, a, 22); tog(c, "on", a > 0.5);
    });
    [...dots.children].forEach((d, i) => tog(d, "on", i === cur));

    const t = (i) => clamp(p - i);   // 장면 안 진행 0..1
    // ① QR
    const t0 = t(0), paired = p >= 0.62;
    tog(mac, "s-set", p < 1.0); tog(mac, "s-desk", p >= 1.0 && p < 3.0); tog(mac, "s-app", p >= 3.0);
    tog(phone, "s-cam", p < 0.92); tog(phone, "s-chat", p >= 0.92);
    set($(".pv-cam .scan"), "top", `${(8 + 84 * ((t0 * 2.6) % 1)).toFixed(1)}%`);
    tog($(".pv-cam"), "aim", t0 > 0.12); tog($(".pv-cam"), "ok", paired);
    tog($(".mc-set .state"), "ok", paired);
    const wire = ss(0.6, 0.9, p);
    set(litA, "strokeDashoffset", (LA * (1 - wire)).toFixed(1)); set(litB, "strokeDashoffset", (LB * (1 - wire)).toFixed(1));
    tog(relay, "on", wire > 0.5);
    // ② 폰에서 묻기: 한 글자씩
    const q = ASK(), n = Math.round(q.length * ss(1.12, 1.6, p));
    const sent = p >= 1.7;
    if (n !== typed) { typed = n; $(".pv-chat .in .tx").textContent = sent ? "" : q.slice(0, n); }
    if (sent && $(".pv-chat .in .tx").textContent) $(".pv-chat .in .tx").textContent = "";
    const me = $(".pv-chat .m.me"); if (me.textContent !== q) me.textContent = q;
    tog(me, "on", sent); tog($(".pv-chat .in"), "typing", p > 1.08 && !sent);
    // ③ 잠근 채로 건너가기 (폰 → 중계 → 맥), ⑤ 돌아오기 (맥 → 중계 → 폰)
    const go = p >= 1.72 && p < 3.0, back = p >= 4.0 && p < 4.62;
    let pa = 0;
    if (go) {
      const f1 = ss(1.75, 2.35, p), f2 = ss(2.62, 2.92, p);
      if (f2 > 0) placePkt(litB, LB, f2); else placePkt(litA, LA, f1);
      pa = ss(1.72, 1.8, p) * (1 - ss(2.9, 2.98, p));
    } else if (back) {
      const f1 = ss(4.02, 4.26, p), f2 = ss(4.34, 4.58, p);
      if (f2 > 0) placePkt(litA, LA, 1 - f2); else placePkt(litB, LB, 1 - f1);
      pa = ss(4.0, 4.06, p) * (1 - ss(4.54, 4.62, p));
    }
    set(pkt, "opacity", pa.toFixed(3));
    const atRelay = (go && p > 2.3 && p < 2.66) || (back && p > 4.22 && p < 4.38);
    tog(relay, "peek", atRelay); tog(pkt, "big", atRelay);
    const c = cipher(Math.floor(p * 40), 12); if (c !== cipherShown) { cipherShown = c; pkt.querySelector("span").textContent = c; }
    // 맥에 도착: 잠금이 풀리며 글이 보임
    const arrived = ss(2.9, 3.0, p) * (1 - ss(3.0, 3.02, p));
    const desk = $(".mc-desk .deskmsg");
    if (desk.querySelector("p").textContent !== q) desk.querySelector("p").textContent = q;
    tog(desk, "on", p > 2.9); void arrived;
    // 폰: 기다리는 점
    tog($(".pv-chat .m.wait"), "on", p >= 1.8 && p < 4.5);
    // ④ 맥이 직접: 커서 → 파일 메뉴 → PDF로 내보내기 → 막대
    const t3 = t(3), app = $(".mc-app");
    const cur3 = $(".mc-app .acur");
    const cx = lerp(lerp(70, 240, ss(0.08, 0.3, t3)), 205, ss(0.38, 0.52, t3));
    const cy = lerp(lerp(140, 11, ss(0.08, 0.3, t3)), 51, ss(0.38, 0.52, t3));
    set(cur3, "left", `${cx.toFixed(1)}px`); set(cur3, "top", `${cy.toFixed(1)}px`);
    tog(cur3, "on", p >= 3.05 && p < 3.96); tog(cur3, "tap", (t3 > 0.3 && t3 < 0.36) || (t3 > 0.52 && t3 < 0.58));
    tog(app, "menu", t3 > 0.32 && t3 < 0.6); tog(app, "pick", t3 > 0.5 && t3 < 0.6);
    tog(app, "exp", p >= 3.58 && p < 4.0); set($(".mc-app .exp .bar i"), "width", `${Math.round(ss(3.6, 3.92, p) * 100)}%`);
    tog(app, "said", p >= 3.94);
    tog(mac, "busy", p >= 3.0 && p < 3.96);
    // ⑤ 폰: 알림 → 답·파일·화면
    tog($(".notif"), "on", p >= 4.6 && p < 4.86);
    tog($(".pv-chat .m.ai"), "on", p >= 4.66); tog($(".pv-chat .m.file"), "on", p >= 4.72); tog($(".pv-chat .m.shot"), "on", p >= 4.78);
    tog($(".pv-chat .list"), "scrolled", p >= 4.74);
  }

  let near = false, raf = 0;
  const tick = () => { raf = 0; if (!near) return; frame(); raf = requestAnimationFrame(tick); };
  new IntersectionObserver(([e]) => { near = e.isIntersecting; if (near && !raf) { lastT = performance.now(); raf = requestAnimationFrame(tick); } }, { rootMargin: "200px" }).observe(sec);
  addEventListener("resize", layout);
  document.documentElement.classList.add("ph-on");
  sec.style.height = `calc(${N * BAND * 100}vh + 100vh)`;
  fill(); layout(); frame();
  window.aidePhone = { relang() { fill(); frame(); }, top(i) { return top0() + (i + 0.5) * BAND * innerHeight; } };
})();
