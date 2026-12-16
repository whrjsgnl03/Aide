// 음성 창: 말하기 키 동안 마이크 녹음(키를 누르는 순간부터 — 첫 음절 안 잘리게) → WAV 를 메인으로,
// 말로 물은 턴의 답을 말풍선에, 모든 턴의 답을 OS 목소리로 읽는다(설정에서 끌 수 있음).
(() => {
  const $ = id => document.getElementById(id);
  const A = window.aide;
  let info = { lang: 'ko', speak: true, voiceName: '' };
  const T = (ko, en) => (info.lang === 'ko' ? ko : en);

  // ── 녹음 ──
  let rec = null;   // { stream, ctx, node, chunks, peak, startedAt }
  async function startRec() {
    if (rec) return;
    const r = rec = { chunks: [], peak: 0, startedAt: performance.now(), stopped: false };
    try {
      r.stream = await navigator.mediaDevices.getUserMedia({ audio: { channelCount: 1, echoCancellation: true, noiseSuppression: true, autoGainControl: true } });
      if (r.stopped) { r.stream.getTracks().forEach(t => t.stop()); return; }
      r.ctx = new AudioContext({ sampleRate: 16000 });
      const src = r.ctx.createMediaStreamSource(r.stream);
      r.node = r.ctx.createScriptProcessor(2048, 1, 1);
      r.node.onaudioprocess = e => {
        const d = e.inputBuffer.getChannelData(0);
        r.chunks.push(new Float32Array(d));
        let sum = 0, pk = 0;
        for (let i = 0; i < d.length; i++) { sum += d[i] * d[i]; const a = Math.abs(d[i]); if (a > pk) pk = a; }
        if (pk > r.peak) r.peak = pk;
        level(Math.sqrt(sum / d.length));
      };
      src.connect(r.node); r.node.connect(r.ctx.destination);
    } catch (e) {
      r.error = String(e && e.message || e);
    }
  }
  function stopRec() {
    const r = rec; rec = null;
    if (!r) return null;
    r.stopped = true;
    try { r.node && r.node.disconnect(); } catch {}
    r.stream && r.stream.getTracks().forEach(t => t.stop());
    r.ctx && r.ctx.close();
    return r;
  }
  function finishRec() {
    const r = stopRec();
    if (!r) return null;
    if (r.error) return { error: r.error };
    const n = r.chunks.reduce((s, c) => s + c.length, 0), all = new Float32Array(n);
    let o = 0; for (const c of r.chunks) { all.set(c, o); o += c.length; }
    return { wav: window.AideWav.encodeWav(all, 16000), peak: r.peak, seconds: n / 16000 };
  }

  // ── "하이 에이드" 상시 듣기: 말 덩어리만 잘라 메인으로 (받아쓰기·호출어 판단은 메인·aide-core) ──
  let wake = null, awaiting = false, awaitTimer = null, busy = false;
  async function wakeOn() {
    if (wake) return;
    const w = wake = { seg: new window.SpeechSegmenter() };
    try {
      w.stream = await navigator.mediaDevices.getUserMedia({ audio: { channelCount: 1, echoCancellation: true, noiseSuppression: true, autoGainControl: true } });
      if (wake !== w) { w.stream.getTracks().forEach(t => t.stop()); return; }
      w.ctx = new AudioContext({ sampleRate: 16000 });
      const src = w.ctx.createMediaStreamSource(w.stream);
      w.node = w.ctx.createScriptProcessor(2048, 1, 1);
      w.node.onaudioprocess = e => {
        // 말하기 키로 녹음 중·답하는 중·읽는 중엔 안 듣는다 (자기 목소리를 듣지 않게)
        if (rec || busy || speaking || mode === 'transcribing' || mode === 'thinking') { w.seg.reset(); return; }
        const d = new Float32Array(e.inputBuffer.getChannelData(0));
        if (awaiting) { let s = 0; for (const x of d) s += x * x; level(Math.sqrt(s / d.length)); }
        const seg = w.seg.feed(d);
        if (!seg) return;
        const wasAwaiting = awaiting;
        if (awaiting) { awaiting = false; clearTimeout(awaitTimer); mode = 'transcribing'; render(); }
        A.wakeAudio({ wav: window.AideWav.encodeWav(seg.samples, 16000), peak: seg.peak, seconds: seg.seconds, awaiting: wasAwaiting })
          .finally(() => { if (wasAwaiting && mode === 'transcribing') hide(); });
      };
      src.connect(w.node); w.node.connect(w.ctx.destination);
    } catch (e) { console.warn('wake mic', e); wake = null; }
  }
  function wakeOff() {
    const w = wake; wake = null; awaiting = false;
    if (!w) return;
    try { w.node && w.node.disconnect(); } catch {}
    w.stream && w.stream.getTracks().forEach(t => t.stop());
    w.ctx && w.ctx.close();
  }
  function chime() {   // 맥 Tink 대신 짧은 두 음
    try {
      const c = new AudioContext(), g = c.createGain();
      g.connect(c.destination); g.gain.value = 0.0001;
      [[880, 0], [1320, 0.09]].forEach(([f, t]) => {
        const o = c.createOscillator(); o.frequency.value = f; o.connect(g);
        o.start(c.currentTime + t); o.stop(c.currentTime + t + 0.12);
      });
      g.gain.exponentialRampToValueAtTime(0.18, c.currentTime + 0.02);
      g.gain.exponentialRampToValueAtTime(0.0001, c.currentTime + 0.3);
      setTimeout(() => c.close(), 600);
    } catch {}
  }

  // ── 그리기 ──
  let mode = 'idle', voiceId = null, answer = '', phase = null, isError = false, speaking = false;
  const bars = [...document.querySelectorAll('.bars i')];
  function level(v) {
    if (mode !== 'listening') return;
    const h = Math.min(14, 3 + v * 160);
    bars.forEach((b, i) => { b.style.height = Math.max(3, h * (0.55 + 0.45 * Math.sin(performance.now() / 90 + i * 1.3) ** 2)) + 'px'; });
  }
  setInterval(() => {   // 읽는 동안은 소리 크기를 못 재서 부드럽게 흔든다
    if (mode === 'listening' || !speaking) return;
    bars.forEach((b, i) => { b.style.height = (3 + 9 * Math.abs(Math.sin(performance.now() / 160 + i * 0.9))) + 'px'; });
  }, 60);

  const PHASE = { thinking: ['생각하는 중…', 'Thinking…'], looking: ['보는 중…', 'Looking…'], working: ['하는 중…', 'Working…'] };
  function render() {
    const show = mode !== 'idle';
    $('wrap').hidden = !show;
    document.body.className = [mode === 'listening' && 'listening', speaking && 'speaking', (mode === 'thinking' || phase) && 'busy'].filter(Boolean).join(' ');
    const bubble = mode === 'transcribing' || mode === 'thinking' || mode === 'answer' || mode === 'notice';
    $('bubble').hidden = !bubble;
    $('a').className = 'a' + (isError ? ' error' : '');
    if (mode === 'transcribing') $('a').innerHTML = `<span class="phase">${T('받아 적는 중…', 'Transcribing…')}</span>`;
    else if (mode === 'thinking' && !answer) $('a').innerHTML = `<span class="phase">${T(...(PHASE[phase] || PHASE.thinking))}</span>`;
    else $('a').textContent = answer;
    $('closeBtn').setAttribute('aria-label', T('닫기', 'Close'));
    A.voiceShown(show);
  }
  function hide() { mode = 'idle'; voiceId = null; answer = ''; phase = null; isError = false; $('q').textContent = ''; render(); }

  // ── 읽기 (OS 목소리) ──
  let current = null;
  function pickVoice() {
    const vs = speechSynthesis.getVoices();
    return vs.find(v => v.name === info.voiceName) || vs.find(v => v.lang.toLowerCase().startsWith(info.lang)) || null;
  }
  // 내장 목소리(Supertonic, 설정 값 "aide:F1" 등): aide-core 에 문장마다 wav 를 부탁해 순서대로 재생
  function builtin() {
    const m = /^aide:([FM][1-5])$/.exec(info.voiceName || '');
    return m && info.localVoice && info.localVoice.ready ? m[1] : null;
  }
  const lvQueue = []; let lvPlaying = null, lvSeq = 0;
  function speakLocal(text, v) {
    const item = { sid: 'lv' + (++lvSeq), text, file: null, failed: false };
    lvQueue.push(item);
    A.send({ t: 'tts', id: item.sid, text, voice: v, lang: info.lang });
  }
  async function pump() {
    if (lvPlaying) return;
    const it = lvQueue[0];
    if (!it) { speaking = false; render(); return; }
    if (!it.file && !it.failed) return;                               // 아직 만드는 중
    lvQueue.shift();
    const bytes = it.file ? await A.ttsRead(it.file) : null;
    if (!bytes) { osSpeak(it.text, () => pump()); return; }           // 실패한 문장은 OS 목소리로
    const url = URL.createObjectURL(new Blob([bytes], { type: 'audio/wav' }));
    const a = new Audio(url);
    lvPlaying = a; speaking = true; render();
    const next = () => { URL.revokeObjectURL(url); if (lvPlaying === a) { lvPlaying = null; pump(); } };
    a.onended = a.onerror = next;
    a.play().catch(next);
  }
  function osSpeak(text, after) {
    const u = new SpeechSynthesisUtterance(text);
    const v = pickVoice(); if (v) u.voice = v;
    u.lang = v ? v.lang : (info.lang === 'ko' ? 'ko-KR' : 'en-US');
    u.rate = 1.05;
    u.onstart = () => { speaking = true; render(); };
    u.onend = u.onerror = () => { speaking = speechSynthesis.speaking; render(); if (after) after(); };
    speechSynthesis.speak(u);
  }
  function speak(text, id) {
    if (!info.speak || !text) return;
    if (current !== id) { hush(); current = id; }
    const b = builtin();
    if (b) speakLocal(text, b); else osSpeak(text);
  }
  function hush() {
    speechSynthesis.cancel(); current = null; speaking = false;
    lvQueue.length = 0;
    if (lvPlaying) { const a = lvPlaying; lvPlaying = null; a.pause(); }
  }

  // ── 메인에서 오는 말하기 키 신호 ──
  A.onVoice(async v => {
    switch (v.type) {
      case 'arm': startRec(); break;                                   // 키를 누른 순간 (아직 듣기 시작 전)
      case 'listen': hush(); mode = 'listening'; answer = ''; isError = false; $('q').textContent = ''; render(); break;
      case 'cancel': stopRec(); if (mode === 'listening') hide(); break;
      case 'end':
        mode = 'transcribing'; render();
        await new Promise(r => setTimeout(r, 300));                   // 말끝 잘림 방지 (맥 Ack.releaseTail)
        A.voiceAudio(finishRec() || { error: 'no recording' });
        break;
      case 'heard': if (v.wake) chime(); voiceId = v.id; $('q').textContent = v.text; answer = ''; phase = 'thinking'; mode = 'thinking'; render(); break;
      case 'quiet': hide(); break;                                     // 실수로 누른 것 — 조용히 닫음
      case 'notice': answer = v.text; isError = true; mode = 'notice'; render(); setTimeout(() => { if (mode === 'notice') hide(); }, 4000); break;
      case 'esc': hush(); if (awaiting) { awaiting = false; clearTimeout(awaitTimer); hide(); } else if (mode !== 'listening') hide(); break;
      case 'mute': hush(); break;
      case 'wake': v.on ? wakeOn() : wakeOff(); break;
      case 'wakeup':                                                    // 불렀음 → 질문 기다림 (6초 말 없으면 조용히 닫음)
        hush(); chime(); mode = 'listening'; answer = ''; isError = false; $('q').textContent = ''; render();
        awaiting = true; clearTimeout(awaitTimer);
        awaitTimer = setTimeout(() => { if (awaiting) { awaiting = false; if (mode === 'listening') hide(); } }, 6000);
        if (wake) wake.seg.reset();
        break;
    }
  });

  A.onCore(m => {
    if (m.t === 'ask' || m.t === 'turn') busy = true;
    if (m.t === 'done' || m.t === 'error' || m.t === 'busy') busy = false;
    if (m.t === 'speak') return speak(m.text, m.id);
    if (m.t === 'tts') {                                               // 내장 목소리 wav 가 다 됨
      const it = lvQueue.find(x => x.sid === m.id);
      if (it) { if (m.file) it.file = m.file; else it.failed = true; pump(); }
      return;
    }
    if (m.t === 'ask' && m.id !== current) hush();                     // 새 질문이면 읽던 것 멈춤
    if (!voiceId || m.id !== voiceId) return;
    if (m.t === 'status') { phase = m.phase; render(); }
    if (m.t === 'delta') { answer = m.text; mode = 'answer'; render(); }
    if (m.t === 'done') { answer = m.text; phase = null; mode = 'answer'; render(); }   // 끝나도 떠 있음 (맥: × 나 Esc 로 닫음)
    if (m.t === 'error') { answer = m.message; isError = true; phase = null; mode = 'answer'; render(); }
    if (m.t === 'busy') { answer = T('아직 답하는 중이에요.', 'Still answering.'); isError = true; mode = 'notice'; render(); }
  });
  A.onInfo(i => { info = i; if (!info.speak) hush(); });
  A.info().then(i => { info = i; });

  // 투명한 곳은 클릭이 뒤 창으로 가게 — 캐릭터·말풍선 위에서만 마우스를 받는다
  for (const el of [$('bubble'), $('buddy')]) {
    el.addEventListener('mouseenter', () => A.voiceMouse(true));
    el.addEventListener('mouseleave', () => A.voiceMouse(false));
  }
  $('closeBtn').onclick = e => { e.stopPropagation(); hush(); hide(); A.voiceMouse(false); };
  $('bubble').onclick = () => A.openChat();
  $('buddy').onclick = () => { const b = $('buddy'); b.classList.remove('tap'); void b.offsetWidth; b.classList.add('tap'); setTimeout(() => A.openChat(), 120); };
  // 눈이 마우스를 본다 (메인이 보이는 동안만 커서 위치를 보냄 — 창 안 좌표)
  A.onGaze(p => {
    const r = $('buddy').getBoundingClientRect(), cx = r.left + r.width / 2, cy = r.top + r.height / 2;
    const dx = p.x - cx, dy = p.y - cy, d = Math.hypot(dx, dy) || 1, k = Math.min(1, d / 260);
    document.documentElement.style.setProperty('--gx', (dx / d * 3.5 * k).toFixed(2) + 'px');
    document.documentElement.style.setProperty('--gy', (dy / d * 2.5 * k).toFixed(2) + 'px');
  });
  speechSynthesis.getVoices();   // 목소리 목록 미리 불러오기
})();
