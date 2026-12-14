// "하이 에이드" 상시 듣기: 마이크 소리에서 말한 부분만 잘라 낸다 (맥 VoiceActivityGate 와 같은 생각 —
// 주변 소리 크기를 따라가는 문턱, 앞 0.85초 여유, 말 끝 0.8초 조용하면 끝). 잘린 것만 받아쓰기로 → 평소엔 CPU 거의 안 씀.
(function (root) {
  class SpeechSegmenter {
    constructor(o = {}) {
      this.rate = o.rate || 16000;
      this.minThreshold = o.minThreshold || 0.012;
      this.floorMultiplier = o.floorMultiplier || 2.5;
      this.preRoll = o.preRoll || 0.85;
      this.endSilence = o.endSilence || 0.8;
      this.minSpeech = o.minSpeech || 0.35;
      this.maxSeconds = o.maxSeconds || 20;
      this.floor = 0.005;
      this.reset();
    }
    reset() { this.pre = []; this.preLen = 0; this.active = null; this.loudRun = 0; }

    get threshold() { return Math.max(this.minThreshold, this.floor * this.floorMultiplier); }

    /** 소리 조각 하나(Float32, 보통 0.1초 안팎) → 말 한 덩어리가 끝났으면 { samples, peak, seconds } */
    feed(chunk) {
      let sum = 0, pk = 0;
      for (let i = 0; i < chunk.length; i++) { sum += chunk[i] * chunk[i]; const a = Math.abs(chunk[i]); if (a > pk) pk = a; }
      const rms = Math.sqrt(sum / chunk.length), dur = chunk.length / this.rate;
      const loud = rms > this.threshold;
      // 바닥 소리: 내려갈 땐 빨리, 올라갈 땐 천천히 (말소리에 끌려 올라가지 않게, 선풍기처럼 계속 나는 소리엔 몇 초 안에 맞춤)
      const k = rms < this.floor ? Math.min(1, dur / 0.5) : Math.min(1, dur / (this.active ? 8 : 3));
      this.floor += (rms - this.floor) * k;

      if (!this.active) {
        this.pre.push(chunk); this.preLen += chunk.length;
        while (this.pre.length > 1 && this.preLen - this.pre[0].length >= this.preRoll * this.rate) this.preLen -= this.pre.shift().length;
        this.loudRun = loud ? this.loudRun + dur : 0;
        if (this.loudRun >= 0.2) { this.active = { chunks: this.pre, len: this.preLen, speech: this.loudRun, quiet: 0, peak: pk }; this.pre = []; this.preLen = 0; }
        return null;
      }
      const a = this.active;
      a.chunks.push(chunk); a.len += chunk.length; a.peak = Math.max(a.peak, pk);
      if (loud) { a.speech += dur; a.quiet = 0; } else a.quiet += dur;
      const tooLong = a.len / this.rate >= this.maxSeconds;
      if (a.quiet < this.endSilence && !tooLong) return null;
      this.active = null; this.loudRun = 0;
      if (a.speech < this.minSpeech) return null;
      if (a.peak < Math.max(0.04, this.floor * 4)) return null;   // 바닥 소리와 별로 안 다르면 말이 아님
      const samples = new Float32Array(a.len);
      let o = 0; for (const c of a.chunks) { samples.set(c, o); o += c.length; }
      return { samples, peak: a.peak, seconds: a.len / this.rate };
    }
  }
  if (typeof module !== 'undefined') module.exports = { SpeechSegmenter }; else root.SpeechSegmenter = SpeechSegmenter;
})(this);
