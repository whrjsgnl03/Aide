import Testing
@testable import AideCore

@MainActor @Suite struct TurnEndTests {
    @Test func turnEndReportedOnFinishErrorAndInterrupt() {
        let h = Harness()
        var ends = 0
        h.c.onTurnEnded = { ends += 1 }
        h.ask(); h.b.emit(.turnFinished)
        h.ask(); h.b.emit(.error("x"))
        h.ask(); h.c.escapePressed()
        #expect(ends == 3)
    }
    @Test(.enabled(if: isMac)) func targetPassedToPrompt() {
        let h = Harness(); h.c.warmUp()
        h.c.listeningStarted()
        h.c.finalTranscript("눌러줘", frontApp: "Safari", windowTitle: "위키", pid: 7, windowId: 8)
        #expect(h.b.sent.first?.contains("window_id 8") == true)
    }
}
