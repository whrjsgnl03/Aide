import Testing
@testable import AideCore

@Suite struct ComboTapDetectorTests {
    @Test func tapOptionCommandFires() {
        var d = ComboTapDetector()
        #expect(d.flagsChanged(option: true, command: false, others: false) == false)
        #expect(d.flagsChanged(option: true, command: true, others: false) == false)
        #expect(d.flagsChanged(option: false, command: true, others: false) == false)
        #expect(d.flagsChanged(option: false, command: false, others: false) == true)
    }
    @Test func shortcutWithKeyDoesNotFire() {
        var d = ComboTapDetector()
        _ = d.flagsChanged(option: true, command: true, others: false)
        d.keyDown()
        #expect(d.flagsChanged(option: false, command: false, others: false) == false)
    }
    @Test func withShiftDoesNotFire() {
        var d = ComboTapDetector()
        _ = d.flagsChanged(option: true, command: true, others: false)
        _ = d.flagsChanged(option: true, command: true, others: true)
        #expect(d.flagsChanged(option: false, command: false, others: false) == false)
    }
    @Test func clickDoesNotFire() {
        var d = ComboTapDetector()
        _ = d.flagsChanged(option: true, command: true, others: false)
        d.mouseDown()
        #expect(d.flagsChanged(option: false, command: false, others: false) == false)
    }
    @Test func optionAloneDoesNotFire() {
        var d = ComboTapDetector()
        _ = d.flagsChanged(option: true, command: false, others: false)
        #expect(d.flagsChanged(option: false, command: false, others: false) == false)
    }
    @Test func resetsAfterFiring() {
        var d = ComboTapDetector()
        _ = d.flagsChanged(option: true, command: true, others: false)
        _ = d.flagsChanged(option: false, command: false, others: false)
        _ = d.flagsChanged(option: true, command: false, others: false)
        #expect(d.flagsChanged(option: false, command: false, others: false) == false)
    }
}

@MainActor @Suite struct TypingSessionTests {
    @Test func typingFlow() {
        let h = Harness(); h.c.warmUp()
        h.c.startTyping()
        #expect(h.c.phase == .typing)
        h.c.submitTyped("이거 뭐야", frontApp: "Safari", windowTitle: nil)
        #expect(h.b.sent.count == 1)
        #expect(h.c.userText == "이거 뭐야")
        #expect(h.c.phase == .thinking)
    }
    @Test func typingWhileBusyInterrupts() {
        let h = Harness(); h.ask()
        h.c.startTyping()
        #expect(h.b.interruptCount == 1)
        #expect(h.speaker.stopCount >= 1)
        #expect(h.c.phase == .typing)
    }
    @Test func cancelTypingHides() {
        let h = Harness(); h.c.warmUp()
        h.c.startTyping(); h.c.cancelTyping()
        #expect(h.c.phase == .hidden)
    }
    @Test func emptySubmitHides() {
        let h = Harness(); h.c.warmUp()
        h.c.startTyping(); h.c.submitTyped("   ", frontApp: nil, windowTitle: nil)
        #expect(h.c.phase == .typing)   // 텍스트 창은 ✕ 로만 닫히므로 입력 상태로 남는다
        #expect(h.b.sent.isEmpty)
    }
    @Test func typedAnswerIsNotSpoken() {
        // 텍스트로 물었으면 조용한 상황일 가능성이 높다 → 읽지 않음
        let h = Harness(); h.c.warmUp()
        h.c.startTyping(); h.c.submitTyped("질문", frontApp: nil, windowTitle: nil)
        h.b.emit(.textDelta("답이에요.")); h.b.emit(.turnFinished)
        #expect(h.speaker.spoken.isEmpty)
    }
}
