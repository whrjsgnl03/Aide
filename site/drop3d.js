// Aide 웹사이트 3D: 액체 유리 물방울 + 굴절되는 빛 배경 + 떠다니는 먼지.
// index.html 의 2D 물방울 스크립트가 window.aideDrop(출렁임 세기·마이크 크기·누른 자리)을 넘겨준다.
// WebGL 이 안 되면 아무것도 안 하고, 2D 물방울이 그대로 보인다.
import * as THREE from "three";
import { createStory } from "./story3d.js";

const bridge = window.aideDrop;
const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
const small = matchMedia("(max-width: 860px)").matches;

function start() {
  let renderer;
  try {
    renderer = new THREE.WebGLRenderer({ antialias: true, alpha: false, powerPreference: "high-performance" });
  } catch { return false; }
  if (!renderer.getContext()) return false;
  // 소프트웨어 WebGL(GPU 없음)이면 3D 를 켜지 않는다 → 2D 물방울 + 글 목록 이야기로. 시험용으로 ?force3d 면 켬
  try {
    const gl = renderer.getContext(), ext = gl.getExtension("WEBGL_debug_renderer_info");
    const name = ext ? gl.getParameter(ext.UNMASKED_RENDERER_WEBGL) : "";
    if (/swiftshader|llvmpipe|softpipe|software|basic render/i.test(name) && !/[?&]force3d/.test(location.search)) { renderer.dispose(); return false; }
  } catch {}

  renderer.setPixelRatio(Math.min(devicePixelRatio || 1, small ? 1.5 : 1.75));
  renderer.setSize(innerWidth, innerHeight);
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.05;
  renderer.setClearColor(0x000000, 1);
  const canvas = renderer.domElement;
  canvas.className = "stage3d";
  canvas.setAttribute("aria-hidden", "true");
  document.querySelector(".aurora").after(canvas);

  const scene = new THREE.Scene();
  const camera = new THREE.PerspectiveCamera(35, innerWidth / innerHeight, 0.1, 100);
  camera.position.set(0, 0, 10);

  // ── 반사용 환경: 검은 방 + 색 조명판 (물방울 테두리에 청록·보라·분홍이 비친다)
  const pmrem = new THREE.PMREMGenerator(renderer);
  const env = new THREE.Scene();
  env.add(new THREE.Mesh(new THREE.SphereGeometry(20, 32, 16), new THREE.MeshBasicMaterial({ color: 0x020203, side: THREE.BackSide })));
  const panel = (color, intensity, pos, size) => {
    const m = new THREE.Mesh(new THREE.PlaneGeometry(size[0], size[1]), new THREE.MeshBasicMaterial({ color: new THREE.Color(color).multiplyScalar(intensity), side: THREE.DoubleSide }));
    m.position.set(...pos); m.lookAt(0, 0, 0); env.add(m);
  };
  panel(0xffffff, 3.2, [0, 9, 4], [10, 3]);       // 위 소프트박스 (반사광)
  panel(0x54ccdb, 2.4, [-10, 1, 3], [4, 12]);     // 청록
  panel(0xf585c2, 2.2, [10, -1, 2], [4, 12]);     // 분홍
  panel(0x8f78f5, 2.6, [0, -2, -10], [14, 6]);    // 보라 (뒤)
  panel(0xffffff, 1.2, [6, 5, 8], [2, 2]);        // 작은 반짝임
  scene.environment = pmrem.fromScene(env, 0.035).texture;

  // ── 배경: 천천히 흐르는 색 빛 (불투명 → 물방울이 이걸 굴절시켜 보여 준다)
  const bgU = { uTime: { value: 0 }, uScroll: { value: 0 }, uEnergy: { value: 0 }, uRes: { value: new THREE.Vector2(innerWidth, innerHeight) } };
  const bg = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.ShaderMaterial({
    uniforms: bgU, depthWrite: false, depthTest: false,
    vertexShader: `varying vec2 vUv; void main(){ vUv = uv; gl_Position = vec4(position.xy, 0.9999, 1.0); }`,
    fragmentShader: `
      uniform float uTime, uScroll, uEnergy; uniform vec2 uRes; varying vec2 vUv;
      vec3 blob(vec2 p, vec2 c, float r, vec3 col){ vec2 d = p - c; return col * exp(-dot(d,d) / (r*r)); }
      void main(){
        float A = uRes.x / uRes.y; vec2 p = vec2(vUv.x * A, vUv.y);
        float t = uTime * 0.07, s = uScroll;
        vec3 teal = vec3(.20,.62,.70), vio = vec3(.40,.30,.92), pink = vec3(.86,.34,.62), blue = vec3(.18,.26,.95);
        vec3 c = vec3(0.);
        c += blob(p, vec2(A*(.12 + .10*sin(t*1.3)),      .92 + .08*cos(t*1.1) - s*.55), .48, teal) * .62;
        c += blob(p, vec2(A*(.88 + .08*cos(t*.9)),       .62 + .14*sin(t*1.7) - s*.25), .52, vio)  * .70;
        c += blob(p, vec2(A*(.40 + .22*sin(t*.7 + 2.)),  .02 + .12*cos(t*1.2) + s*.35), .42, pink) * .52;
        c += blob(p, vec2(A*(.62 + .25*cos(t*.5)),       .40 + .20*sin(t*.8)  + s*.10), .26, blue) * .38;
        c *= (.6 + uEnergy * .4) * (.5 + .5 * clamp(A, 0., 1.));   // 세로 화면에선 빛이 너무 넓게 퍼지지 않게
        c = c / (1. + c * .35);
        c += (fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233))) * 43758.5453) - .5) * .018;
        gl_FragColor = vec4(c, 1.);
      }`,
  }));
  bg.frustumCulled = false; bg.renderOrder = -10;
  const bgScene = new THREE.Scene(); bgScene.add(bg);

  // ── 물 합성: 배경(rtBG) + 물 밀도(rtD) → 수면(rtComp). 본 장면은 그 결과를 화면 가득 깔고 그 위에 물방울을 그린다
  //    (물방울은 투과 재질이라 이 바닥 그림 = 배경+물을 굴절시켜 보여 준다)
  const rtOpts = { depthBuffer: false };
  const rtBG = new THREE.WebGLRenderTarget(1, 1, rtOpts), rtComp = new THREE.WebGLRenderTarget(1, 1, rtOpts);
  const rtD = new THREE.WebGLRenderTarget(1, 1, { ...rtOpts, type: THREE.HalfFloatType });
  const ortho = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1);
  const fullVS = `varying vec2 vUv; void main(){ vUv = uv; gl_Position = vec4(position.xy, 0.9999, 1.0); }`;
  const CU = { tBG: { value: rtBG.texture }, tD: { value: rtD.texture }, uTexel: { value: new THREE.Vector2() },
               uAspect: { value: 1 }, uDrop: { value: new THREE.Vector3(0.5, 0.5, 0) }, uDropW: { value: 0 }, uTime: { value: 0 } };
  const compScene = new THREE.Scene();
  compScene.add(new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.ShaderMaterial({
    uniforms: CU, depthTest: false, depthWrite: false, vertexShader: fullVS,
    fragmentShader: `
      uniform sampler2D tBG, tD; uniform vec2 uTexel; uniform float uAspect, uDropW, uTime; uniform vec3 uDrop; varying vec2 vUv;
      float dens(vec2 uv){
        float d = texture2D(tD, uv).r;
        vec2 q = (uv - uDrop.xy) * vec2(uAspect, 1.0);                     // 물방울 둘레도 같은 물 → 물줄기가 물방울에 붙는다
        d += uDropW * 1.4 * exp(-dot(q, q) / (uDrop.z * uDrop.z) * 1.1);
        return d;
      }
      float hgt(vec2 uv){ return smoothstep(0.42, 2.6, dens(uv)); }       // 밀도를 0~1 높이로: 안쪽은 평평, 가장자리만 경사
      void main(){
        vec3 bg = texture2D(tBG, vUv).rgb;
        float d = dens(vUv);
        float m = smoothstep(0.46, 0.52, d);
        if (m < 0.002) { gl_FragColor = vec4(bg, 1.0); return; }
        vec2 e = uTexel * 5.0;
        float gx = hgt(vUv + vec2(e.x, 0.0)) - hgt(vUv - vec2(e.x, 0.0));
        float gy = hgt(vUv + vec2(0.0, e.y)) - hgt(vUv - vec2(0.0, e.y));
        vec3 n = normalize(vec3(-gx * 1.8, -gy * 1.8, 1.0));                 // 가장자리는 가파르고 가운데는 평평 = 물기둥
        vec2 off = n.xy * 0.09;
        vec3 refr = vec3(texture2D(tBG, vUv + off).r, texture2D(tBG, vUv + off * 1.06).g, texture2D(tBG, vUv + off * 1.12).b);
        refr = refr * 0.86 + vec3(0.025, 0.045, 0.07);                         // 맑은 물: 뒤 배경이 휘어 보이고 살짝 어두워짐
        float fres = pow(1.0 - n.z, 2.0);
        vec3 sky = vec3(.75, .9, 1.0);
        vec3 L1 = normalize(vec3(-0.5, 0.65, 0.6)), L2 = normalize(vec3(0.55, -0.4, 0.7));
        vec3 H1 = normalize(L1 + vec3(0.0, 0.0, 1.0)), H2 = normalize(L2 + vec3(0.0, 0.0, 1.0));
        float spec = pow(max(dot(n, H1), 0.0), 50.0) * 1.1 + pow(max(dot(n, H2), 0.0), 30.0) * 0.25;
        float slope = length(n.xy);
        float focus = max(0.0, dot(n.xy / max(slope, 1e-4), -L1.xy)) * smoothstep(0.05, 0.5, slope);   // 빛이 모이는 반대편 가장자리
        vec3 caust = mix(vec3(.45,.85,.95), vec3(.95,.6,.9), vUv.x) * focus * 0.55;
        vec3 col = refr + sky * fres * 0.3 + vec3(spec) + caust;
        float outline = smoothstep(0.46, 0.49, d) * (1.0 - smoothstep(0.49, 0.56, d));   // 물 가장자리의 어두운 선
        col *= 1.0 - outline * 0.45;
        col += sky * smoothstep(0.52, 0.56, d) * (1.0 - smoothstep(0.56, 0.64, d)) * 0.08; // 그 안쪽의 가는 빛
        gl_FragColor = vec4(mix(bg, col, m), 1.0);
      }`,
  })));
  // 본 장면 바닥: 배경+물 그림을 화면 가득 (불투명이어야 물방울 굴절에 들어간다)
  const floorMat = new THREE.ShaderMaterial({ uniforms: { tMap: { value: rtBG.texture } }, depthTest: false, depthWrite: false, vertexShader: fullVS,
    fragmentShader: `uniform sampler2D tMap; varying vec2 vUv; void main(){ gl_FragColor = vec4(texture2D(tMap, vUv).rgb, 1.0); }` });
  const floor = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), floorMat);
  floor.frustumCulled = false; floor.renderOrder = -10;
  scene.add(floor);
  const sizeTargets = () => {
    const pr = renderer.getPixelRatio(), w = Math.round(innerWidth * pr), h = Math.round(innerHeight * pr);
    rtBG.setSize(w, h); rtComp.setSize(w, h); rtD.setSize(Math.round(w / 3), Math.round(h / 3));   // 낮은 해상도 + 선형 보간 = 수면이 매끈해짐
    CU.uTexel.value.set(2 / w, 2 / h); CU.uAspect.value = innerWidth / innerHeight;
  };
  sizeTargets();

  // ── 물방울
  const drop = new THREE.Group();
  scene.add(drop);
  const U = { uTime: { value: 0 }, uAmp: { value: 0.07 }, uLevel: { value: 0 },
              uTaps: { value: Array.from({ length: 6 }, () => new THREE.Vector4(0, 0, 1, -99)) },
              uTapS: { value: new Array(6).fill(0) } };
  const mat = new THREE.MeshPhysicalMaterial({
    color: 0xffffff, metalness: 0, roughness: 0.04,
    transmission: 1, thickness: 0.9, ior: 1.33, dispersion: 0.35,
    attenuationColor: new THREE.Color(0xd2c8ff), attenuationDistance: 9,
    iridescence: 0.8, iridescenceIOR: 1.3, iridescenceThicknessMinimum: 120, iridescenceThicknessMaximum: 480,
    clearcoat: 1, clearcoatRoughness: 0.03, specularIntensity: 1, envMapIntensity: 1.35,
  });
  mat.onBeforeCompile = sh => {
    Object.assign(sh.uniforms, U);
    sh.vertexShader = sh.vertexShader
      .replace("#include <common>", `#include <common>
        uniform float uTime, uAmp, uLevel; uniform vec4 uTaps[6]; uniform float uTapS[6];
        vec4 permute(vec4 x){ return mod(((x*34.0)+1.0)*x, 289.0); }
        vec4 taylorInvSqrt(vec4 r){ return 1.79284291400159 - 0.85373472095314 * r; }
        float snoise(vec3 v){
          const vec2 C = vec2(1.0/6.0, 1.0/3.0); const vec4 D = vec4(0.0, 0.5, 1.0, 2.0);
          vec3 i = floor(v + dot(v, C.yyy)); vec3 x0 = v - i + dot(i, C.xxx);
          vec3 g = step(x0.yzx, x0.xyz); vec3 l = 1.0 - g; vec3 i1 = min(g.xyz, l.zxy); vec3 i2 = max(g.xyz, l.zxy);
          vec3 x1 = x0 - i1 + C.xxx; vec3 x2 = x0 - i2 + 2.0*C.xxx; vec3 x3 = x0 - 1.0 + 3.0*C.xxx;
          i = mod(i, 289.0);
          vec4 p = permute(permute(permute(i.z + vec4(0.0, i1.z, i2.z, 1.0)) + i.y + vec4(0.0, i1.y, i2.y, 1.0)) + i.x + vec4(0.0, i1.x, i2.x, 1.0));
          float n_ = 1.0/7.0; vec3 ns = n_ * D.wyz - D.xzx;
          vec4 j = p - 49.0 * floor(p * ns.z * ns.z); vec4 x_ = floor(j * ns.z); vec4 y_ = floor(j - 7.0 * x_);
          vec4 x = x_ * ns.x + ns.yyyy; vec4 y = y_ * ns.x + ns.yyyy; vec4 h = 1.0 - abs(x) - abs(y);
          vec4 b0 = vec4(x.xy, y.xy); vec4 b1 = vec4(x.zw, y.zw);
          vec4 s0 = floor(b0)*2.0 + 1.0; vec4 s1 = floor(b1)*2.0 + 1.0; vec4 sh = -step(h, vec4(0.0));
          vec4 a0 = b0.xzyw + s0.xzyw*sh.xxyy; vec4 a1 = b1.xzyw + s1.xzyw*sh.zzww;
          vec3 p0 = vec3(a0.xy, h.x); vec3 p1 = vec3(a0.zw, h.y); vec3 p2 = vec3(a1.xy, h.z); vec3 p3 = vec3(a1.zw, h.w);
          vec4 norm = taylorInvSqrt(vec4(dot(p0,p0), dot(p1,p1), dot(p2,p2), dot(p3,p3)));
          p0 *= norm.x; p1 *= norm.y; p2 *= norm.z; p3 *= norm.w;
          vec4 m = max(0.6 - vec4(dot(x0,x0), dot(x1,x1), dot(x2,x2), dot(x3,x3)), 0.0); m = m * m;
          return 42.0 * dot(m*m, vec4(dot(p0,x0), dot(p1,x1), dot(p2,x2), dot(p3,x3)));
        }
        float field(vec3 n){
          float d = snoise(n * 0.9 + vec3(0.0, uTime * 0.22, uTime * 0.15)) * 0.75
                  + snoise(n * 1.8 - vec3(uTime * 0.31)) * 0.22
                  + snoise(n * 3.4 + vec3(uTime * 0.8)) * 0.03 * (1.0 + uLevel * 2.5);
          d *= uAmp;
          for (int i = 0; i < 6; i++) {                         // 누른 자리에서 퍼지는 물결
            float t = uTime - uTaps[i].w;
            if (t < 0.0 || t > 3.5) continue;
            float ang = acos(clamp(dot(n, uTaps[i].xyz), -1.0, 1.0));
            d += uTapS[i] * 0.05 * exp(-t * 1.4) * sin(ang * 5.0 - t * 8.0) * exp(-ang * 0.6);
          }
          return d;
        }
        vec3 displaceP(vec3 p){ vec3 n = normalize(p); return n * (1.0 + field(n)); }`)
      .replace("#include <beginnormal_vertex>", `
        vec3 dp0 = displaceP(position);
        vec3 tng = normalize(cross(normal, abs(normal.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
        vec3 btg = normalize(cross(normal, tng));
        vec3 dp1 = displaceP(normalize(position + tng * 0.02));
        vec3 dp2 = displaceP(normalize(position + btg * 0.02));
        vec3 objectNormal = normalize(cross(dp1 - dp0, dp2 - dp0));
        if (dot(objectNormal, dp0) < 0.0) objectNormal = -objectNormal;
        #ifdef USE_TANGENT
          vec3 objectTangent = tng;
        #endif`)
      .replace("#include <begin_vertex>", `vec3 transformed = dp0;`);
  };
  const body = new THREE.Mesh(new THREE.IcosahedronGeometry(1, small ? 40 : 64), mat);
  drop.add(body);

  // 안에 떠 있는 Aide 로고 (불투명 + alphaTest → 굴절 화면에 들어간다)
  const tex = new THREE.TextureLoader().load("assets/icon-512.png");
  tex.colorSpace = THREE.SRGBColorSpace; tex.anisotropy = 4;
  const logo = new THREE.Mesh(new THREE.PlaneGeometry(0.95, 0.95), new THREE.MeshBasicMaterial({ map: tex, alphaTest: 0.5, toneMapped: false }));
  logo.position.z = -0.05;
  drop.add(logo);

  // ── 떠다니는 빛 먼지
  const N = small ? 500 : 1100;
  const pos = new Float32Array(N * 3), seed = new Float32Array(N), col = new Float32Array(N * 3);
  const palette = [new THREE.Color(0x54ccdb), new THREE.Color(0x8f78f5), new THREE.Color(0xf585c2), new THREE.Color(0xffffff)];
  for (let i = 0; i < N; i++) {
    pos[i * 3] = (Math.random() - 0.5) * 22; pos[i * 3 + 1] = (Math.random() - 0.5) * 14; pos[i * 3 + 2] = (Math.random() - 0.5) * 8 - 1;
    seed[i] = Math.random();
    const c = palette[(Math.random() * palette.length) | 0]; col.set([c.r, c.g, c.b], i * 3);
  }
  const pg = new THREE.BufferGeometry();
  pg.setAttribute("position", new THREE.BufferAttribute(pos, 3));
  pg.setAttribute("seed", new THREE.BufferAttribute(seed, 1));
  pg.setAttribute("color", new THREE.BufferAttribute(col, 3));
  const PU = { uTime: { value: 0 }, uEnergy: { value: 0 }, uPx: { value: renderer.getPixelRatio() } };
  const dust = new THREE.Points(pg, new THREE.ShaderMaterial({
    uniforms: PU, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, vertexColors: true,
    vertexShader: `
      attribute float seed; uniform float uTime, uEnergy, uPx; varying vec3 vC; varying float vA;
      void main(){
        vec3 p = position;
        float sp = 0.15 + seed * 0.25 + uEnergy * 0.8;
        p.y = mod(p.y + uTime * sp + 7.0, 14.0) - 7.0;
        p.x += sin(uTime * 0.3 + seed * 30.0) * 0.4;
        vec4 mv = modelViewMatrix * vec4(p, 1.0);
        gl_Position = projectionMatrix * mv;
        gl_PointSize = (1.2 + seed * 2.6) * uPx * (8.0 / -mv.z);
        vC = color; vA = 0.45 * (0.25 + 0.55 * seed) * (0.6 + 0.5 * sin(uTime * (0.6 + seed) + seed * 40.0)) * (1.0 + uEnergy);
      }`,
    fragmentShader: `
      varying vec3 vC; varying float vA;
      void main(){ float d = length(gl_PointCoord - 0.5); if (d > 0.5) discard; gl_FragColor = vec4(vC, vA * smoothstep(0.5, 0.0, d)); }`,
  }));
  dust.frustumCulled = false;
  scene.add(dust);

  // ── 위치: 첫 화면에선 #drop 자리, 스크롤하면 옆으로 비켜 커진 채 유리판 뒤에 머문다
  const anchor = document.getElementById("drop");
  const worldPerPx = () => 2 * camera.position.z * Math.tan(THREE.MathUtils.degToRad(camera.fov / 2)) / innerHeight;
  const toWorld = (x, y) => { const k = worldPerPx(); return new THREE.Vector3((x - innerWidth / 2) * k, -(y - innerHeight / 2) * k, 0); };
  const cur = { p: new THREE.Vector3(), s: 1, ready: false };
  const mouse = new THREE.Vector2(), mouseS = new THREE.Vector2();
  addEventListener("pointermove", e => { mouse.set(e.clientX / innerWidth * 2 - 1, -(e.clientY / innerHeight * 2 - 1)); });

  addEventListener("resize", () => {
    renderer.setSize(innerWidth, innerHeight);
    camera.aspect = innerWidth / innerHeight; camera.updateProjectionMatrix();
    bgU.uRes.value.set(innerWidth, innerHeight);
    sizeTargets();
  });

  let tapSlot = 0, energy = 0, amp = 0.07, lvl = 0, time = 0, last = performance.now();
  // 움직임 줄이기를 켠 사람에겐 스크롤 이야기를 3D 로 돌리지 않고 글 목록으로 보여 준다
  const story = reduce ? null : createStory({ scene, camera, renderer, small, reduce });
  if (story) document.documentElement.classList.add("story-3d");
  function render(now) {
    const dt = Math.min(0.05, (now - last) / 1000); last = now;
    time += dt * (reduce ? 0.3 : 1);

    // 2D 스크립트가 보낸 상태
    const st = story ? story.update(dt, time, energy) : null;   // 스크롤 이야기: 물방울이 해설자가 된다
    const drive = bridge.drive, level = Math.max(bridge.level, st ? (st.speak + st.absorb * 0.5) * st.w : 0);
    if (st && st.click && st.w > 0.5) bridge.taps.push({ angle: Math.PI * 0.75, strength: 2.2 });
    while (bridge.taps.length) {
      const t = bridge.taps.shift();
      const dir = new THREE.Vector3(Math.cos(t.angle), -Math.sin(t.angle), 0.6).normalize();
      // 물방울이 돌아가 있으니 로컬 방향으로
      dir.applyQuaternion(body.quaternion.clone().invert());
      U.uTaps.value[tapSlot].set(dir.x, dir.y, dir.z, time);
      U.uTapS.value[tapSlot] = Math.min(2.5, t.strength);
      tapSlot = (tapSlot + 1) % 6;
      energy = Math.min(1.2, energy + t.strength * 0.15);
    }
    const listening = drive > 15;
    amp += ((0.045 + drive * 0.0026 + level * 0.035) - amp) * Math.min(1, dt * 4);
    lvl += (level - lvl) * Math.min(1, dt * 10);
    energy += ((listening ? 0.55 + level * 0.5 : 0) - energy) * Math.min(1, dt * 1.5);
    U.uTime.value = time; U.uAmp.value = amp; U.uLevel.value = lvl;
    bgU.uTime.value = time; bgU.uEnergy.value = energy;
    PU.uTime.value = time; PU.uEnergy.value = energy;

    // 자리·크기
    const r = anchor.getBoundingClientRect();
    const vh = innerHeight, sy = scrollY;
    const k = THREE.MathUtils.smoothstep(sy, vh * 0.15, vh * 0.95);
    const heroP = toWorld(r.left + r.width / 2, r.top + r.height / 2);
    const heroS = r.width * 0.33 * worldPerPx();
    const parkP = small ? toWorld(innerWidth * 0.5, vh * 0.55) : toWorld(innerWidth * 0.84, vh * 0.55);
    const parkS = heroS * (small ? 1.2 : 1.3);
    let tp = heroP.lerp(parkP, k), ts = THREE.MathUtils.lerp(heroS, parkS, k);
    if (st && st.w > 0) { tp = tp.lerp(st.pos, st.w); ts = THREE.MathUtils.lerp(ts, st.scale * (1 + st.absorb * 0.35), st.w); }
    ts *= 1 + lvl * 0.08;
    if (!cur.ready) { cur.p.copy(tp); cur.s = ts; cur.ready = true; }
    const f = Math.min(1, dt * (st && st.w > 0.5 ? st.follow : 6));
    cur.p.lerp(tp, f); cur.s += (ts - cur.s) * f;
    drop.position.copy(cur.p); drop.scale.setScalar(cur.s);
    if (story) story.setDrop(cur.p, cur.s, st ? st.w * (1 - st.absorb) : 0);   // 구슬들이 물방울 자리를 알고 반응한다
    const docH = Math.max(1, document.documentElement.scrollHeight - vh);
    bgU.uScroll.value = sy / docH;

    mouseS.lerp(mouse, Math.min(1, dt * 3));
    body.rotation.y = time * 0.12 + mouseS.x * 0.5;
    body.rotation.x = Math.sin(time * 0.2) * 0.15 - mouseS.y * 0.35;
    logo.position.y = Math.sin(time * 1.3) * 0.04;
    logo.rotation.y = mouseS.x * 0.25; logo.rotation.x = -mouseS.y * 0.2;
    camera.position.x = mouseS.x * 0.35; camera.position.y = mouseS.y * 0.25; camera.lookAt(0, 0, 0);
    dust.rotation.y = mouseS.x * 0.08 + sy * 0.00008;

    // 그리기: 배경 → (이야기 중이면) 물 밀도 → 수면 합성 → 물방울
    renderer.setRenderTarget(rtBG); renderer.render(bgScene, camera);
    const water = story && story.active;
    if (water) {
      story.uniforms.uProj.value = rtD.height / (2 * Math.tan(THREE.MathUtils.degToRad(camera.fov / 2)));
      renderer.setRenderTarget(rtD); renderer.setClearColor(0x000000, 0); renderer.clear(); renderer.render(story.waterScene, camera);
      renderer.setClearColor(0x000000, 1);
      const sp = cur.p.clone().project(camera);
      const rUv = cur.s / (2 * camera.position.distanceTo(cur.p) * Math.tan(THREE.MathUtils.degToRad(camera.fov / 2)));
      CU.uDrop.value.set(sp.x * 0.5 + 0.5, sp.y * 0.5 + 0.5, rUv * 0.95);
      CU.uDropW.value = st ? st.w : 0; CU.uTime.value = time;
      renderer.setRenderTarget(rtComp); renderer.render(compScene, ortho);
      floorMat.uniforms.tMap.value = rtComp.texture;
    } else floorMat.uniforms.tMap.value = rtBG.texture;
    renderer.setRenderTarget(null);
    renderer.render(scene, camera);
  }
  renderer.setAnimationLoop(render);
  render(performance.now());   // 첫 장면 바로
  return true;
}

if (bridge && start()) {
  bridge.use3D = true;
  document.documentElement.classList.add("three-on");
}
