// 윈도우 가상 데스크톱: 숨겨 둔 창은 처음 만든 데스크톱에 묶여 있어서, 다른 데스크톱에서 단축키를 누르면
// 데스크톱 1 에 뜬다. 띄우기 전에 "지금 데스크톱에 있나?"를 키 감시 도우미(aide-win --keys)에게 묻고,
// 아니면 창을 새로 만든다(새 창은 지금 데스크톱에 생김). 남의 창은 옮길 수 없어서(윈도우 규칙) 새로 만든다.

/** BrowserWindow 의 HWND 를 10진수 문자열로 */
function hwndOf(w) {
  const b = w.getNativeWindowHandle();
  return (b.length >= 8 ? b.readBigUInt64LE(0) : BigInt(b.readUInt32LE(0))).toString();
}

class DeskQuery {
  /** helper(): { write(line) } 또는 null — 지금 살아 있는 도우미의 표준입력 */
  constructor(helper, { timeoutMs = 400 } = {}) {
    this.helper = helper; this.timeoutMs = timeoutMs; this.next = 1; this.waiting = new Map();
  }
  /** 지금 데스크톱에 있으면 true. 모르면(도우미 없음·늦음·오류) true — 예전처럼 그냥 띄운다 */
  here(hwnd) {
    const h = this.helper();
    if (!h) return Promise.resolve(true);
    const id = this.next++;
    return new Promise(resolve => {
      const t = setTimeout(() => { this.waiting.delete(id); resolve(true); }, this.timeoutMs);
      this.waiting.set(id, v => { clearTimeout(t); resolve(v); });
      try { h.write(`desk ${id} ${hwnd}\n`); } catch { this.waiting.get(id)(true); this.waiting.delete(id); }
    });
  }
  /** 도우미가 보낸 {"e":"desk","id":n,"here":bool} */
  onLine(ev) {
    const f = this.waiting.get(ev.id);
    if (!f) return;
    this.waiting.delete(ev.id);
    f(ev.here !== false);
  }
}

module.exports = { DeskQuery, hwndOf };
