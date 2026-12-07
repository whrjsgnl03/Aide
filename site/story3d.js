// 스크롤 이야기: 입자들이 흩어졌다 뭉치며 장면마다 다른 모양이 된다.
// drop3d.js 가 만든 scene/camera 에 붙는다. update() 는 물방울을 얼마나 보여 줄지(0~1)를 돌려준다.
import * as THREE from "three";

const TAU = Math.PI * 2;

// ── 모양 만들기: 2D 캔버스에 흰색으로 그린 뒤 칠해진 점에서 뽑는다
function sampleCanvas(N, draw, w = 256, h = 256, size = 4.2) {
  const c = document.createElement("canvas"); c.width = w; c.height = h;
  const g = c.getContext("2d", { willReadFrequently: true });
  g.fillStyle = "#000"; g.fillRect(0, 0, w, h);
  g.fillStyle = g.strokeStyle = "#fff"; g.lineCap = g.lineJoin = "round";
  draw(g, w, h);
  const d = g.getImageData(0, 0, w, h).data, lit = [];
  for (let i = 0; i < w * h; i++) if (d[i * 4] > 140) lit.push(i);
  const out = new Float32Array(N * 3);
  if (!lit.length) return out;
  for (let i = 0; i < N; i++) {
    const k = lit[(Math.random() * lit.length) | 0], px = k % w + Math.random(), py = (k / w | 0) + Math.random();
    out[i * 3] = (px - w / 2) / h * size;
    out[i * 3 + 1] = -(py - h / 2) / h * size;
    out[i * 3 + 2] = (Math.random() - 0.5) * 0.3;
  }
  return out;
}
function sphere(N, r = 1.55) {
  const out = new Float32Array(N * 3), ga = Math.PI * (3 - Math.sqrt(5));
  for (let i = 0; i < N; i++) {
    const y = 1 - (i + 0.5) / N * 2, rr = Math.sqrt(1 - y * y), th = ga * i, j = 1 + (Math.random() - 0.5) * 0.06;
    out.set([Math.cos(th) * rr * r * j, y * r * j, Math.sin(th) * rr * r * j], i * 3);
  }
  for (let i = N - 1; i > 0; i--) {   // 섞어 둬야 다음 모양으로 갈 때 사방으로 날아간다
    const k = (Math.random() * (i + 1)) | 0;
    for (let a = 0; a < 3; a++) { const t = out[i * 3 + a]; out[i * 3 + a] = out[k * 3 + a]; out[k * 3 + a] = t; }
  }
  return out;
}
const FONT = `-apple-system, BlinkMacSystemFont, "Apple SD Gothic Neo", "Pretendard", sans-serif`;
function rr(g, x, y, w, h, r) { g.beginPath(); g.roundRect(x, y, w, h, r); }

const SHAPES = {
  drop: N => sphere(N),
  option: N => sampleCanvas(N, (g, w, h) => {
    rr(g, 38, 38, 180, 180, 34); g.lineWidth = 9; g.stroke();
    rr(g, 52, 52, 152, 140, 24); g.lineWidth = 3; g.stroke();
    g.font = `700 112px ${FONT}`; g.textAlign = "center"; g.textBaseline = "middle"; g.fillText("⌥", 128, 124);
  }),
  wake: (N, lang) => sampleCanvas(N, (g, w, h) => {
    g.textAlign = "center"; g.textBaseline = "middle";
    g.font = `800 ${lang === "ko" ? 92 : 100}px ${FONT}`; g.fillText(lang === "ko" ? "하이 에이드" : "Hey Aide", w / 2, h / 2 - 6);
    g.lineWidth = 6;
    for (let i = 1; i <= 2; i++) { g.beginPath(); g.arc(w / 2, h / 2 - 6, 150 + i * 26, -0.35, 0.35); g.stroke(); g.beginPath(); g.arc(w / 2, h / 2 - 6, 150 + i * 26, Math.PI - 0.35, Math.PI + 0.35); g.stroke(); }
  }, 640, 256, 2.0),
  voice: N => sampleCanvas(N, g => {
    const hs = [46, 90, 150, 200, 150, 90, 46];
    hs.forEach((v, i) => { rr(g, 30 + i * 30, 128 - v / 2, 16, v, 8); g.fill(); });
  }),
  eye: N => sampleCanvas(N, g => {
    g.lineWidth = 9;
    g.beginPath(); g.moveTo(18, 128); g.quadraticCurveTo(128, 20, 238, 128); g.quadraticCurveTo(128, 236, 18, 128); g.stroke();
    g.beginPath(); g.arc(128, 128, 44, 0, TAU); g.lineWidth = 8; g.stroke();
    g.beginPath(); g.arc(128, 128, 20, 0, TAU); g.fill();
    g.beginPath(); g.arc(142, 114, 7, 0, TAU); g.fillStyle = "#000"; g.fill(); g.fillStyle = "#fff";
  }),
  cursor: N => sampleCanvas(N, g => {
    g.beginPath(); g.moveTo(96, 60); g.lineTo(96, 200); g.lineTo(130, 166); g.lineTo(156, 222); g.lineTo(178, 212); g.lineTo(152, 158); g.lineTo(198, 158); g.closePath(); g.fill();
    g.lineWidth = 5;
    for (const r of [26, 50, 74]) { g.beginPath(); g.arc(96, 60, r, Math.PI * 0.95, Math.PI * 1.95); g.stroke(); }
  }),
  browser: N => sampleCanvas(N, g => {
    g.lineWidth = 7; rr(g, 16, 40, 224, 176, 18); g.stroke();
    g.beginPath(); g.moveTo(16, 80); g.lineTo(240, 80); g.lineWidth = 5; g.stroke();
    for (let i = 0; i < 3; i++) { g.beginPath(); g.arc(36 + i * 16, 60, 5, 0, TAU); g.fill(); }
    rr(g, 96, 52, 128, 16, 8); g.lineWidth = 4; g.stroke();
    [[34, 104, 120], [34, 124, 170], [34, 144, 150], [34, 164, 100]].forEach(([x, y, w]) => { rr(g, x, y, w, 8, 4); g.fill(); });
    rr(g, 166, 100, 56, 44, 8); g.lineWidth = 4; g.stroke();
    rr(g, 34, 184, 80, 18, 9); g.fill();
  }),
  draw: N => sampleCanvas(N, g => {
    g.lineWidth = 8;
    g.beginPath(); g.ellipse(160, 104, 62, 46, -0.2, 0.15, TAU - 0.05); g.stroke();
    g.beginPath(); g.moveTo(36, 222); g.quadraticCurveTo(60, 160, 108, 140); g.stroke();
    g.beginPath(); g.moveTo(108, 140); g.lineTo(84, 138); g.moveTo(108, 140); g.lineTo(96, 160); g.stroke();
    g.beginPath(); g.arc(214, 200, 22, 0, TAU); g.lineWidth = 6; g.stroke();
    g.font = `800 28px ${FONT}`; g.textAlign = "center"; g.textBaseline = "middle"; g.fillText("1", 214, 201);
  }),
  ais: N => sampleCanvas(N, (g, w, h) => {
    g.textAlign = "center"; g.textBaseline = "middle"; g.font = `800 84px ${FONT}`;
    g.fillText("Claude", w / 2, 52); g.fillText("Codex", w / 2, 128); g.fillText("AGY", w / 2, 204);
  }, 400, 256, 3.1),
  tear: N => sampleCanvas(N, g => {
    g.beginPath(); g.moveTo(128, 18);
    g.bezierCurveTo(150, 70, 208, 112, 208, 160); g.arc(128, 160, 80, 0, Math.PI); g.bezierCurveTo(48, 112, 106, 70, 128, 18); g.fill();
    g.globalCompositeOperation = "destination-out";
    g.beginPath(); g.ellipse(98, 150, 12, 26, -0.4, 0, TAU); g.fill();
  }),
};
export const ORDER = ["drop", "option", "eye", "cursor", "draw", "tear"];

export function createStory({ scene, camera, renderer, small, reduce }) {
  const story = document.getElementById("story");
  const chaps = [...document.querySelectorAll("#story .chap")];
  const dots = [...document.querySelectorAll("#story .rail i")];
  if (!story || chaps.length !== ORDER.length) return null;

  const weak = (navigator.hardwareConcurrency || 8) <= 4;   // 저사양이면 구슬을 줄인다
  const N = small || weak ? 4200 : 9000;
  let lang = document.documentElement.lang === "ko" ? "ko" : "en";
  let shapes = ORDER.map(k => SHAPES[k](N, lang));

  // ── 입자 = 작은 유리 구슬. 물방울과 같은 환경을 비추는 같은 재질(광택·무지갯빛)이라 한 세상에 있는 것처럼 보인다.
  //    불투명이라 물방울(투과 재질) 너머로 굴절돼 보인다.
  const bead = new THREE.IcosahedronGeometry(1, small ? 0 : 1);
  const aFrom = new THREE.InstancedBufferAttribute(new Float32Array(shapes[0]), 3);
  const aTo = new THREE.InstancedBufferAttribute(new Float32Array(shapes[1]), 3);
  const seed = new Float32Array(N); for (let i = 0; i < N; i++) seed[i] = Math.random();
  bead.setAttribute("aFrom", aFrom);
  bead.setAttribute("aTo", aTo);
  bead.setAttribute("aSeed", new THREE.InstancedBufferAttribute(seed, 1));

  const U = {
    uMix: { value: 0 }, uTime: { value: 0 }, uAlpha: { value: 0 }, uEnergy: { value: 0 }, uSpin: { value: 0 },
    uMouse: { value: new THREE.Vector3(99, 99, 0) }, uBurst: { value: new THREE.Vector4(0, 0, 0, -99) },
    uOffset: { value: new THREE.Vector3() }, uScale: { value: 1 }, uSize: { value: small ? 0.03 : 0.024 },
    uDrop: { value: new THREE.Vector3(0, 0, 0) }, uDropR: { value: 0.5 }, uHold: { value: 0 },
  };
  const mat = new THREE.MeshPhysicalMaterial({
    color: 0xffffff, metalness: 0.15, roughness: 0.06, clearcoat: 1, clearcoatRoughness: 0.04,
    iridescence: 1, iridescenceIOR: 1.35, iridescenceThicknessMinimum: 160, iridescenceThicknessMaximum: 520,
    envMapIntensity: 2.2, specularIntensity: 1,
  });
  mat.onBeforeCompile = sh => {
    Object.assign(sh.uniforms, U);
    sh.vertexShader = sh.vertexShader
      .replace("#include <common>", `#include <common>
        attribute vec3 aFrom; attribute vec3 aTo; attribute float aSeed;
        uniform float uMix, uTime, uAlpha, uEnergy, uSpin, uScale, uSize, uDropR, uHold;
        uniform vec3 uMouse, uOffset, uDrop; uniform vec4 uBurst;
        varying float vGlow;
        vec3 toWorld(vec3 l){ float c = cos(uSpin), s = sin(uSpin); l.xz = mat2(c, -s, s, c) * l.xz; return (l + uOffset) * uScale; }`)
      .replace("#include <begin_vertex>", `
        float m = uMix, e = m * m * (3.0 - 2.0 * m);
        float lag = clamp(e * 1.3 - aSeed * 0.3, 0.0, 1.0);
        vec3 n = vec3(sin(aSeed * 91.0 + uTime * 0.7), cos(aSeed * 53.0 + uTime * 0.6), sin(aSeed * 27.0 + uTime * 0.5));
        vec3 A = toWorld(aFrom), B = toWorld(aTo);
        // 모양이 바뀔 땐 물방울로 빨려 들어갔다가 거기서 뿜어져 나와 새 모양이 된다
        vec3 ctrl = uDrop + n * uDropR * 2.2;
        float u = 1.0 - lag;
        vec3 c = u * u * A + 2.0 * u * lag * ctrl + lag * lag * B;
        float fly = sin(3.14159 * lag);
        c += n * (0.012 + uEnergy * 0.06) * uScale;                       // 잔잔한 떨림
        // 물방울이 내려앉은 자리: 표면장력처럼 밀려나 둘러싸고, 물결이 퍼진다
        vec2 dd = c.xy - uDrop.xy; float dist = length(dd), R = uDropR * 1.12;
        c.xy += dd / max(dist, 1e-3) * smoothstep(R * 2.4, 0.0, dist) * R * 0.85 * uHold;
        c.z += sin(dist * 10.0 - uTime * 4.0) * 0.06 * exp(-max(dist - R, 0.0) * 1.6) * uHold;
        // 마우스가 밀어냄, 누르면 터짐
        vec2 md = c.xy - uMouse.xy; float ml = length(md);
        c.xy += md / max(ml, 1e-3) * smoothstep(1.2, 0.0, ml) * 0.7;
        float bt = uTime - uBurst.w;
        if (bt > 0.0 && bt < 3.0) { vec3 bd = c - uBurst.xyz; float bl = length(bd);
          c += bd / max(bl, 1e-3) * exp(-bt * 1.8) * 2.4 * smoothstep(3.5, 0.0, bl) * (0.4 + aSeed); }
        float size = uSize * uScale * (0.55 + aSeed * 0.9) * uAlpha * (1.0 - 0.55 * fly);   // 물방울을 지날 땐 작아짐
        vGlow = smoothstep(R * 3.2, R * 0.8, length(c - uDrop)) * (0.6 + fly);
        vec3 transformed = position * size + c;`)
      .replace("#include <beginnormal_vertex>", `#include <beginnormal_vertex>`);
    sh.fragmentShader = sh.fragmentShader
      .replace("#include <common>", `#include <common>
        varying float vGlow;`)
      .replace("#include <emissivemap_fragment>", `#include <emissivemap_fragment>
        totalEmissiveRadiance += vec3(0.55, 0.47, 0.98) * vGlow * 0.55;   // 물방울 가까이는 빛을 받아 밝아짐`);
  };
  const pts = new THREE.InstancedMesh(bead, mat, N);
  const tint = [new THREE.Color(0x9fe6ee), new THREE.Color(0xbdb0ff), new THREE.Color(0xffc2e2), new THREE.Color(0xffffff)];
  for (let i = 0; i < N; i++) pts.setColorAt(i, tint[(Math.random() * tint.length) | 0]);
  pts.frustumCulled = false;
  scene.add(pts);

  // 마우스 → z=0 평면 위 좌표
  const ray = new THREE.Raycaster(), plane = new THREE.Plane(new THREE.Vector3(0, 0, 1), 0), ndc = new THREE.Vector2(), hit = new THREE.Vector3();
  const toPlane = (x, y) => { ndc.set(x / innerWidth * 2 - 1, -(y / innerHeight * 2 - 1)); ray.setFromCamera(ndc, camera); return ray.ray.intersectPlane(plane, hit) ? hit.clone() : null; };
  let mouseTarget = new THREE.Vector3(99, 99, 0);
  addEventListener("pointermove", e => { const p = toPlane(e.clientX, e.clientY); if (p) mouseTarget = p; });
  addEventListener("pointerleave", () => mouseTarget.set(99, 99, 0));
  let time = 0, pendingBurst = null;
  story.addEventListener("pointerdown", e => { const p = toPlane(e.clientX, e.clientY); if (p) pendingBurst = p; });

  let seg = 0, active = -1, pSmooth = 0;
  function setSegment(k) {
    if (k === seg) return;
    seg = k;
    aFrom.array.set(shapes[k]); aTo.array.set(shapes[k + 1]);
    aFrom.needsUpdate = aTo.needsUpdate = true;
  }
  function relang(l) {
    if (l === lang) return;
    lang = l; const w = ORDER.indexOf("wake"); if (w >= 0) shapes[w] = SHAPES.wake(N, lang);
    const s = seg; seg = -1; setSegment(s);
  }

  // ── 물방울 해설: 자막처럼 한 글자씩 + (켜면) 소리로 읽기. 그동안 물방울이 말하듯 출렁인다
  let typing = false, typeTimer = 0, voiceOn = false, talking = false;
  const voiceBtn = document.getElementById("voiceBtn");
  const synth = window.speechSynthesis;
  if (voiceBtn) {
    if (!synth) voiceBtn.hidden = true;
    voiceBtn.addEventListener("click", () => {
      voiceOn = !voiceOn; voiceBtn.classList.toggle("on", voiceOn);
      if (voiceOn && active >= 0) say(active); else synth?.cancel();
    });
  }
  function say(i) {
    if (!voiceOn || !synth) return;
    const c = chaps[i]; synth.cancel();
    const u = new SpeechSynthesisUtterance(c.querySelector("h2").textContent + ". " + c.querySelector("p").textContent.replace("↓", ""));
    u.lang = lang === "ko" ? "ko-KR" : "en-US";
    const v = synth.getVoices().find(v => v.lang.replace("_", "-").startsWith(lang === "ko" ? "ko" : "en"));
    if (v) u.voice = v;
    u.rate = 1.05;
    u.onstart = () => talking = true; u.onend = u.onerror = () => talking = false;
    synth.speak(u);
  }
  function narrate(i) {
    clearInterval(typeTimer);
    const p = chaps[i].querySelector("p"), text = p.textContent;
    p.textContent = "";
    const spans = [...text].map(ch => { const e = document.createElement("span"); e.className = "ch"; e.textContent = ch; p.append(e); return e; });
    let n = 0; typing = true;
    typeTimer = setInterval(() => {
      for (let j = 0; j < 2 && n < spans.length; j++) spans[n++].classList.add("v");
      if (n >= spans.length) { clearInterval(typeTimer); typing = false; }
    }, 45);
    say(i);
  }

  // ── 장면마다 물방울이 있을 자리 (모양 좌표, 반지름). null = 설명 글 옆에서 해설
  const SC = small ? 0.72 : 1;
  let clickAt = 0;
  const pose = (i, t) => {
    switch (ORDER[i]) {
      case "drop":    return { a: [0, 0], s: 1.0 };                                          // 입자 구름 한가운데
      case "option":  return { a: [1.5, 1.35 + Math.abs(Math.sin(t * 2.2)) * 0.15], s: 0.42 }; // 키 옆에서 콩콩
      case "wake":    return { a: null, s: 0.5 };
      case "voice":   return { a: [-2.05, 0], s: 0.55, loud: true };                         // 자기 목소리 막대 옆
      case "eye":     return { a: [Math.sin(t * 0.8) * 0.12, Math.cos(t * 0.55) * 0.07], s: 0.34 }; // 눈동자가 됨
      case "cursor":  return { a: [-0.525, 1.115], s: 0.3, click: true };                    // 커서 끝에서 클릭
      case "browser": { const q = t * 0.45, line = Math.floor(q) % 4, f = q - Math.floor(q);  // 글줄을 따라 읽음
                        return { a: [-1.45 + f * 1.85, [0.39, 0.07, -0.26, -0.59][line] + 0.16], s: 0.2 }; }
      case "draw":    return { a: [0.525 + Math.cos(t * 1.4) * 1.05, 0.39 + Math.sin(t * 1.4) * 0.78], s: 0.22 }; // 동그라미를 그림
      case "ais":     { const j = Math.floor(t / 1.6) % 3;                                    // AI 사이를 옮겨 다님
                        return { a: [-2.05, [0.92, 0, -0.92][j]], s: 0.36 }; }
      case "tear":    return { a: [0, -0.5], s: 1.02 };                                      // 물방울 모양을 채움
    }
    return { a: null, s: 0.5 };
  };
  const out = { w: 0, pos: new THREE.Vector3(), scale: 1, speak: 0, click: false, follow: 3 };
  const toWorldPx = (x, y) => toPlane(x, y) || new THREE.Vector3();

  const setDrop = (pos, r, hold) => { U.uDrop.value.copy(pos); U.uDropR.value = r; U.uHold.value = hold; };
  return {
    setDrop,
    update(dt, t, energy) {
      time = t; U.uTime.value = t;
      relang(document.documentElement.lang === "ko" ? "ko" : "en");
      const vh = innerHeight, r = story.getBoundingClientRect();
      const span = Math.max(1, r.height - vh);
      const pTarget = THREE.MathUtils.clamp(-r.top / span, 0, 1) * (ORDER.length - 1);
      pSmooth += (pTarget - pSmooth) * Math.min(1, dt * 2.2);       // 휙 내려도 천천히 따라감
      if (Math.abs(pTarget - pSmooth) > 3) pSmooth = pTarget - Math.sign(pTarget - pSmooth) * 3;
      const p = pSmooth;
      const k = Math.min(ORDER.length - 2, Math.floor(p)), f = p - k;
      setSegment(k);
      const mix = THREE.MathUtils.smoothstep(f, 0.4, 0.8);
      U.uMix.value = mix;
      const now = Math.round(k + mix);
      const enter = THREE.MathUtils.clamp(1 - r.top / vh, 0, 1);
      const exit = THREE.MathUtils.clamp((vh - r.bottom) / (vh * 0.7), 0, 1);
      const alpha = THREE.MathUtils.smoothstep(enter, 0.25, 0.85) * (1 - exit);
      if (now !== active) {
        active = now;
        chaps.forEach((c, i) => c.classList.toggle("on", i === now));
        dots.forEach((d, i) => d.classList.toggle("on", i === now));
        if (alpha > 0.3) narrate(now);
      }
      U.uAlpha.value = alpha;
      U.uEnergy.value = energy + (typing || talking ? 0.12 : 0);
      const off = new THREE.Vector3(small ? 0 : 1.75, small ? 0.9 : 0, 0);
      U.uOffset.value.copy(off);
      U.uScale.value = SC;
      U.uSpin.value = reduce ? 0 : Math.sin(t * 0.25) * 0.25;
      U.uMouse.value.lerp(mouseTarget, Math.min(1, dt * 8));
      if (pendingBurst) { U.uBurst.value.set(pendingBurst.x, pendingBurst.y, 0, t); pendingBurst = null; }
      pts.visible = alpha > 0.001;

      // 물방울 자리
      const ps = pose(now, t);
      if (ps.a) {
        const sp = U.uSpin.value, x = ps.a[0], y = ps.a[1];
        out.pos.set((x * Math.cos(sp) + off.x) * SC, (y + off.y) * SC, x * Math.sin(sp) * SC + 0.4);
      } else {
        const h = chaps[now].querySelector("h2").getBoundingClientRect();
        out.pos.copy(small ? toWorldPx(innerWidth / 2, h.top - 70) : toWorldPx(h.left + 40, h.top - 96));
      }
      out.scale = ps.s * SC;
      out.follow = ORDER[now] === "browser" || ORDER[now] === "draw" ? 9 : 3;
      out.w = THREE.MathUtils.smoothstep(enter, 0.1, 0.6) * (1 - exit);
      const chatter = 0.35 + 0.65 * Math.abs(Math.sin(t * 17) * Math.sin(t * 6.3 + 1));
      out.speak = (typing || talking) ? chatter * (ps.loud ? 1 : 0.7) : (ps.loud ? 0.25 : 0);
      out.absorb = Math.sin(Math.PI * mix);       // 구슬을 빨아들였다 뿜는 동안 물방울이 부푼다
      out.click = false;
      if (ps.click && t - clickAt > 1.4) { clickAt = t; out.click = true; }
      return out;
    },
  };
}
