// Aide Chrome 확장: 내 컴퓨터 안의 Aide 앱(127.0.0.1)과 WebSocket 으로 이어져,
// AI 가 보낸 명령(페이지 읽기·누르기·입력·열기·스크롤·배치)을 이 Chrome 안에서 초고속 처리한다.
// v2: Shadow DOM + iframe 지원, 스마트 settle(고정 대기 제거), 동작 후 모달/알림 요약,
//     chrome_batch, 질문 프리-스냅샷(compact), 인페이지 Aide 물방울 파동.
importScripts('config.js');   // Aide 가 만든 연결 정보: self.AIDE_CONFIG = { port, token, build }
const CFG = self.AIDE_CONFIG || {};

// ───────── 연결 ─────────
let ws = null, backoff = 1000, clientIdPromise = null;

function getClientId() {
  if (!clientIdPromise) {
    clientIdPromise = (async () => {
      try {
        const { aideClientId } = await chrome.storage.local.get('aideClientId');
        if (aideClientId) return aideClientId;
        const id = (crypto.randomUUID ? crypto.randomUUID() : String(Math.random()).slice(2) + Date.now());
        await chrome.storage.local.set({ aideClientId: id });
        return id;
      } catch {
        return 'ext-' + String(Math.random()).slice(2);
      }
    })();
  }
  return clientIdPromise;
}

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
  me.onopen = async () => {
    const clientId = await getClientId();
    let focused = false;
    try {
      const wins = await chrome.windows.getAll({ windowTypes: ['normal'] });
      focused = wins.some((w) => w.focused);
    } catch {}
    if (me.readyState === WebSocket.OPEN) {
      me.send(JSON.stringify({
        type: 'hello',
        role: 'ext',
        token: CFG.token,
        version: chrome.runtime.getManifest().version,
        clientId,
        focused,
      }));
    }
  };
  me.onmessage = async (ev) => {
    let m; try { m = JSON.parse(ev.data); } catch { return; }
    if (m.type === 'hello_ok') {
      backoff = 1000; badge(true);
      // Aide 가 새 확장 파일을 깔아 두었으면 다시 불러온다
      if (m.build && CFG.build && m.build !== CFG.build) {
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

setInterval(() => { if (ws && ws.readyState === WebSocket.OPEN) ws.send('{"type":"ping"}'); else connect(); }, 20000);
chrome.alarms.create('aide-keepalive', { periodInMinutes: 0.5 });
chrome.alarms.onAlarm.addListener(connect);
chrome.runtime.onStartup.addListener(connect);
chrome.runtime.onInstalled.addListener(connect);
chrome.windows.onFocusChanged.addListener((winId) => {
  if (winId !== chrome.windows.WINDOW_ID_NONE && ws && ws.readyState === WebSocket.OPEN) {
    ws.send('{"type":"focus"}');
  }
});
badge(false);
connect();

// ───────── 프레임별 ref 매핑 (메인 프레임=0, 서브프레임=가상 글로벌 번호) ─────────
const tabRefMaps = new Map(); // tabId -> { [globalRef]: { frameId, localRef } }

async function saveRefMap(tabId, mapObj) {
  tabRefMaps.set(tabId, mapObj);
  try {
    if (chrome.storage && chrome.storage.session) {
      await chrome.storage.session.set({ [`refs_${tabId}`]: mapObj });
    }
  } catch {}
}

async function resolveRefTarget(tabId, ref) {
  const key = String(ref);
  let mapObj = tabRefMaps.get(tabId);
  if (!mapObj) {
    try {
      if (chrome.storage && chrome.storage.session) {
        const stored = await chrome.storage.session.get(`refs_${tabId}`);
        mapObj = stored && stored[`refs_${tabId}`];
        if (mapObj) tabRefMaps.set(tabId, mapObj);
      }
    } catch {}
  }
  const hit = mapObj && mapObj[key];
  if (hit && typeof hit.frameId === 'number') {
    return { frameId: hit.frameId, localRef: String(hit.localRef) };
  }
  return { frameId: 0, localRef: key };
}

chrome.tabs.onRemoved.addListener((tabId) => {
  tabRefMaps.delete(tabId);
  try { chrome.storage?.session?.remove(`refs_${tabId}`); } catch {}
});

// ───────── 공통 유틸 ─────────
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function pickTab(id) {
  if (id != null) return chrome.tabs.get(Number(id));
  const [t] = await chrome.tabs.query({ active: true, lastFocusedWindow: true, windowType: 'normal' });
  if (t) return t;
  const [u] = await chrome.tabs.query({ active: true, windowType: 'normal' });
  if (u) return u;
  throw new Error('열린 탭이 없어요.');
}

async function execInFrame(tab, frameId, func, args) {
  try {
    const target = frameId === 0 ? { tabId: tab.id, frameIds: [0] } : { tabId: tab.id, frameIds: [frameId] };
    const [r] = await chrome.scripting.executeScript({ target, func, args: args || [] });
    return r && r.result;
  } catch (e) {
    throw new Error(`이 페이지(${tab.url})는 Chrome 이 확장 접근을 막아요 (chrome://, 웹 스토어 등). ${e.message}`);
  }
}

async function execAllFrames(tab, func, args) {
  try {
    return await chrome.scripting.executeScript({ target: { tabId: tab.id, allFrames: true }, func, args: args || [] });
  } catch (e) {
    // 일부 보안 iframe 이 막혀 allFrames 가 실패하면 메인 프레임만 폴백
    try {
      return await chrome.scripting.executeScript({ target: { tabId: tab.id, frameIds: [0] }, func, args: args || [] });
    } catch (e2) {
      throw new Error(`이 페이지(${tab.url})는 Chrome 이 확장 접근을 막아요 (chrome://, 웹 스토어 등). ${e2.message}`);
    }
  }
}

/// 페이지 이동/로딩이 실제로 시작됐을 때만 완료까지 기다린다 (단순 SPA·버튼 클릭은 0ms 추가 대기)
async function settleSmart(tabId, beforeUrl, forceWait) {
  const t0 = Date.now();
  if (forceWait) await sleep(120);
  let t = await chrome.tabs.get(tabId);
  if (!forceWait && t.status === 'complete' && t.url === beforeUrl) {
    return { tab: t, navigated: false };
  }
  while (Date.now() - t0 < 12000) {
    t = await chrome.tabs.get(tabId);
    if (t.status === 'complete') return { tab: t, navigated: t.url !== beforeUrl || !!forceWait };
    await sleep(80);
  }
  t = await chrome.tabs.get(tabId);
  return { tab: t, navigated: t.url !== beforeUrl || !!forceWait };
}

const info = (t) => `탭 ${t.id}\n제목: ${t.title}\n주소: ${t.url}`;

// ───────── 명령 실행기 ─────────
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
      const compact = !!a.compact;
      const find = String(a.find || '');
      const maxChars = Math.max(200, Math.min(20000, Number(a.max_chars) || (compact ? 1200 : 6000)));
      const maxElements = Math.max(10, Math.min(300, Number(a.max_elements) || (compact ? 75 : 200)));

      const results = await execAllFrames(tab, pageReadFrame, [find, maxChars, compact]);
      const valid = (results || []).filter((r) => r && r.result && !r.result.skip);
      valid.sort((x, y) => (x.frameId === 0 ? -1 : y.frameId === 0 ? 1 : x.frameId - y.frameId));
      const top = valid.find((r) => r.frameId === 0)?.result;
      if (!top) throw new Error('페이지를 읽지 못했어요.');

      const refMap = {};
      let nextGlobal = (top.maxRef || 0) + 1;
      const allItems = [];

      // 메인 프레임 요소
      for (const it of top.items || []) {
        allItems.push({ line: `[${it.localRef}] ${it.desc}`, inView: it.inView, isInput: !!it.isInput });
      }

      // 서브프레임(iframe) 요소 + 본문 통합
      const extraTexts = [];
      let iframeCount = 0;
      for (const r of valid) {
        if (r.frameId === 0) continue;
        const fr = r.result;
        const fItems = fr.items || [];
        if (!fItems.length && (!fr.text || fr.text.length < 25)) continue;
        iframeCount += 1;
        const fLabel = fr.title ? `iframe "${fr.title.slice(0, 30)}"` : `iframe#${iframeCount}`;
        for (const it of fItems) {
          const gRef = nextGlobal++;
          refMap[String(gRef)] = { frameId: r.frameId, localRef: it.localRef };
          allItems.push({ line: `[${gRef}] ${it.desc} (${fLabel})`, inView: true, isInput: !!it.isInput });
        }
        if (fr.text && fr.text.length >= 25) {
          extraTexts.push(`[${fLabel}]\n${fr.text.slice(0, compact ? 400 : 1200)}`);
        }
      }

      // 서브프레임 매핑 저장 (비어 있으면 기존 매핑 정리)
      await saveRefMap(tab.id, refMap);

      // compact 모드(프리-스냅샷)에서는 화면 안 입력칸(Discord·Slack 채팅창 등)을 최우선으로 배치해 절대 안 잘리게 한다
      const ordered = compact
        ? [
            ...allItems.filter((x) => x.inView && x.isInput),
            ...allItems.filter((x) => x.inView && !x.isInput),
            ...allItems.filter((x) => !x.inView && x.isInput),
            ...allItems.filter((x) => !x.inView && !x.isInput),
          ]
        : allItems;
      const list = ordered.slice(0, maxElements).map((x) => x.line).join('\n')
        + (ordered.length > maxElements ? `\n…(요소 ${ordered.length}개 중 ${maxElements}개만. find 로 좁히세요)` : '');

      let bodyText = top.text || '';
      if (extraTexts.length) {
        bodyText = (bodyText ? bodyText + '\n\n' : '') + extraTexts.join('\n\n');
      }
      if (bodyText.length > maxChars) {
        bodyText = bodyText.slice(0, maxChars) + `\n…(본문 ${bodyText.length}자 중 ${maxChars}자만 보여 줌. find 로 좁히거나 max_chars 를 키우세요)`;
      }

      if (compact) {
        return `[브라우저 활성 탭 DOM (tab=${tab.id}) — 아래 [번호]로 chrome_click/chrome_type/chrome_batch 바로 실행 가능]\n`
          + `제목: ${top.title}\n주소: ${top.href}\n스크롤: ${top.scrollY}/${top.maxScroll}\n\n`
          + `[본문]\n${bodyText || '(글 없음)'}\n\n[요소]\n${list || '(없음)'}`;
      }
      return `제목: ${top.title}\n주소: ${top.href}\n스크롤: ${top.scrollY}/${top.maxScroll}\n\n`
        + `[본문]\n${bodyText || '(글 없음)'}\n\n[누르거나 입력할 수 있는 것]\n${list || '(없음)'}`;
    }

    case 'chrome_click': {
      const tab = await pickTab(a.tab);
      const before = tab.url;
      const target = await resolveRefTarget(tab.id, a.ref);
      let r;
      try {
        r = await execInFrame(tab, target.frameId, pageClick, [target.localRef]);
      } catch (e) {
        // 클릭 직후 즉시 페이지가 이동하며 실행 컨텍스트가 닫힌 경우 → 이동 완료 대기
        const { tab: after, navigated } = await settleSmart(tab.id, before, true);
        if (navigated || after.url !== before) {
          return `[${a.ref}] 눌렀어요 → 페이지가 바뀌었어요.\n${info(after)}`;
        }
        throw e;
      }
      if (!r || !r.ok) throw new Error((r && r.msg) || `[${a.ref}] 요소를 누르지 못했어요.`);
      if (r.newTab) {
        const t = await chrome.tabs.create({ url: r.newTab, active: false, openerTabId: tab.id });
        const { tab: done } = await settleSmart(t.id, '', true);
        return `${r.msg} → 새 탭에서 열었어요 (뒤에서)\n${info(done)}\n이 탭을 읽을 땐 tab: ${t.id} 를 넣으세요.`;
      }
      const { tab: after, navigated } = await settleSmart(tab.id, before, false);
      const deltaNote = (!navigated && r.delta) ? `\n${r.delta}` : '';
      if (navigated || after.url !== before) {
        return `${r.msg}\n페이지가 바뀌었어요.\n${info(after)}`;
      }
      return `${r.msg}${deltaNote}`;
    }

    case 'chrome_type': {
      const tab = await pickTab(a.tab);
      const before = tab.url;
      const target = await resolveRefTarget(tab.id, a.ref);
      let r;
      try {
        r = await execInFrame(tab, target.frameId, pageType, [target.localRef, String(a.text ?? ''), !!a.submit, !!a.append]);
      } catch (e) {
        if (a.submit) {
          const { tab: after, navigated } = await settleSmart(tab.id, before, true);
          if (navigated || after.url !== before) {
            return `[${a.ref}] 입력 후 제출 → 페이지가 바뀌었어요.\n${info(after)}`;
          }
        }
        throw e;
      }
      if (!r || !r.ok) throw new Error((r && r.msg) || `[${a.ref}] 입력에 실패했어요.`);
      if (!a.submit) return r.msg;
      const { tab: after, navigated } = await settleSmart(tab.id, before, false);
      const deltaNote = (!navigated && r.delta) ? `\n${r.delta}` : '';
      if (navigated || after.url !== before) {
        return `${r.msg}\n페이지가 바뀌었어요.\n${info(after)}`;
      }
      return `${r.msg}${deltaNote}`;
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
          await execInFrame(t, 0, (dir) => {
            if (dir === 'back') history.back(); else if (dir === 'forward') history.forward(); else location.reload();
          }, [url]);
        }
        const { tab: after } = await settleSmart(t.id, before, true);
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
      const { tab: done } = await settleSmart(t.id, '', true);
      if (a.new_tab && !a.show) return `새 탭을 뒤에서 열었어요 (사용자가 보는 탭은 그대로).\n${info(done)}\n이 탭을 읽거나 누를 땐 tab: ${done.id} 를 꼭 넣으세요.`;
      return `열었어요\n${info(done)}\n이어서 chrome_read 로 읽으세요.`;
    }

    case 'chrome_scroll': {
      const tab = await pickTab(a.tab);
      const r = await execInFrame(tab, 0, pageScroll, [a.dy ?? 0, a.to || '']);
      const waitMs = Math.max(0, Math.min(2000, a.wait_ms != null ? Number(a.wait_ms) : 60));
      if (waitMs > 0) await sleep(waitMs);
      return r;
    }

    case 'chrome_batch': {
      const steps = Array.isArray(a.steps) ? a.steps : [];
      if (!steps.length) throw new Error('steps 배열이 필요해요.');
      if (steps.length > 20) throw new Error('chrome_batch 는 한 번에 최대 20단계까지 지원해요.');
      const delayMs = Math.max(0, Math.min(2000, a.delay_ms != null ? Number(a.delay_ms) : 40));
      const allowed = new Set(['chrome_click', 'chrome_type', 'chrome_scroll', 'chrome_read', 'chrome_open', 'chrome_tabs']);
      const log = [];
      for (let i = 0; i < steps.length; i++) {
        const st = steps[i] || {};
        const stepTool = String(st.tool || '');
        if (stepTool === 'chrome_batch') throw new Error(`[${i + 1}] 중첩 chrome_batch 는 지원하지 않아요.`);
        if (!allowed.has(stepTool)) throw new Error(`[${i + 1}] 지원하지 않는 도구: ${stepTool}`);
        const stepArgs = Object.assign({}, st.args || {});
        if (stepArgs.tab == null && a.tab != null) stepArgs.tab = a.tab;
        try {
          const res = await run(stepTool, stepArgs);
          const oneLine = String(res).replace(/\s+/g, ' ').trim();
          log.push(`[${i + 1}] ok (${stepTool}): ${oneLine.slice(0, 180)}`);
        } catch (err) {
          log.push(`[${i + 1}] error (${stepTool}): ${String((err && err.message) || err)}`);
          throw new Error(log.join('\n'));
        }
        if (delayMs > 0 && i < steps.length - 1) await sleep(delayMs);
      }
      return log.join('\n');
    }

    default:
      throw new Error('모르는 명령: ' + tool);
  }
}

// ───────── 페이지 안에서 실행되는 함수들 (밖의 변수를 쓰면 안 된다) ─────────

function pageReadFrame(find, maxChars, compact) {
  const isTop = window === window.top;
  // 숨겨진 트래커·미니 iframe 은 건너뛴다
  if (!isTop && (innerWidth < 40 || innerHeight < 24)) return { skip: true };

  const visible = (el) => {
    const r = el.getBoundingClientRect();
    if (r.width < 1 || r.height < 1) return false;
    const s = getComputedStyle(el);
    return s.visibility !== 'hidden' && s.display !== 'none' && s.opacity !== '0';
  };

  const sel = 'a[href],button,input:not([type=hidden]),textarea,select,summary,[role=button],[role=link],[role=tab],' +
    '[role=checkbox],[role=radio],[role=menuitem],[role=option],[role=switch],[role=combobox],[role=textbox],' +
    '[role=searchbox],[contenteditable=""],[contenteditable=true],[onclick]';

  // Light DOM + open Shadow DOM 재귀 탐색 (최대 깊이 8, 노드 상한 12000)
  const collectDeep = (root) => {
    const out = [];
    const seen = new Set();
    let visited = 0;
    const walk = (node, depth) => {
      if (!node || depth > 8 || visited > 12000) return;
      let matches = [];
      try { matches = node.querySelectorAll(sel); } catch {}
      for (const el of matches) {
        if (!seen.has(el)) { seen.add(el); out.push(el); }
      }
      let all = [];
      try { all = node.querySelectorAll('*'); } catch {}
      for (const el of all) {
        if (++visited > 12000) break;
        if (el.shadowRoot) walk(el.shadowRoot, depth + 1);
      }
    };
    walk(root, 0);
    return out;
  };

  const clean = (s) => (s || '').replace(/\s+/g, ' ').trim();
  const nameOf = (el) => clean(
    el.getAttribute('aria-label') || (el.labels && el.labels[0] && el.labels[0].innerText) ||
    el.getAttribute('placeholder') || el.getAttribute('title') || el.getAttribute('alt') ||
    el.innerText || (el.type !== 'password' ? el.value : '') || el.getAttribute('name') ||
    (el.querySelector && el.querySelector('img[alt]') && el.querySelector('img[alt]').alt) || '').slice(0, 80);

  let next = window.__aideNext || 1;
  const items = [];
  const fLower = find ? find.toLowerCase() : '';

  for (const el of collectDeep(document)) {
    if (!visible(el)) continue;
    let ref = el.getAttribute('data-aide-ref');
    if (!ref) { ref = String(next++); el.setAttribute('data-aide-ref', ref); }
    else { const n = Number(ref); if (n >= next) next = n + 1; }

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
    if (tag === 'a' && !compact) {
      const h = el.getAttribute('href') || '';
      if (!h.startsWith('javascript')) extra += ` → ${el.href.slice(0, 100)}`;
    }
    if (el.disabled || el.getAttribute('aria-disabled') === 'true') extra += ' (비활성)';
    const r = el.getBoundingClientRect();
    const inView = r.bottom >= 0 && r.top <= innerHeight && r.right >= 0 && r.left <= innerWidth;
    const isInput = tag === 'input' || tag === 'textarea' || tag === 'select' || el.isContentEditable
      || role === 'textbox' || role === 'searchbox' || role === 'combobox';
    const off = (!inView && !compact) ? ' (화면 밖)' : '';
    const desc = `${kind} "${nameOf(el)}"${extra}${off}`;
    if (fLower && !desc.toLowerCase().includes(fLower)) continue;
    items.push({ localRef: ref, desc, inView, isInput });
  }
  window.__aideNext = next;

  const main = document.querySelector('main, article, [role=main]');
  let text = ((main && main.innerText.length > 300 ? main : document.body) || {}).innerText || '';
  text = text.replace(/[ \t]+\n/g, '\n').replace(/\n{3,}/g, '\n\n').trim();
  if (fLower) {
    text = text.split('\n').filter((l) => l.toLowerCase().includes(fLower)).join('\n');
  }
  if (text.length > maxChars) text = text.slice(0, maxChars);

  const maxScroll = Math.max(0, document.documentElement.scrollHeight - innerHeight);
  return {
    skip: false,
    isTop,
    title: document.title || '',
    href: location.href,
    scrollY: Math.round(scrollY),
    maxScroll,
    text,
    items,
    maxRef: next - 1,
  };
}

async function pageClick(localRef) {
  const findDeep = (root, ref) => {
    const q = `[data-aide-ref="${ref}"]`;
    let visited = 0;
    const walk = (node, depth) => {
      if (!node || depth > 8 || visited > 12000) return null;
      try { const direct = node.querySelector(q); if (direct) return direct; } catch {}
      let all = [];
      try { all = node.querySelectorAll('*'); } catch {}
      for (const el of all) {
        if (++visited > 12000) break;
        if (el.shadowRoot) {
          const hit = walk(el.shadowRoot, depth + 1);
          if (hit) return hit;
        }
      }
      return null;
    };
    return walk(root, 0);
  };

  const showRipple = (el) => {
    try {
      const r = el.getBoundingClientRect();
      if (r.width < 1 || r.height < 1) return;
      const box = document.createElement('div');
      Object.assign(box.style, {
        position: 'fixed', left: `${r.left - 2}px`, top: `${r.top - 2}px`,
        width: `${r.width + 4}px`, height: `${r.height + 4}px`,
        borderRadius: '8px', border: '2px solid rgba(84, 204, 217, 0.92)',
        background: 'rgba(115, 165, 240, 0.12)', pointerEvents: 'none',
        zIndex: '2147483647', boxSizing: 'border-box',
      });
      const ring = document.createElement('div');
      const cx = r.left + r.width / 2, cy = r.top + r.height / 2;
      Object.assign(ring.style, {
        position: 'fixed', left: `${cx - 18}px`, top: `${cy - 18}px`,
        width: '36px', height: '36px', borderRadius: '50%',
        border: '2.5px solid #54CCD9', boxShadow: '0 0 12px rgba(143, 120, 245, 0.7)',
        pointerEvents: 'none', zIndex: '2147483647', boxSizing: 'border-box',
      });
      document.documentElement.appendChild(box);
      document.documentElement.appendChild(ring);
      box.animate([{ opacity: 0 }, { opacity: 1, offset: 0.2 }, { opacity: 0 }], { duration: 480, easing: 'ease-out' });
      ring.animate([
        { transform: 'scale(0.25)', opacity: 0.95, borderColor: '#54CCD9' },
        { transform: 'scale(1.65)', opacity: 0, borderColor: '#F585C2' }
      ], { duration: 460, easing: 'cubic-bezier(0.16, 1, 0.3, 1)' });
      setTimeout(() => { box.remove(); ring.remove(); }, 520);
    } catch {}
  };

  const snapDialogs = () => {
    const out = new Set();
    try {
      for (const d of document.querySelectorAll('[role=dialog],[role=alertdialog],dialog[open],[aria-modal=true],[role=alert]')) {
        const r = d.getBoundingClientRect();
        if (r.width > 1 && r.height > 1) out.add(d);
      }
    } catch {}
    return out;
  };

  const el = findDeep(document, localRef);
  if (!el) return { ok: false, msg: `[${localRef}] 요소가 없어요 (페이지가 바뀌었을 수 있어요). chrome_read 로 다시 읽으세요.` };
  const name = (el.innerText || el.getAttribute('aria-label') || el.value || '').replace(/\s+/g, ' ').trim().slice(0, 40);
  if (el.tagName === 'A' && el.target === '_blank' && /^https?:/.test(el.href)) {
    showRipple(el);
    return { ok: true, msg: `[${localRef}] "${name}" 링크`, newTab: el.href };
  }

  const r0 = el.getBoundingClientRect();
  if (r0.bottom < 0 || r0.top > innerHeight || r0.right < 0 || r0.left > innerWidth) {
    el.scrollIntoView({ block: 'center', inline: 'center' });
  }
  const beforeDialogs = snapDialogs();
  showRipple(el);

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

  // SPA/모달 반응 45ms 마이크로 대기 후 새로 뜬 모달·알림 요약
  await new Promise((res) => setTimeout(res, 45));
  let delta = '';
  try {
    const afterDialogs = snapDialogs();
    const fresh = [...afterDialogs].filter((d) => !beforeDialogs.has(d));
    if (fresh.length) {
      const notes = [];
      let next = window.__aideNext || 1;
      for (const d of fresh.slice(0, 2)) {
        const clean = (s) => (s || '').replace(/\s+/g, ' ').trim();
        const headline = clean(d.getAttribute('aria-label') || d.innerText).slice(0, 80);
        const btns = [];
        if (window === window.top) {
          for (const b of d.querySelectorAll('button,a[href],input:not([type=hidden]),[role=button]')) {
            const br = b.getBoundingClientRect();
            if (br.width < 1 || br.height < 1) continue;
            let ref = b.getAttribute('data-aide-ref');
            if (!ref) { ref = String(next++); b.setAttribute('data-aide-ref', ref); }
            const bn = clean(b.getAttribute('aria-label') || b.innerText || b.placeholder || b.value).slice(0, 30);
            btns.push(`[${ref}] ${b.tagName.toLowerCase()} "${bn}"`);
            if (btns.length >= 6) break;
          }
        }
        notes.push(`새 창/알림: "${headline}"${btns.length ? ' → ' + btns.join(' | ') : ''}`);
      }
      window.__aideNext = next;
      delta = notes.join('\n');
    }
  } catch {}
  return { ok: true, msg: `[${localRef}] "${name}" 눌렀어요`, delta };
}

async function pageType(localRef, text, submit, append) {
  const findDeep = (root, ref) => {
    const q = `[data-aide-ref="${ref}"]`;
    let visited = 0;
    const walk = (node, depth) => {
      if (!node || depth > 8 || visited > 12000) return null;
      try { const direct = node.querySelector(q); if (direct) return direct; } catch {}
      let all = [];
      try { all = node.querySelectorAll('*'); } catch {}
      for (const el of all) {
        if (++visited > 12000) break;
        if (el.shadowRoot) {
          const hit = walk(el.shadowRoot, depth + 1);
          if (hit) return hit;
        }
      }
      return null;
    };
    return walk(root, 0);
  };

  const showRipple = (el) => {
    try {
      const r = el.getBoundingClientRect();
      if (r.width < 1 || r.height < 1) return;
      const box = document.createElement('div');
      Object.assign(box.style, {
        position: 'fixed', left: `${r.left - 2}px`, top: `${r.top - 2}px`,
        width: `${r.width + 4}px`, height: `${r.height + 4}px`,
        borderRadius: '8px', border: '2px solid rgba(143, 120, 245, 0.9)',
        background: 'rgba(143, 120, 245, 0.10)', pointerEvents: 'none',
        zIndex: '2147483647', boxSizing: 'border-box',
      });
      document.documentElement.appendChild(box);
      box.animate([{ opacity: 0 }, { opacity: 1, offset: 0.2 }, { opacity: 0 }], { duration: 480, easing: 'ease-out' });
      setTimeout(() => box.remove(), 520);
    } catch {}
  };

  const el = findDeep(document, localRef);
  if (!el) return { ok: false, msg: `[${localRef}] 요소가 없어요. chrome_read 로 다시 읽으세요.` };
  const r0 = el.getBoundingClientRect();
  if (r0.bottom < 0 || r0.top > innerHeight) el.scrollIntoView({ block: 'center' });
  if (el.focus) el.focus();
  showRipple(el);

  const tag = el.tagName.toLowerCase();
  if (tag === 'select') {
    const opts = [...el.options];
    const opt = opts.find((o) => o.text.trim() === text || o.value === text) ||
      opts.find((o) => o.text.toLowerCase().includes(text.toLowerCase()));
    if (!opt) return { ok: false, msg: `선택지에 "${text}" 가 없어요.` };
    el.value = opt.value;
    el.dispatchEvent(new Event('input', { bubbles: true }));
    el.dispatchEvent(new Event('change', { bubbles: true }));
    return { ok: true, msg: `[${localRef}] "${opt.text.trim()}" 골랐어요` };
  }
  if (el.isContentEditable) {
    // Discord(Slate.js)·Slack·Notion 등 리치 에디터: 커서 선택을 확실히 내부에 둔 뒤 입력
    try {
      const sel = window.getSelection();
      if (sel && (!sel.anchorNode || !el.contains(sel.anchorNode))) {
        const range = document.createRange();
        range.selectNodeContents(el);
        if (append) range.collapse(false);
        sel.removeAllRanges();
        sel.addRange(range);
      }
    } catch {}
    if (!append) document.execCommand('selectAll', false);
    const inserted = document.execCommand('insertText', false, text);
    if (!inserted) {
      el.textContent = append ? (el.textContent || '') + text : text;
      el.dispatchEvent(new InputEvent('input', { bubbles: true, composed: true, inputType: 'insertText', data: text }));
    }
    // Slate.js / React 비동기 모델 반영 대기 (0ms 직후 Enter 보내면 빈 상태로 간주돼 무시됨)
    if (submit) await new Promise((res) => setTimeout(res, 70));
  } else if (tag === 'input' || tag === 'textarea') {
    const proto = tag === 'input' ? HTMLInputElement.prototype : HTMLTextAreaElement.prototype;
    Object.getOwnPropertyDescriptor(proto, 'value').set.call(el, append ? el.value + text : text);
    el.dispatchEvent(new Event('input', { bubbles: true }));
    el.dispatchEvent(new Event('change', { bubbles: true }));
  } else {
    return { ok: false, msg: `[${localRef}] 은 입력칸이 아니에요.` };
  }
  let delta = '';
  let submitConfirmed = true;
  if (submit) {
    const readVal = () => (el.isContentEditable ? (el.innerText || el.textContent || '') : (el.value || '')).trim();
    const beforeSubmit = readVal();
    const k = {
      key: 'Enter', code: 'Enter', keyCode: 13, which: 13, charCode: 13,
      bubbles: true, cancelable: true, composed: true, view: window,
    };
    const notHandled = el.dispatchEvent(new KeyboardEvent('keydown', k));
    el.dispatchEvent(new KeyboardEvent('keypress', k));
    el.dispatchEvent(new KeyboardEvent('keyup', k));
    if (!el.isContentEditable && notHandled && el.form) {
      if (el.form.requestSubmit) el.form.requestSubmit(); else el.form.submit();
    }
    await new Promise((res) => setTimeout(res, 90));

    // contenteditable(Discord 등)에서 Enter 로 안 비워졌으면 beforeinput / 전송 버튼 폴백 시도 후 실제 전송 여부 확인
    if (el.isContentEditable && beforeSubmit.length > 0 && readVal() === beforeSubmit) {
      el.dispatchEvent(new InputEvent('beforeinput', { inputType: 'insertParagraph', bubbles: true, cancelable: true, composed: true }));
      await new Promise((res) => setTimeout(res, 75));
      if (readVal() === beforeSubmit) {
        const scope = el.closest('form, [role=region], main') || el.parentElement;
        const sendBtn = scope && [...scope.querySelectorAll('button,[role=button]')].find((b) => {
          const r = b.getBoundingClientRect();
          if (r.width < 1 || r.height < 1 || b.disabled) return false;
          if (b.type === 'submit') return true;
          const lbl = (b.getAttribute('aria-label') || b.innerText || '').trim();
          return /^(전송|보내기|send|submit)\b/i.test(lbl);
        });
        if (sendBtn) {
          sendBtn.click();
          await new Promise((res) => setTimeout(res, 80));
        }
      }
      if (readVal() === beforeSubmit) submitConfirmed = false;
    }

    try {
      const alert = document.querySelector('[role=alert],[role=alertdialog]');
      if (alert) {
        const ar = alert.getBoundingClientRect();
        if (ar.width > 1 && ar.height > 1) {
          delta = `알림: "${(alert.innerText || '').replace(/\s+/g, ' ').trim().slice(0, 100)}"`;
        }
      }
    } catch {}
  }
  if (submit && !submitConfirmed) {
    return {
      ok: true,
      msg: `[${localRef}] 에 입력했지만 페이지가 합성 Enter 를 무시해 아직 전송되지 않았어요. 전송 버튼을 chrome_click 하거나 필요 시 mac_hotkey(return) 으로 보내세요.`,
      delta,
    };
  }
  return { ok: true, msg: `[${localRef}] 에 입력했어요${submit ? ' (Enter)' : ''}`, delta };
}

function pageScroll(dy, to) {
  if (to === 'top') window.scrollTo(0, 0);
  else if (to === 'bottom') window.scrollTo(0, document.documentElement.scrollHeight);
  else window.scrollBy(0, Number(dy) || innerHeight * 0.8);
  const maxScroll = Math.max(0, document.documentElement.scrollHeight - innerHeight);
  return `스크롤: ${Math.round(scrollY)}/${maxScroll}`;
}
