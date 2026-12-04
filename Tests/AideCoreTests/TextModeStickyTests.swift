import Testing
@testable import AideCore

@MainActor @Suite struct TextModeStickyTests {
    @Test func startTypingOpensTextMode() {
        let h = Harness(); h.c.warmUp()
        h.c.startTyping()
        #expect(h.c.textMode)
    }
    @Test func textModeStaysOpenAfterAnswer() {
        let h = Harness(); h.c.warmUp()
        h.c.startTyping(); h.c.submitTyped("질문", frontApp: nil, windowTitle: nil)
        h.b.emit(.textDelta("답이에요.")); h.b.emit(.turnFinished)
        #expect(h.c.textMode)
        #expect(h.c.phase == .answered)
    }
    @Test func followUpWhileBusyInterruptsAndSends() {
        let h = Harness(); h.c.warmUp()
        h.c.startTyping(); h.c.submitTyped("첫 질문", frontApp: nil, windowTitle: nil)
        h.c.submitTyped("다른 질문", frontApp: nil, windowTitle: nil)
        #expect(h.b.interruptCount == 1)
        #expect(h.b.sent.count == 2)
        #expect(h.c.phase == .thinking)
    }
    @Test func closeTextModeHidesAndStops() {
        let h = Harness(); h.c.warmUp()
        h.c.startTyping(); h.c.submitTyped("질문", frontApp: nil, windowTitle: nil)
        h.c.closeTextMode()
        #expect(!h.c.textMode)
        #expect(h.c.phase == .hidden)
        #expect(h.b.interruptCount == 1)
    }
    @Test func voiceTurnDoesNotOpenTextMode() {
        let h = Harness(); h.ask()
        #expect(!h.c.textMode)
    }
}

@MainActor @Suite struct TextModeNeverHidesTests {
    @Test func escapeBeforeAnswerKeepsTextWindow() {
        let h = Harness(); h.c.warmUp()
        h.c.startTyping(); h.c.submitTyped("질문", frontApp: nil, windowTitle: nil)
        h.c.escapePressed()
        #expect(h.c.textMode)
        #expect(h.c.phase != .hidden)
    }
    @Test func cancelledVoiceHoldKeepsTextWindow() {
        let h = Harness(); h.c.warmUp()
        h.c.openTextMode()
        h.c.listeningStarted(); h.c.cancelListening()
        #expect(h.c.phase != .hidden)
    }
}
