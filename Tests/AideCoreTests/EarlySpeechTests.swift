import Testing
@testable import AideCore

@MainActor @Suite struct EarlySpeechTests {
    @Test func speaksFirstSentenceBeforeTurnEnds() {
        let h = Harness(); h.ask()
        h.b.emit(.textDelta("맨 앞은 크롬이에요. 유튜"))
        #expect(h.speaker.spoken == ["맨 앞은 크롬이에요."])
    }
    @Test func shortAnswerSecondSentenceAtEnd() {
        let h = Harness(); h.ask()
        h.b.emit(.textDelta("맨 앞은 크롬이에요. 유튜"))
        h.b.emit(.textDelta("브가 열려 있어요."))
        h.b.emit(.turnFinished)
        #expect(h.speaker.spoken == ["맨 앞은 크롬이에요.", "유튜브가 열려 있어요."])
    }
    @Test func longAnswerReadsAll() {
        let h = Harness(); h.ask()
        h.b.emit(.textDelta("하나예요. 둘이에요. 셋이에요."))
        #expect(h.speaker.spoken == ["하나예요.", "둘이에요.", "셋이에요."])
        h.b.emit(.turnFinished)
        #expect(h.speaker.spoken == ["하나예요.", "둘이에요.", "셋이에요."])   // 중복 없음
    }
    @Test func decimalAtChunkEndNotSpokenEarly() {
        let h = Harness(); h.ask()
        h.b.emit(.textDelta("값은 3."))
        #expect(h.speaker.spoken.isEmpty)
        h.b.emit(.textDelta("14예요."))
        #expect(h.speaker.spoken == ["값은 3.14예요."])
    }
    @Test func noTerminatorSpokenAtEnd() {
        let h = Harness(); h.ask()
        h.b.emit(.textDelta("크롬"))
        #expect(h.speaker.spoken.isEmpty)
        h.b.emit(.turnFinished)
        #expect(h.speaker.spoken == ["크롬"])
    }
    @Test func interimThenFinalMessage() {
        let h = Harness(); h.ask()
        h.b.emit(.messageStarted); h.b.emit(.textDelta("확인해 볼게요."))
        h.b.emit(.toolUse(name: "list_windows"))
        h.b.emit(.messageStarted); h.b.emit(.textDelta("크롬이에요."))
        h.b.emit(.turnFinished)
        #expect(h.speaker.spoken == ["확인해 볼게요.", "크롬이에요."])
    }
    @Test func markdownStrippedEarly() {
        let h = Harness(); h.ask()
        h.b.emit(.textDelta("**크롬**이에요. 그"))
        #expect(h.speaker.spoken == ["크롬이에요."])
    }
}
