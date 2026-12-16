// 메인 창: 대화 · 루틴·예약 · 한 일 · 설정. 대화 상태는 state.js(시험됨), 목록·설정은 aide-core 가 보내는 그대로 그린다.
(() => {
  const $ = id => document.getElementById(id);
  const S = window.AideState;
  const A = window.aide;
  let state = S.initial(), info = { lang: 'ko', providers: [], hotkey: 'Alt+Space' };
  let rooms = { rooms: [], current: null }, lists = { routines: [], schedules: [], actions: [] }, config = null;
  const T = (ko, en) => (info.lang === 'ko' ? ko : en);
  const esc = t => String(t ?? '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  const PHASE = { thinking: ['생각하는 중', 'Thinking'], looking: ['보는 중', 'Looking'], working: ['하는 중', 'Working'] };
  const TITLES = { claude: 'Claude', codex: 'Codex', agy: 'Antigravity' };
  const BLURB = { claude: ['Anthropic', 'Anthropic'], codex: ['OpenAI', 'OpenAI'], agy: ['Google Gemini', 'Google Gemini'] };

  const WORDS = {
    routines: ['루틴', 'Routines'], routinesSub: ['이름 하나로 자주 시키는 일. 대화에서 "아침 정리 해 줘"라고만 해도 돼요.', 'Name a task you repeat. Then just say "run morning cleanup".'],
    schedules: ['예약', 'Schedules'], schedulesSub: ['정한 시각에 알려 주거나 대신 해요. Aide 가 켜져 있을 때만 돌아요.', 'Remind you or do something at a set time. Runs while Aide is open.'],
    activity: ['한 일', 'Activity'], activitySub: ['AI 가 컴퓨터에서 바꾼 것. 되돌리기는 AI 에게 할 수 있는 만큼 되돌려 달라고 부탁해요.', 'What the AI changed on this computer. Undo asks the AI to reverse it as far as it can.'],
    save: ['저장', 'Save'], add: ['예약', 'Add'], model: ['모델', 'Model'], effort: ['생각 수준', 'Thinking'],
    tools: ['내 다른 도구도 쓰기', 'Use my other tools'], toolsSub: ['끄면 Aide 도구만 써서 더 빨라요', 'Off = only Aide tools, faster'],
    path: ['프로그램 경로', 'Program path'], apply: ['적용', 'Apply'], calling: ['부르는 법', 'Calling Aide'],
    hotkey: ['빠른 대화 단축키', 'Quick chat hotkey'],
    holdKey: ['길게 눌러 말하기', 'Hold to talk'], holdKeySub: ['0.4초 누른 채 말하고 떼기', 'Hold 0.4s, speak, release'],
    wake: ['"하이 에이드"로 부르기', 'Call with "Hey Aide"'], wakeSub: ['켜 두면 마이크를 계속 듣다가 "하이 에이드"라고 부르면 답해요. 받아쓰기는 이 컴퓨터 안에서만 해요.', 'While on, the mic keeps listening and answers when you say "Hey Aide". Speech is transcribed on this computer only.'],
    setupTitle: ['Aide 시작하기', 'Get started with Aide'], setupLead: ['세 가지만 하면 돼요. 하나씩 확인되면 번호가 ✓ 로 바뀌어요.', 'Three quick steps. Each number turns into ✓ when it is ready.'],
    stepAI: ['AI 하나 연결하기', 'Connect one AI'], stepAISub: ['Aide 는 이 컴퓨터에 깔린 AI 프로그램을 내 구독으로 써요 (API 키 필요 없음). 셋 중 하나면 돼요: 설치 → 로그인 → 다시 확인.', 'Aide uses an AI program on this computer with your own subscription (no API key). Any one of the three: Install → Log in → Check again.'],
    recheck: ['다시 확인', 'Check again'], install: ['설치', 'Install'], loginBtn: ['로그인', 'Log in'],
    stepVoice: ['말로 부르기', 'Talk to Aide'], micTest: ['마이크 시험', 'Test microphone'],
    stepWake: ['"하이 에이드"로 부르기', 'Call with "Hey Aide"'], optional: ['선택', 'optional'],
    setupDone: ['다 됐어요', 'Done'],
    phone: ['폰 연결', 'Phone'], phoneSub: ['밖에서 안드로이드 폰으로 이 PC 의 Aide 에 시키기. 내용은 끝까지 암호화돼서 중계 서버도 못 봐요.', 'Use this PC\'s Aide from your Android phone while you\'re out. End-to-end encrypted — the relay can\'t read it.'],
    phoneNew: ['폰 연결하기', 'Connect phone'], phoneAgain: ['새로 연결하기', 'Pair again'], phoneQr: ['QR 보기', 'Show QR'], phoneHide: ['QR 숨기기', 'Hide QR'], phoneUnpair: ['연결 끊기', 'Unpair'],
    phoneApk: ['폰 앱은 aide-mauve.vercel.app 의 "폰 앱"에서 받아요. 앱에서 QR 을 찍으면 끝.', 'Get the phone app at aide-mauve.vercel.app (Phone app), then scan the QR.'],
    stepExt: ['브라우저 확장', 'Browser extension'], stepExtSub: ['Chrome·Edge 에서 웹페이지를 훨씬 빠르게 다뤄요 (마우스 안 움직임). 한 번만: 확장 페이지 열기 → 오른쪽 위 개발자 모드 켜기 → "압축해제된 확장 프로그램 로드" → 확장 폴더 고르기.', 'Much faster web pages in Chrome/Edge (no mouse). Once: open the extensions page → turn on Developer mode → "Load unpacked" → pick the extension folder.'],
    extFolder: ['확장 폴더 열기', 'Open extension folder'],
    voice: ['목소리', 'Voice'], speak: ['답 읽어 주기', 'Read answers aloud'], voiceName: ['목소리 고르기', 'Voice'], lv: ['내장 목소리 받기', 'Built-in voice'], try: ['들어 보기', 'Preview'], login: ['컴퓨터 켤 때 실행', 'Start at login'], lang: ['언어', 'Language'],
  };

  // ── 화면 이동 ──
  const SECS = ['chat', 'auto', 'activity', 'settings', 'start'];
  function go(sec) {
    if (!SECS.includes(sec)) sec = 'chat';
    for (const s of SECS) $('sec-' + s).classList.toggle('on', s === sec);
    for (const b of $('nav').children) b.classList.toggle('on', b.dataset.sec === sec);
    if (sec === 'chat') $('input').focus();
    if (sec === 'auto' || sec === 'activity') A.send({ t: 'lists' });
    if (sec === 'settings' || sec === 'start') A.send({ t: 'config' });
  }
  $('nav').onclick = e => { const b = e.target.closest('button'); if (b) go(b.dataset.sec); };

  // ── 글자 ──
  function words() {
    document.documentElement.lang = info.lang;
    const nav = { chat: ['대화', 'Chat'], auto: ['루틴·예약', 'Routines'], activity: ['한 일', 'Activity'], settings: ['설정', 'Settings'], start: ['시작하기', 'Get started'] };
    for (const b of $('nav').children) b.textContent = T(...nav[b.dataset.sec]);
    for (const el of document.querySelectorAll('[data-t]')) el.textContent = T(...WORDS[el.dataset.t]);
    $('newRoom').textContent = T('+ 새 대화', '+ New chat');
    $('input').placeholder = T('무엇이든 물어보세요 · Enter 보내기', 'Ask anything · Enter to send');
    $('rName').placeholder = T('이름 (예: 아침 정리)', 'Name (e.g. morning cleanup)');
    $('rRequest').placeholder = T('시킬 일을 자세히', 'What to do, in detail');
    $('sText').placeholder = T('알릴 말 / 시킬 일', 'Reminder text / task');
    const kinds = $('sKind').options; kinds[0].text = T('알림', 'Remind'); kinds[1].text = T('대신 하기', 'Do task');
    const reps = $('sRepeat').options;
    [['한 번', 'Once'], ['매일', 'Every day'], ['평일', 'Weekdays'], ['매주', 'Weekly']].forEach((w, i) => { reps[i].text = T(...w); });
    $('lang').options[0].text = T('시스템 따르기', 'Follow system');
    $('hotkeyHint').textContent = T(`빠른 대화 ${info.hotkey}`, `Quick chat ${info.hotkey}`);
    $('aiName').textContent = TITLES[info.provider] || '';
    const KEYNAME = { Alt: ['왼쪽 Alt', 'Left Alt'], RightCtrl: ['오른쪽 Ctrl', 'Right Ctrl'], RightShift: ['오른쪽 Shift', 'Right Shift'], LeftCtrl: ['왼쪽 Ctrl', 'Left Ctrl'] };
    $('holdKey').innerHTML = (info.holdKeys || []).map(k => `<option value="${k}">${T(...(KEYNAME[k] || [k, k]))}</option>`).join('');
    $('holdKey').value = info.holdKey; $('speak').checked = !!info.speak; $('wake').checked = !!info.wake; $('wake').disabled = !info.voiceAvailable;
    voices(); renderLocalVoice();
    $('voiceNote').hidden = info.voiceAvailable !== false || info.platform !== 'win32';
    $('voiceNote').textContent = T('말하기 재료(받아쓰기)가 없어요. 글로 묻기와 답 읽기만 돼요.', 'Speech files are missing — typing and reading aloud still work.');
    $('hotkey').value = info.hotkey; $('openAtLogin').checked = !!info.openAtLogin; $('lang').value = info.langSetting || 'auto';
    $('ver').textContent = `Aide ${info.version || ''} · ${info.platform === 'win32' ? 'Windows' : info.platform || ''}`;
    renderAll();
  }

  // ── 대화 ──
  function renderChat() {
    const log = $('log');
    const atBottom = log.scrollHeight - log.scrollTop - log.clientHeight < 40;
    if (!state.messages.length) {
      log.innerHTML = `<div class="empty"><b>${T('무엇을 도와드릴까요?', 'What can I do for you?')}</b>${
        T('질문하거나 일을 맡겨 보세요. 대화는 이 컴퓨터에 저장돼요.', 'Ask a question or hand off a task. Chats stay on this computer.')}</div>`;
    } else {
      log.innerHTML = state.messages.map(m => {
        if (m.role === 'remind') return `<div class="msg remind">⏰ ${esc(m.text)}${m.late ? T(' (늦은 알림)', ' (late)') : ''}</div>`;
        if (m.role === 'assistant' && !m.text && m.phase) {
          const p = PHASE[m.phase] || PHASE.working;
          return `<div class="msg assistant"><span class="phase"><span class="dots"><i></i><i></i><i></i></span>${T(p[0], p[1])}</span></div>`;
        }
        return `<div class="msg ${m.role}">${S.renderText(m.text)}${m.note ? `<div class="note">${S.renderText(m.note)}</div>` : ''}</div>`;
      }).join('');
    }
    if (atBottom || state.busyId) log.scrollTop = log.scrollHeight;
    const busy = !!state.busyId;
    $('sendBtn').classList.toggle('stop', busy);
    $('sendBtn').setAttribute('aria-label', busy ? T('멈추기', 'Stop') : T('보내기', 'Send'));
    $('sendBtn').disabled = !busy && !$('input').value.trim();
    $('buddy').classList.toggle('busy', busy);
    $('status').textContent = busy ? T('일하는 중', 'Working') : T('기다리는 중', 'Ready');
    const n = state.notice === 'busy' ? T('아직 답하는 중이에요. 멈춘 뒤 다시 보내 주세요.', 'Still answering. Stop it first, then send again.') : state.notice;
    $('notice').hidden = !n; $('notice').textContent = n || '';
  }

  function ago(ms) {
    const d = (Date.now() - ms) / 1000;
    if (d < 60) return T('방금', 'just now');
    if (d < 3600) return T(`${Math.floor(d / 60)}분 전`, `${Math.floor(d / 60)}m ago`);
    if (d < 86400) return T(`${Math.floor(d / 3600)}시간 전`, `${Math.floor(d / 3600)}h ago`);
    return new Date(ms).toLocaleDateString(info.lang === 'ko' ? 'ko-KR' : 'en-US', { month: 'short', day: 'numeric' });
  }

  function renderRooms() {
    $('roomList').innerHTML = rooms.rooms.map(r => `
      <li data-id="${esc(r.id)}" class="${r.id === rooms.current ? 'on' : ''}">
        <span class="t">${esc(r.title || T('새 대화', 'New chat'))}</span>
        <span class="m">${TITLES[r.provider] || r.provider} · ${ago(r.updated)}</span>
        <button class="x" title="${T('지우기', 'Delete')}" aria-label="${T('지우기', 'Delete')}">×</button>
      </li>`).join('') || `<li class="m" style="cursor:default">${T('아직 대화가 없어요', 'No chats yet')}</li>`;
  }
  $('roomList').onclick = e => {
    const li = e.target.closest('li[data-id]'); if (!li) return;
    if (e.target.closest('.x')) {
      if (confirm(T('이 대화를 지울까요?', 'Delete this chat?'))) A.send({ t: 'delete', id: li.dataset.id });
    } else if (li.dataset.id !== rooms.current) A.send({ t: 'room', id: li.dataset.id });
  };
  $('newRoom').onclick = () => { A.newChat(); go('chat'); };

  async function ask(text) {
    text = text.trim();
    if (!text || state.busyId) return;
    await A.ask(text);
  }
  window.__ask = ask;
  function autosize() { const i = $('input'); i.style.height = 'auto'; i.style.height = Math.min(i.scrollHeight, 200) + 'px'; renderChat(); }
  $('form').addEventListener('submit', e => {
    e.preventDefault();
    if (state.busyId) return A.stop();
    const v = $('input').value; $('input').value = ''; autosize(); ask(v);
  });
  $('input').addEventListener('input', autosize);
  $('input').addEventListener('keydown', e => {
    if (e.key === 'Enter' && !e.shiftKey && !e.isComposing) { e.preventDefault(); $('form').requestSubmit(); }
  });
  document.addEventListener('keydown', e => { if (e.key === 'Escape' && state.busyId) A.stop(); });

  // 다른 곳에서 일이 시작되면(루틴 실행·되돌리기) 대화 화면으로
  function runAndShow(cmd) { A.send({ ...cmd, id: crypto.randomUUID() }); go('chat'); }

  // ── 루틴·예약 ──
  function renderAuto() {
    $('routineList').innerHTML = lists.routines.map(r => `
      <li><div class="what"><b>${esc(r.name)}</b><span>${esc(r.request)}</span></div>
        <button class="btn ghost" data-run="${esc(r.name)}">${T('실행', 'Run')}</button>
        <button class="btn danger" data-del="${esc(r.name)}">${T('지우기', 'Delete')}</button></li>`).join('')
      || `<li class="none">${T('아직 없어요. 아래에서 만들거나, 대화에서 "방금 한 거 루틴으로 저장해"라고 해 보세요.', 'None yet. Add one below, or say "save what you just did as a routine".')}</li>`;
    $('scheduleList').innerHTML = lists.schedules.map(s => `
      <li><div class="what"><b><span class="kind">${s.kind === 'task' ? T('대신 하기', 'Task') : T('알림', 'Remind')}</span>${esc(s.text)}</b><span>${esc(s.when)}</span></div>
        <button class="btn danger" data-cancel="${esc(s.id)}">${T('취소', 'Cancel')}</button></li>`).join('')
      || `<li class="none">${T('예약한 게 없어요.', 'Nothing scheduled.')}</li>`;
  }
  $('routineList').onclick = e => {
    const run = e.target.closest('[data-run]'), del = e.target.closest('[data-del]');
    if (run) runAndShow({ t: 'run', routine: run.dataset.run });
    if (del && confirm(T(`"${del.dataset.del}" 루틴을 지울까요?`, `Delete routine "${del.dataset.del}"?`)))
      A.send({ t: 'tool', name: 'aide_routine', args: { action: 'delete', name: del.dataset.del } });
  };
  $('scheduleList').onclick = e => {
    const c = e.target.closest('[data-cancel]');
    if (c) A.send({ t: 'tool', name: 'aide_schedule', args: { action: 'cancel', id: c.dataset.cancel } });
  };
  $('routineForm').onsubmit = e => {
    e.preventDefault();
    A.send({ t: 'tool', name: 'aide_routine', args: { action: 'save', name: $('rName').value.trim(), request: $('rRequest').value.trim() } });
    $('rName').value = ''; $('rRequest').value = '';
  };
  $('scheduleForm').onsubmit = e => {
    e.preventDefault();
    // "HH:MM" = 오늘, 지났으면 내일 (aide_schedule 규칙)
    A.send({ t: 'tool', name: 'aide_schedule', args: { action: 'add', kind: $('sKind').value, text: $('sText').value.trim(), at: $('sTime').value, repeat: $('sRepeat').value } });
    $('sText').value = '';
  };

  // ── 한 일 ──
  function renderActivity() {
    $('actionList').innerHTML = lists.actions.map(a => `
      <li><time>${new Date(a.date).toLocaleString(info.lang === 'ko' ? 'ko-KR' : 'en-US', { month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit' })}</time>
        <div class="req">${esc(a.request)}</div>
        <ul>${a.actions.slice(0, 6).map(x => `<li>${esc(x)}</li>`).join('')}${a.actions.length > 6 ? `<li>… ${a.actions.length - 6}${T('개 더', ' more')}</li>` : ''}</ul>
        <button class="btn ghost" data-undo="${esc(a.id)}">${T('되돌리기 부탁', 'Ask to undo')}</button></li>`).join('')
      || `<li class="empty"><span class="none">${T('AI 가 컴퓨터에서 무언가를 바꾸면 여기에 남아요.', 'When the AI changes something on this computer, it shows up here.')}</span></li>`;
  }
  $('actionList').onclick = e => { const u = e.target.closest('[data-undo]'); if (u) runAndShow({ t: 'run', undo: u.dataset.undo }); };

  // ── 설정 ──
  function renderSettings() {
    $('providerChoices').innerHTML = info.providers.map(p => `
      <button data-p="${p.id}" class="${p.id === info.provider ? 'on' : ''}"><b>${p.title}</b><small>${T(...BLURB[p.id])}</small></button>`).join('');
    if (!config) return;
    const models = config.models || [];
    $('model').innerHTML = models.length ? models.map(m => `<option value="${esc(m.id)}">${esc(m.label)}</option>`).join('')
                                         : `<option value="">${T('CLI 기본값', 'CLI default')}</option>`;
    $('model').disabled = !models.length;
    $('model').value = config.model || '';
    $('effort').innerHTML = (config.efforts || []).map(e => `<option value="${e}">${e}</option>`).join('');
    $('effort').value = config.effort;
    $('fullTools').checked = !!config.fullTools;
    if (document.activeElement !== $('path')) $('path').value = config.path || '';
    $('path').placeholder = T('비우면 자동으로 찾아요', 'Leave empty to find it automatically');
    $('found').textContent = config.found ? T(`찾음: ${config.found}`, `Found: ${config.found}`)
                                          : T(`${TITLES[config.provider]} 를 못 찾았어요. 설치·로그인했는지 확인하거나 경로를 넣어 주세요.`, `Couldn't find ${TITLES[config.provider]}. Install and sign in, or enter its path.`);
    $('found').style.color = config.found ? '' : '#ffd28a';
  }
  $('providerChoices').onclick = e => { const b = e.target.closest('[data-p]'); if (b && b.dataset.p !== info.provider) A.setProvider(b.dataset.p); };
  $('model').onchange = e => A.send({ t: 'set', key: 'model', value: e.target.value });
  $('effort').onchange = e => A.send({ t: 'set', key: 'effort', value: e.target.value });
  $('fullTools').onchange = e => A.send({ t: 'set', key: 'fullTools', value: e.target.checked });
  $('pathSave').onclick = () => A.send({ t: 'set', key: 'path', value: $('path').value });
  async function setting(k, v, note) {
    const r = await A.setting(k, v);
    if (note) { note.hidden = r.ok; note.textContent = r.message || ''; }
  }
  $('hotkeySave').onclick = () => setting('hotkey', $('hotkey').value, $('hotkeyNote'));
  $('openAtLogin').onchange = e => setting('openAtLogin', e.target.checked);
  $('lang').onchange = e => setting('lang', e.target.value);
  $('holdKey').onchange = e => setting('holdKey', e.target.value);
  $('speak').onchange = e => setting('speak', e.target.checked);
  $('wake').onchange = e => setting('wake', e.target.checked);
  $('voiceName').onchange = e => setting('voiceName', e.target.value);
  $('voiceTry').onclick = () => {
    speechSynthesis.cancel();
    const b = /^aide:([FM][1-5])$/.exec($('voiceName').value);
    if (b) { A.send({ t: 'tts', id: 'pv' + Date.now(), text: T('안녕하세요, 저는 Aide 예요. 이 목소리로 읽어 드릴게요.', "Hi, I'm Aide. I'll read answers in this voice."), voice: b[1], lang: info.lang }); return; }
    const u = new SpeechSynthesisUtterance(T('안녕하세요, 저는 Aide 예요. 이 목소리로 읽어 드릴게요.', "Hi, I'm Aide. I'll read answers in this voice."));
    const v = speechSynthesis.getVoices().find(x => x.name === $('voiceName').value); if (v) { u.voice = v; u.lang = v.lang; }
    speechSynthesis.speak(u);
  };
  // OS 목소리 목록 (윈도우: 설정 › 시간 및 언어 › 음성 에서 더 받을 수 있음)
  // 내장 목소리 (Supertonic, 오프라인·무료): 처음 한 번 받으면 목록에 나온다
  const LV_NAMES = { F1: ['여자 1', 'Female 1'], F2: ['여자 2', 'Female 2'], F3: ['여자 3', 'Female 3'], F4: ['여자 4', 'Female 4'], F5: ['여자 5', 'Female 5'],
                     M1: ['남자 1', 'Male 1'], M2: ['남자 2', 'Male 2'], M3: ['남자 3', 'Male 3'], M4: ['남자 4', 'Male 4'], M5: ['남자 5', 'Male 5'] };
  let lvProgress = null;
  function renderLocalVoice() {
    const lv = info.localVoice || {};
    $('lvRow').hidden = !lv.engine || lv.ready;
    const mb = n => Math.round(n / 1e6);
    if (lv.ready) { $('lvNote').textContent = T('내장 목소리를 받았어요 — 위 목록의 "Aide 내장" 목소리는 인터넷 없이 읽어요.', 'Built-in voice installed — the "Aide built-in" voices above work offline.'); $('lvNote').hidden = false; return; }
    if (!lv.engine) { $('lvNote').hidden = true; return; }
    $('lvNote').hidden = false;
    if (lvProgress && lvProgress.state === 'downloading') {
      $('lvGet').disabled = true; $('lvGet').textContent = `${Math.floor(100 * lvProgress.done / lvProgress.total)}%`;
      $('lvNote').textContent = T(`받는 중… ${mb(lvProgress.done)} / ${mb(lvProgress.total)} MB`, `Downloading… ${mb(lvProgress.done)} / ${mb(lvProgress.total)} MB`);
    } else {
      $('lvGet').disabled = false; $('lvGet').textContent = T(`받기 (${mb(lv.total || 0)} MB)`, `Download (${mb(lv.total || 0)} MB)`);
      $('lvNote').textContent = lvProgress && lvProgress.state === 'error'
        ? T('받지 못했어요: ', 'Download failed: ') + lvProgress.message
        : T('Supertonic 3 오프라인 목소리 (한 번만 받으면 무료·인터넷 없이). Hugging Face 에서 받아요.', 'Supertonic 3 offline voice — download once, free and offline after. From Hugging Face.');
    }
  }
  $('lvGet').onclick = () => { lvProgress = { state: 'downloading', done: 0, total: (info.localVoice || {}).total || 1 }; renderLocalVoice(); A.localVoiceGet(); };
  A.onLocalVoice(p => { lvProgress = p; if (p.state === 'ready') lvProgress = null; renderLocalVoice(); });

  function voices() {
    const vs = speechSynthesis.getVoices().filter(v => v.lang.toLowerCase().startsWith(info.lang)), all = vs.length ? vs : speechSynthesis.getVoices();
    const lv = (info.localVoice || {}).ready
      ? `<optgroup label="${T('Aide 내장 (오프라인)', 'Aide built-in (offline)')}">` + Object.keys(LV_NAMES).map(k => `<option value="aide:${k}">Aide ${T(...LV_NAMES[k])}</option>`).join('') + '</optgroup>'
      : '';
    $('voiceName').innerHTML = `<option value="">${T('기본 목소리', 'Default voice')}</option>` + lv + all.map(v => `<option value="${esc(v.name)}">${esc(v.name)}</option>`).join('');
    $('voiceName').value = info.voiceName || '';
  }
  speechSynthesis.onvoiceschanged = () => voices();

  function renderAll() { renderChat(); renderRooms(); renderAuto(); renderActivity(); renderSettings(); }

  // ── aide-core 메시지 ──
  let noteTimer;
  A.onCore(m => {
    if (m.t === 'tts' && /^pv/.test(m.id || '')) {   // 들어 보기
      if (m.file) A.ttsRead(m.file).then(b => { if (b) { const u = URL.createObjectURL(new Blob([b], { type: 'audio/wav' })); const a = new Audio(u); a.onended = () => URL.revokeObjectURL(u); a.play(); } });
      return;
    }
    switch (m.t) {
      case 'rooms': rooms = m; renderRooms(); return;
      case 'lists': lists = m; renderAuto(); renderActivity(); return;
      case 'config': config = m; renderSettings(); renderSetup(); return;
      case 'toolResult':
        $('autoNote').hidden = !m.isError; $('autoNote').textContent = m.isError ? m.text : '';
        clearTimeout(noteTimer); if (m.isError) noteTimer = setTimeout(() => { $('autoNote').hidden = true; }, 6000);
        return;
    }
    state = S.reduce(state, m);
    renderChat();
    if (m.t === 'done' || m.t === 'error') A.send({ t: 'lists' });   // 한 일이 새로 생겼을 수 있음
    if (['ask', 'done', 'error', 'history'].includes(m.t)) A.send({ t: 'rooms' });   // 첫 질문이 방 이름이 됨 (오류로 끝나도)
  });
  A.onInfo(i => { const changed = i.provider !== info.provider; info = i; words(); if (config) renderSetup(); if (changed) A.send({ t: 'config' }); });
  // ── 시작하기 ──
  let micOk = false;
  function renderSetup() {
    const clis = (config && config.clis) || {};
    $('cliList').innerHTML = ['claude', 'codex', 'agy'].map(p => {
      const f = clis[p];
      return `<li><b>${TITLES[p]}</b><span class="st${f ? ' ok' : ''}" title="${esc(f || '')}">${f ? T('✓ 설치됨', '✓ Installed') : T('없음', 'Not found')}</span>` +
        (f ? '' : `<button class="btn ghost" data-run="install" data-p="${p}">${T(...WORDS.install)}</button>`) +
        `<button class="btn ghost" data-run="login" data-p="${p}">${T(...WORDS.loginBtn)}</button></li>`;
    }).join('');
    const aiOk = Object.values(clis).some(Boolean);
    $('stepAI').classList.toggle('done', aiOk);
    $('stepVoice').classList.toggle('done', micOk && info.voiceAvailable !== false);
    $('stepWake').classList.toggle('done', !!info.wake);
    $('wake2').checked = !!info.wake; $('wake2').disabled = !info.voiceAvailable;
    const KEY = { Alt: ['왼쪽 Alt', 'left Alt'], RightCtrl: ['오른쪽 Ctrl', 'right Ctrl'], RightShift: ['오른쪽 Shift', 'right Shift'], LeftCtrl: ['왼쪽 Ctrl', 'left Ctrl'] }[info.holdKey] || ['Alt', 'Alt'];
    $('stepVoiceSub').textContent = T(`${KEY[0]} 키를 0.4초 누른 채 말하고 떼면 답해요. 글로 물을 땐 ${info.hotkey}.`, `Hold ${KEY[1]} for 0.4s, speak, release. To type instead: ${info.hotkey}.`);
    $('stepExt').classList.toggle('done', info.extConnected > 0);
    $('extState').textContent = info.extConnected > 0 ? T(`✓ 연결됨 (브라우저 ${info.extConnected}개)`, `✓ Connected (${info.extConnected} browser${info.extConnected > 1 ? 's' : ''})`) : (info.extDir ? T(`폴더: ${info.extDir}`, `Folder: ${info.extDir}`) : '');
    $('setupHint').textContent = aiOk ? '' : T('AI 하나는 연결해야 답할 수 있어요.', 'Connect one AI so Aide can answer.');
  }
  $('cliList').onclick = e => { const b = e.target.closest('button[data-run]'); if (b) A.setupRun(b.dataset.p, b.dataset.run); };
  $('recheck').onclick = async () => { $('recheck').disabled = true; await A.setupRecheck(); $('recheck').disabled = false; };
  $('wake2').onchange = e => setting('wake', e.target.checked);
  $('micTest').onclick = async () => {
    $('micNote').textContent = '';
    try {
      const st = await navigator.mediaDevices.getUserMedia({ audio: true });
      const ctx = new AudioContext(), an = ctx.createAnalyser(), buf = new Float32Array(1024);
      ctx.createMediaStreamSource(st).connect(an);
      let peak = 0;
      const end = Date.now() + 3000;
      await new Promise(done => (function loop() {
        an.getFloatTimeDomainData(buf);
        let s = 0; for (const x of buf) s += x * x;
        const v = Math.sqrt(s / buf.length); peak = Math.max(peak, v);
        $('micLevel').style.width = Math.min(100, v * 600) + '%';
        Date.now() < end ? requestAnimationFrame(loop) : done();
      })());
      st.getTracks().forEach(t => t.stop()); ctx.close(); $('micLevel').style.width = '0';
      micOk = peak > 0.01;
      $('micNote').textContent = micOk ? T('잘 들려요', 'Sounds good') : T('소리가 안 들려요 — 마이크를 확인해 주세요', 'No sound — check your microphone');
    } catch {
      $('micNote').textContent = T('마이크를 열 수 없어요. 윈도우 설정 › 개인 정보 › 마이크', "Can't open the mic. Windows Settings › Privacy › Microphone");
    }
    renderSetup();
  };
  // 폰 연결
  let phone = { paired: false, phone: false };
  function renderPhone() {
    $('phonePair').textContent = phone.paired ? T('새로 연결하기', 'Pair again') : T('폰 연결하기', 'Connect phone');
    $('phoneShowQr').hidden = !phone.paired; $('phoneUnpair').hidden = !phone.paired;
    $('phoneShowQr').textContent = $('phoneQrBox').hidden ? T('QR 보기', 'Show QR') : T('QR 숨기기', 'Hide QR');
    $('phoneState').textContent = !phone.paired ? T('아직 연결 안 함', 'Not paired yet') : phone.phone ? T('✓ 폰이 연결돼 있어요', '✓ Phone connected') : T('짝지어짐 · 폰 앱을 켜면 연결돼요', 'Paired · opens when the phone app is on');
  }
  function showQr(svg) { const b = $('phoneQrBox'); if (!svg) return; b.innerHTML = svg; b.hidden = false; renderPhone(); }
  A.phone().then(p => { phone = p; renderPhone(); });
  A.onPhone(p => { phone = { paired: p.paired, phone: p.phone }; if (p.qr) showQr(p.qr); renderPhone(); });
  $('phonePair').onclick = () => {
    if (phone.paired && !confirm(T('새로 연결하면 지금 폰은 다시 QR 을 찍어야 해요. 할까요?', 'The current phone will need to scan again. Continue?'))) return;
    A.phonePair();
  };
  $('phoneShowQr').onclick = async () => { const b = $('phoneQrBox'); if (!b.hidden) { b.hidden = true; b.innerHTML = ''; return renderPhone(); } showQr(await A.phoneQr()); };
  $('phoneUnpair').onclick = () => { if (confirm(T('폰 연결을 끊을까요?', 'Unpair the phone?'))) { $('phoneQrBox').hidden = true; $('phoneQrBox').innerHTML = ''; A.phoneUnpair(); } };

  $('extFolder').onclick = () => A.extOpen('folder');
  $('extChrome').onclick = () => A.extOpen('chrome');
  $('extEdge').onclick = () => A.extOpen('edge');
  $('setupDone').onclick = () => { setting('setupDone', true); go('chat'); };

  A.onSection(go);

  A.info().then(i => { info = i; words(); go(new URLSearchParams(location.search).get('section') || 'chat'); });
})();
