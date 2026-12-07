import Testing
@testable import AideCore

@Suite struct ComboTapDetectorTests {
    @Test func opensImmediatelyOnPress() {
        var d = ComboTapDetector()
        #expect(d.flagsChanged(option: true, command: false, others: false) == .none)
        #expect(d.flagsChanged(option: true, command: true, others: false) == .pressed)   // 누르는 순간
        #expect(d.flagsChanged(option: false, command: true, others: false) == .none)
        #expect(d.flagsChanged(option: false, command: false, others: false) == .released) // 다 떼면 입력 시작
    }
    @Test func shortcutKeyCancels() {
        var d = ComboTapDetector()
        _ = d.flagsChanged(option: true, command: true, others: false)
        #expect(d.keyDown() == .cancelled)          // ⌥⌘+문자 = 다른 앱 단축키
        #expect(d.flagsChanged(option: false, command: false, others: false) == .none)
    }
    @Test func shiftCancels() {
        var d = ComboTapDetector()
        _ = d.flagsChanged(option: true, command: true, others: false)
        #expect(d.flagsChanged(option: true, command: true, others: true) == .cancelled)
        #expect(d.flagsChanged(option: false, command: false, others: false) == .none)
    }
    @Test func clickCancels() {
        var d = ComboTapDetector()
        _ = d.flagsChanged(option: true, command: true, others: false)
        #expect(d.mouseDown() == .cancelled)
    }
    @Test func optionAloneDoesNothing() {
        var d = ComboTapDetector()
        _ = d.flagsChanged(option: true, command: false, others: false)
        #expect(d.flagsChanged(option: false, command: false, others: false) == .none)
    }
    @Test func keyWithoutComboDoesNothing() {
        var d = ComboTapDetector()
        #expect(d.keyDown() == .none)
    }
    @Test func shiftFirstThenComboDoesNotOpen() {
        var d = ComboTapDetector()
        _ = d.flagsChanged(option: false, command: false, others: true)
        #expect(d.flagsChanged(option: true, command: true, others: true) == .none)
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
    @Test func typedAnswerIsSpoken() {
        // 글로 물어도 읽어 준다 (조용히 하려면 창의 음소거 = speakAnswers 끔)
        let h = Harness(); h.c.warmUp()
        h.c.startTyping(); h.c.submitTyped("질문", frontApp: nil, windowTitle: nil)
        h.b.emit(.textDelta("답이에요.")); h.b.emit(.turnFinished)
        #expect(h.speaker.spoken == ["답이에요."])
    }
}
