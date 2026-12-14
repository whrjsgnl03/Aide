// 대화 창. 상태는 state.js(시험됨), 여기는 그리기와 입력만.
(() => {
  const $ = id => document.getElementById(id);
  const S = window.AideState;
  let state = S.initial(), info = { lang: 'ko', provider: 'claude', hotkey: 'Alt+Space', providers: [] };
  const T = (ko, en) => (info.lang === 'ko' ? ko : en);

  const PHASE = { thinking: ['생각하는 중', 'Thinking'], looking: ['보는 중', 'Looking'], working: ['하는 중', 'Working'] };

  function applyInfo(i) {
    info = i;
    document.documentElement.lang = info.lang;
    $('provider').innerHTML = info.providers.map(p => `<option value="${p.id}">${p.title}</option>`).join('');
    $('provider').value = info.provider;
    $('newBtn').title = T('새 대화', 'New conversation');
    $('muteBtn').title = info.speak ? T('답 읽기 끄기', 'Mute answers') : T('답 읽기 켜기', 'Read answers aloud');
    $('muteBtn').classList.toggle('muted', !info.speak);
    $('closeBtn').title = T('닫기 (Esc)', 'Close (Esc)');
    $('input').placeholder = T('무엇이든 물어보세요', 'Ask anything');
    $('hint').innerHTML = T(`<kbd>${info.hotkey}</kbd> 열고 닫기 · <kbd>Enter</kbd> 보내기 · <kbd>Shift+Enter</kbd> 줄바꿈`,
                            `<kbd>${info.hotkey}</kbd> open / close · <kbd>Enter</kbd> send · <kbd>Shift+Enter</kbd> new line`);
    render();
  }

  function render() {
    const log = $('log');
    const atBottom = log.scrollHeight - log.scrollTop - log.clientHeight < 40;
    if (!state.messages.length) {
      log.innerHTML = `<div class="empty"><b>${T('무엇을 도와드릴까요?', 'What can I do for you?')}</b>${
        T('질문하거나 일을 맡겨 보세요. 대화는 이 컴퓨터에 저장돼요.', 'Ask a question or hand off a task. Chats stay on this computer.')}</div>`;
    } else {
      log.innerHTML = state.messages.map(m => {
        if (m.role === 'remind') return `<div class="msg remind">⏰ ${S.renderText(m.text)}</div>`;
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
    document.querySelector('.mark').classList.toggle('busy', busy);
    const n = state.notice === 'busy' ? T('아직 답하는 중이에요. 멈춘 뒤 다시 보내 주세요.', 'Still answering. Stop it first, then send again.') : state.notice;
    $('notice').hidden = !n; $('notice').textContent = n || '';
  }

  function dispatch(m) { state = S.reduce(state, m); render(); }

  async function ask(text) {
    text = text.trim();
    if (!text || state.busyId) return;
    await window.aide.ask(text);   // 질문 줄은 메인 프로세스가 모든 창에 보낸다 ({t:'ask'})
  }
  window.__ask = ask;   // 시험 훅 (main.js shellTest)

  function autosize() { const i = $('input'); i.style.height = 'auto'; i.style.height = Math.min(i.scrollHeight, 160) + 'px'; render(); }

  $('form').addEventListener('submit', e => {
    e.preventDefault();
    if (state.busyId) return window.aide.stop();
    const v = $('input').value; $('input').value = ''; autosize(); ask(v);
  });
  $('input').addEventListener('input', autosize);
  $('input').addEventListener('keydown', e => {
    if (e.key === 'Enter' && !e.shiftKey && !e.isComposing) { e.preventDefault(); $('form').requestSubmit(); }
  });
  document.addEventListener('keydown', e => {
    if (e.key !== 'Escape') return;
    if (state.busyId) window.aide.stop(); else window.aide.hide();
  });
  $('newBtn').onclick = () => { window.aide.newChat(); $('input').focus(); };
  $('closeBtn').onclick = () => window.aide.hide();
  $('muteBtn').onclick = () => window.aide.setting('speak', !info.speak);
  $('provider').onchange = e => window.aide.setProvider(e.target.value);

  window.aide.onCore(dispatch);
  window.aide.onInfo(applyInfo);
  window.aide.onFocus(() => $('input').focus());
  window.aide.info().then(applyInfo);
})();
