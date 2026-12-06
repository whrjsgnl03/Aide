// Aide Chrome 확장: 내 컴퓨터 안의 Aide 앱(127.0.0.1)과 WebSocket 으로 이어져,
// AI 가 보낸 명령(페이지 읽기·누르기·입력·열기·스크롤)을 이 Chrome 안에서 처리한다.
importScripts('config.js');   // Aide 가 만든 연결 정보: self.AIDE_CONFIG = { port, token }
const CFG = self.AIDE_CONFIG || {};

// ───────── 연결 ─────────
let ws = null, backoff = 1000;

function badge(on) {
  chrome.action.setBadgeText({ text: on ? '' : '!' });
  chrome.action.setBadgeBackgroundColor({ color: '#d9534f' });
  chrome.action.setTitle({ title: on ? 'Aide: 연결됨' : 'Aide: Aide 앱과 연결 안 됨 (Aide 를 켜 주세요)' });
}

function connect() {
  if (!CFG.port || !CFG.token) return;
  if (ws && (ws.readyState === WebSocket.CONNECTING || ws.readyState === WebSocket.OPEN)) return;
  try { ws = new WebSocket(`ws://127.0.0.1:${CFG.port}`); } catch (e) { return; }
  const me = ws;
  me.onopen = () => me.send(JSON.stringify({ type: 'hello', role: 'ext', token: CFG.token, version: chrome.runtime.getManifest().version }));
  me.onmessage = async (ev) => {
    let m; try { m = JSON.parse(ev.data); } catch { return; }
    if (m.type === 'hello_ok') {
      backoff = 1000; badge(true);
      // Aide 가 새 확장 파일을 깔아 두었으면 다시 불러온다
      if (m.build && CFG.build && m.build !== CFG.build) {
        // 같은 새 버전으로는 한 번만 다시 불러온다 (파일이 꼬여도 무한 반복 없게)
        const { reloadedFor } = await chrome.storage.local.get('reloadedFor');
        if (reloadedFor !== m.build) { await chrome.storage.local.set({ reloadedFor: m.build }); chrome.runtime.reload(); return; }
      }
      return;
    }
    if (m.type !== 'call') return;
    let out;
    try { out = { type: 'result', id: m.id, ok: true, text: await run(m.tool, m.args || {}) }; }
    catch (e) { out = { type: 'result', id: m.id, ok: false, text: String((e && e.message) || e) }; }
    if (me.readyState === WebSocket.OPEN) me.send(JSON.stringify(out));
  };
  me.onclose = () => {
    if (ws === me) ws = null;
    badge(false);
    setTimeout(connect, backoff);
    backoff = Math.min(backoff * 2, 30000);
  };
  me.onerror = () => {};
}

// 서비스 워커가 잠들지 않게 주고받고, 끊겼으면 다시 잇는다
setInterval(() => { if (ws && ws.readyState === WebSocket.OPEN) ws.send('{"type":"ping"}'); else connect(); }, 20000);
chrome.alarms.create('aide-keepalive', { periodInMinutes: 0.5 });
chrome.alarms.onAlarm.addListener(connect);
chrome.runtime.onStartup.addListener(connect);
chrome.runtime.onInstalled.addListener(connect);
badge(false);
connect();

// ───────── 명령 ─────────
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function pickTab(id) {
  if (id != null) return chrome.tabs.get(Number(id));
  const [t] = await chrome.tabs.query({ active: true, lastFocusedWindow: true, windowType: 'normal' });
  if (t) return t;
  const [u] = await chrome.tabs.query({ active: true, windowType: 'normal' });
  if (u) return u;
  throw new Error('열린 탭이 없어요.');
}

async function exec(tab, func, args) {
  try {
    const [r] = await chrome.scripting.executeScript({ target: { tabId: tab.id }, func, args: args || [] });
    return r && r.result;
  } catch (e) {
    throw new Error(`이 페이지(${tab.url})는 Chrome 이 확장 접근을 막아요 (chrome://, 웹 스토어 등). ${e.message}`);
  }
}

/// 페이지가 다 열릴 때까지 (최대 12초)
async function settle(tabId) {
  const t0 = Date.now();
  await sleep(300);
  while (Date.now() - t0 < 12000) {
    const t = await chrome.tabs.get(tabId);
    if (t.status === 'complete') return t;
    await sleep(200);
  }
  return chrome.tabs.get(tabId);
}

const info = (t) => `탭 ${t.id}\n제목: ${t.title}\n주소: ${t.url}`;

async function run(tool, a) {
  switch (tool) {
    case 'chrome_tabs': {
      const wins = await chrome.windows.getAll({ populate: true, windowTypes: ['normal'] });
      const lines = [];
      for (const w of wins) for (const t of w.tabs) {
        lines.push(`${t.active && w.focused ? '▶ ' : t.active ? '· ' : '  '}[탭 ${t.id}] ${t.title} — ${t.url}`);
      }
      return (lines.length ? lines.join('\n') : '열린 탭이 없어요.') + '\n(▶ = 지금 보고 있는 탭)';
    }
    case 'chrome_read': {
      const tab = await pickTab(a.tab);
      return exec(tab, pageRead, [a.find || '', a.max_chars || 6000]);
    }
    case 'chrome_click': {
      const tab = await pickTab(a.tab);
      const before = tab.url;
      const r = await exec(tab, pageClick, [a.ref]);
      if (!r.ok) throw new Error(r.msg);
      if (r.newTab) {
        const t = await chrome.tabs.create({ url: r.newTab, active: false, openerTabId: tab.id });
        return `${r.msg} → 새 탭에서 열었어요 (뒤에서)\n${info(await settle(t.id))}\n이 탭을 읽을 땐 tab: ${t.id} 를 넣으세요.`;
      }
      const after = await settle(tab.id);
      return `${r.msg}\n${after.url !== before ? '페이지가 바뀌었어요.\n' : ''}${info(after)}`;
    }
    case 'chrome_type': {
      const tab = await pickTab(a.tab);
      const before = tab.url;
      const r = await exec(tab, pageType, [a.ref, String(a.text ?? ''), !!a.submit, !!a.append]);
      if (!r.ok) throw new Error(r.msg);
      if (!a.submit) return r.msg;
      const after = await settle(tab.id);
      return `${r.msg}\n${after.url !== before ? '페이지가 바뀌었어요.\n' : ''}${info(after)}`;
    }
    case 'chrome_open': {
      let url = String(a.url || '').trim();
      if (['back', 'forward', 'reload'].includes(url)) {
        const t = await pickTab(a.tab);
        const before = t.url;
        try {
          if (url === 'back') await chrome.tabs.goBack(t.id);
          else if (url === 'forward') await chrome.tabs.goForward(t.id);
          else await chrome.tabs.reload(t.id);
        } catch (e) {
          // 확장의 뒤로 가기가 안 되면 페이지 안에서
          await exec(t, (dir) => { if (dir === 'back') history.back(); else if (dir === 'forward') history.forward(); else location.reload(); }, [url]);
        }
        const after = await settle(t.id);
        if (url !== 'reload' && after.url === before) return `더 ${url === 'back' ? '뒤로' : '앞으로'} 갈 페이지가 없어요.\n${info(after)}`;
        return info(after);
      }
      if (!/^(https?|about|file):/i.test(url)) {
        url = (/\s/.test(url) || !url.includes('.'))
          ? 'https://www.google.com/search?q=' + encodeURIComponent(url)
          : 'https://' + url;
      }
      let t;
      if (a.new_tab) t = await chrome.tabs.create({ url, active: !!a.show });
      else t = await chrome.tabs.update((await pickTab(a.tab)).id, { url });
      const done = await settle(t.id);
      if (a.new_tab && !a.show) return `새 탭을 뒤에서 열었어요 (사용자가 보는 탭은 그대로).\n${info(done)}\n이 탭을 읽거나 누를 땐 tab: ${done.id} 를 꼭 넣으세요.`;
      return `열었어요\n${info(done)}\n이어서 chrome_read 로 읽으세요.`;
    }
    case 'chrome_scroll': {
      const tab = await pickTab(a.tab);
      const r = await exec(tab, pageScroll, [a.dy ?? 0, a.to || '']);
      await sleep(400);   // 무한 스크롤이 더 불러올 시간
      return r;
    }
    default:
      throw new Error('모르는 명령: ' + tool);
  }
}

// ───────── 페이지 안에서 실행되는 함수들 (밖의 변수를 쓰면 안 된다) ─────────

function pageRead(find, maxChars) {
  const visible = (el) => {
    const r = el.getBoundingClientRect();
    if (r.width < 1 || r.height < 1) return false;
    const s = getComputedStyle(el);
    return s.visibility !== 'hidden' && s.display !== 'none' && s.opacity !== '0';
  };
  const sel = 'a[href],button,input:not([type=hidden]),textarea,select,summary,[role=button],[role=link],[role=tab],' +
    '[role=checkbox],[role=radio],[role=menuitem],[role=option],[role=switch],[role=combobox],[role=textbox],' +
    '[role=searchbox],[contenteditable=""],[contenteditable=true],[onclick]';
  const clean = (s) => (s || '').replace(/\s+/g, ' ').trim();
  const nameOf = (el) => clean(
    el.getAttribute('aria-label') || (el.labels && el.labels[0] && el.labels[0].innerText) ||
    el.getAttribute('placeholder') || el.getAttribute('title') || el.getAttribute('alt') ||
    el.innerText || (el.type !== 'password' ? el.value : '') || el.getAttribute('name') ||
    (el.querySelector && el.querySelector('img[alt]') && el.querySelector('img[alt]').alt) || '').slice(0, 80);

  let next = window.__aideNext || 1;
  const items = [];
  for (const el of document.querySelectorAll(sel)) {
    if (!visible(el)) continue;
    let ref = el.getAttribute('data-aide-ref');
    if (!ref) { ref = String(next++); el.setAttribute('data-aide-ref', ref); }
    const tag = el.tagName.toLowerCase();
    const role = el.getAttribute('role');
    const kind = role || (tag === 'a' ? 'link' : tag === 'input' ? 'input:' + (el.type || 'text') : tag);
    let extra = '';
    if (tag === 'input' || tag === 'textarea') {
      if (el.type === 'checkbox' || el.type === 'radio') extra = el.checked ? ' ✓' : '';
      else if (el.value && el.type !== 'password') extra = ` = "${el.value.slice(0, 60)}"`;
    }
    if (tag === 'select') {
      const cur = el.options[el.selectedIndex];
      extra = ` = "${cur ? clean(cur.text) : ''}" (선택지: ${[...el.options].slice(0, 15).map((o) => clean(o.text)).join(' / ')})`;
    }
    if (tag === 'a') {
      const h = el.getAttribute('href') || '';
      if (!h.startsWith('javascript')) extra += ` → ${el.href.slice(0, 100)}`;
    }
    if (el.disabled) extra += ' (비활성)';
    const r = el.getBoundingClientRect();
    const off = r.bottom < 0 || r.top > innerHeight ? ' (화면 밖)' : '';
    items.push(`[${ref}] ${kind} "${nameOf(el)}"${extra}${off}`);
  }
  window.__aideNext = next;

  const main = document.querySelector('main, article, [role=main]');
  let text = ((main && main.innerText.length > 300 ? main : document.body) || {}).innerText || '';
  text = text.replace(/[ \t]+\n/g, '\n').replace(/\n{3,}/g, '\n\n').trim();
  let els = items;
  if (find) {
    const f = find.toLowerCase();
    els = items.filter((l) => l.toLowerCase().includes(f));
    text = text.split('\n').filter((l) => l.toLowerCase().includes(f)).join('\n');
  }
  const total = text.length;
  if (total > maxChars) text = text.slice(0, maxChars) + `\n…(본문 ${total}자 중 ${maxChars}자만 보여 줌. find 로 좁히거나 max_chars 를 키우세요)`;
  const cap = 200;
  const list = els.slice(0, cap).join('\n') + (els.length > cap ? `\n…(요소 ${els.length}개 중 ${cap}개만. find 로 좁히세요)` : '');
  const maxScroll = Math.max(0, document.documentElement.scrollHeight - innerHeight);
  return `제목: ${document.title}\n주소: ${location.href}\n스크롤: ${Math.round(scrollY)}/${maxScroll}\n\n` +
    `[본문]\n${text || '(글 없음)'}\n\n[누르거나 입력할 수 있는 것]\n${list || '(없음)'}`;
}

function pageClick(ref) {
  const el = document.querySelector(`[data-aide-ref="${ref}"]`);
  if (!el) return { ok: false, msg: `[${ref}] 요소가 없어요 (페이지가 바뀌었을 수 있어요). chrome_read 로 다시 읽으세요.` };
  const name = (el.innerText || el.getAttribute('aria-label') || el.value || '').replace(/\s+/g, ' ').trim().slice(0, 40);
  // 새 창으로 여는 링크는 팝업 차단에 걸리니 확장이 직접 새 탭으로 연다
  if (el.tagName === 'A' && el.target === '_blank' && /^https?:/.test(el.href)) {
    return { ok: true, msg: `[${ref}] "${name}" 링크`, newTab: el.href };
  }
  el.scrollIntoView({ block: 'center', inline: 'center' });
  const r = el.getBoundingClientRect();
  const o = { bubbles: true, cancelable: true, composed: true, clientX: r.left + r.width / 2, clientY: r.top + r.height / 2, view: window, button: 0 };
  el.dispatchEvent(new PointerEvent('pointerover', { ...o, pointerId: 1, isPrimary: true }));
  el.dispatchEvent(new MouseEvent('mouseover', o));
  el.dispatchEvent(new PointerEvent('pointerdown', { ...o, pointerId: 1, isPrimary: true }));
  el.dispatchEvent(new MouseEvent('mousedown', o));
  if (el.focus) el.focus({ preventScroll: true });
  el.dispatchEvent(new PointerEvent('pointerup', { ...o, pointerId: 1, isPrimary: true }));
  el.dispatchEvent(new MouseEvent('mouseup', o));
  el.click();
  return { ok: true, msg: `[${ref}] "${name}" 눌렀어요` };
}

function pageType(ref, text, submit, append) {
  const el = document.querySelector(`[data-aide-ref="${ref}"]`);
  if (!el) return { ok: false, msg: `[${ref}] 요소가 없어요. chrome_read 로 다시 읽으세요.` };
  el.scrollIntoView({ block: 'center' });
  if (el.focus) el.focus();
  const tag = el.tagName.toLowerCase();
  if (tag === 'select') {
    const opts = [...el.options];
    const opt = opts.find((o) => o.text.trim() === text || o.value === text) ||
      opts.find((o) => o.text.toLowerCase().includes(text.toLowerCase()));
    if (!opt) return { ok: false, msg: `선택지에 "${text}" 가 없어요.` };
    el.value = opt.value;
    el.dispatchEvent(new Event('input', { bubbles: true }));
    el.dispatchEvent(new Event('change', { bubbles: true }));
    return { ok: true, msg: `[${ref}] "${opt.text.trim()}" 골랐어요` };
  }
  if (el.isContentEditable) {
    if (!append) document.execCommand('selectAll', false);
    document.execCommand('insertText', false, text);
  } else if (tag === 'input' || tag === 'textarea') {
    // React 등도 알아채도록 원래 setter 로 넣고 input 이벤트를 보낸다
    const proto = tag === 'input' ? HTMLInputElement.prototype : HTMLTextAreaElement.prototype;
    Object.getOwnPropertyDescriptor(proto, 'value').set.call(el, append ? el.value + text : text);
    el.dispatchEvent(new Event('input', { bubbles: true }));
    el.dispatchEvent(new Event('change', { bubbles: true }));
  } else {
    return { ok: false, msg: `[${ref}] 은 입력칸이 아니에요.` };
  }
  if (submit) {
    const k = { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true, cancelable: true };
    const notHandled = el.dispatchEvent(new KeyboardEvent('keydown', k));
    el.dispatchEvent(new KeyboardEvent('keypress', k));
    el.dispatchEvent(new KeyboardEvent('keyup', k));
    if (notHandled && el.form) { if (el.form.requestSubmit) el.form.requestSubmit(); else el.form.submit(); }
  }
  return { ok: true, msg: `[${ref}] 에 입력했어요${submit ? ' (Enter)' : ''}` };
}

function pageScroll(dy, to) {
  if (to === 'top') window.scrollTo(0, 0);
  else if (to === 'bottom') window.scrollTo(0, document.documentElement.scrollHeight);
  else window.scrollBy(0, Number(dy) || innerHeight * 0.8);
  const maxScroll = Math.max(0, document.documentElement.scrollHeight - innerHeight);
  return `스크롤: ${Math.round(scrollY)}/${maxScroll}`;
}
