// 말하기 키 길게 누르기 판정 — 맥 AideCore/OptionHoldDetector 와 같은 규칙. 시간은 호출자가 넘긴다(시험 가능).
// 입력: aide-win --keys 가 보내는 {e:'down'|'up'|'other'|'esc'}. 출력: arm(마이크 미리 켜기) / disarm / began / ended / cancelled / esc
const KEYS = { Alt: 0xA4, RightCtrl: 0xA3, RightShift: 0xA1, LeftCtrl: 0xA2 };

class HoldDetector {
  constructor(thresholdMs = 400) { this.threshold = thresholdMs; this.state = 'idle'; this.deadlineAt = null; }

  feed(ev, t) {
    const out = [];
    switch (ev.e) {
      case 'down':
        if (this.state === 'idle') {
          this.state = 'pending'; this.deadlineAt = t + this.threshold;
          out.push({ type: 'arm', fg: ev.fg, at: this.deadlineAt });
        }
        break;
      case 'up':
        if (this.state === 'pending') out.push({ type: 'disarm' });
        if (this.state === 'holding') out.push({ type: 'ended' });
        this.state = 'idle'; this.deadlineAt = null;
        break;
      case 'other': case 'esc':
        if (this.state === 'pending') { this.state = 'invalid'; this.deadlineAt = null; out.push({ type: 'disarm' }); }
        if (this.state === 'holding') { this.state = 'invalid'; out.push({ type: 'cancelled' }); }
        if (ev.e === 'esc') out.push({ type: 'esc' });
        break;
    }
    return out;
  }

  deadline(t) {
    if (this.state === 'pending' && this.deadlineAt !== null && t >= this.deadlineAt) {
      this.state = 'holding'; this.deadlineAt = null;
      return [{ type: 'began' }];
    }
    return [];
  }
}

module.exports = { HoldDetector, KEYS };
