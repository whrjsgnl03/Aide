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
  function speak(text, id) {
    if (!info.speak || !text) return;
    if (current !== id) { speechSynthesis.cancel(); current = id; }
    const u = new SpeechSynthesisUtterance(text);
    const v = pickVoice(); if (v) u.voice = v;
    u.lang = v ? v.lang : (info.lang === 'ko' ? 'ko-KR' : 'en-US');
    u.rate = 1.05;
    u.onstart = () => { speaking = true; render(); };
    u.onend = u.onerror = () => { speaking = speechSynthesis.speaking; render(); };
    speechSynthesis.speak(u);
  }
  function hush() { speechSynthesis.cancel(); current = null; speaking = false; }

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
      case 'heard': voiceId = v.id; $('q').textContent = v.text; answer = ''; phase = 'thinking'; mode = 'thinking'; render(); break;
      case 'quiet': hide(); break;                                     // 실수로 누른 것 — 조용히 닫음
      case 'notice': answer = v.text; isError = true; mode = 'notice'; render(); setTimeout(() => { if (mode === 'notice') hide(); }, 4000); break;
      case 'esc': hush(); if (mode !== 'listening') hide(); break;
      case 'mute': hush(); break;
    }
  });

  A.onCore(m => {
    if (m.t === 'speak') return speak(m.text, m.id);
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
  $('buddy').onclick = () => A.openChat();
  speechSynthesis.getVoices();   // 목소리 목록 미리 불러오기
})();
