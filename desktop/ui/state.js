// 대화 창 상태 — aide-core 메시지(+ 창이 보낸 ask)를 받아 새 상태를 만든다. 화면 그리기와 분리해 시험한다.
(function (root) {
  function initial() { return { messages: [], busyId: null, notice: null }; }

  function patch(s, id, f) {
    return { ...s, messages: s.messages.map(m => (m.id === id && m.role !== 'user' ? f(m) : m)) };
  }

  function reduce(s, m) {
    switch (m.t) {
      case 'history':
        return { ...s, messages: m.messages.map(x => ({ id: x.id, role: x.role, text: x.text, phase: null })), busyId: null };
      case 'ask':   // 창에서 보낸 질문 (답 자리를 미리 만든다)
        return {
          ...s, notice: null, busyId: s.busyId ?? m.id,
          messages: [...s.messages, { id: m.id + ':q', role: 'user', text: m.text, phase: null },
                     { id: m.id, role: 'assistant', text: '', phase: 'thinking' }],
        };
      case 'turn':   // aide-core 가 시작한 턴 (예약된 일·루틴·되돌리기)
        return reduce(s, { t: 'ask', id: m.id, text: m.text });
      case 'remind':
        return { ...s, messages: [...s.messages, { id: 'remind:' + (s.messages.length + 1), role: 'remind', text: m.text, late: !!m.late, phase: null }] };
      case 'status': return patch(s, m.id, x => ({ ...x, phase: m.phase }));
      case 'delta': return patch(s, m.id, x => ({ ...x, text: m.text }));
      case 'done':
        return { ...patch(s, m.id, x => ({ ...x, text: m.text, phase: null })), busyId: s.busyId === m.id ? null : s.busyId };
      case 'error':
        if (!m.id || !s.messages.some(x => x.id === m.id)) return { ...s, notice: m.message };
        // 쓰던 답이 있으면 남기고 작은 메모로 (멈춤 등), 없으면 오류 줄
        return { ...patch(s, m.id, x => (x.text ? { ...x, phase: null, note: m.message } : { ...x, role: 'error', text: m.message, phase: null })),
                 busyId: s.busyId === m.id ? null : s.busyId };
      case 'busy':
        return { ...s, notice: m.notice || 'busy', messages: s.messages.filter(x => x.id !== m.id && x.id !== m.id + ':q') };
      case 'clear': return initial();
      case 'notice': return { ...s, notice: m.text };
      default: return s;
    }
  }

  const esc = t => t.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

  /** 가벼운 마크다운: 코드 블록, `코드`, **굵게**, 줄바꿈. HTML 은 먼저 막는다. */
  function renderText(text) {
    const parts = text.split(/```[^\n]*\n?([\s\S]*?)```/);
    return parts.map((p, i) => {
      if (i % 2 === 1) return '<pre><code>' + esc(p.replace(/\n$/, '')) + '</code></pre>';
      return esc(p)
        .replace(/`([^`\n]+)`/g, '<code>$1</code>')
        .replace(/\*\*([^*\n]+)\*\*/g, '<strong>$1</strong>')
        .replace(/\n/g, '<br>');
    }).join('');
  }

  const api = { initial, reduce, renderText };
  if (typeof module !== 'undefined') module.exports = api; else root.AideState = api;
})(this);
