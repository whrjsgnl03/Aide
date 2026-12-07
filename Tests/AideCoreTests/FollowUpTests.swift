import Foundation
import Testing
@testable import AideCore

@Suite struct FollowUpTests {
    @Test func questionAtEnd() {
        #expect(FollowUp.asksBack("다 채웠어요. 제출할까요?"))
        #expect(FollowUp.asksBack("Should I submit it?"))
        #expect(FollowUp.asksBack("어느 파일이요？"))
        #expect(FollowUp.asksBack("눌러 드릴까요? 😊"))
        #expect(FollowUp.asksBack("**지울까요?**  \n"))
        #expect(FollowUp.asksBack("“이걸로 할까요?”"))
    }
    @Test func notAQuestion() {
        #expect(!FollowUp.asksBack("다 했어요."))
        #expect(!FollowUp.asksBack("왜냐고요? 캐시 때문이에요."))   // 중간에만 물음표
        #expect(!FollowUp.asksBack(""))
        #expect(!FollowUp.asksBack("  \n"))
    }
}

@Suite struct ReplyCaptureTests {
    @Test func replyIsSubmittedAfterSilence() {
        var m = WakeSessionStateMachine()
        m.beginCapture(at: 0)
        #expect(m.isCapturing)
        #expect(m.transcriptUpdated("응 제출해 줘", at: 1.0) == [.partialQuestion("응 제출해 줘")])
        #expect(m.tick(at: 2.0).isEmpty)
        #expect(m.tick(at: 2.5) == [.submit("응 제출해 줘")])
        #expect(!m.isCapturing)
    }
    @Test func silenceClosesQuietly() {
        var m = WakeSessionStateMachine()
        m.beginCapture(at: 10)
        #expect(m.tick(at: 15).isEmpty)
        #expect(m.tick(at: 16.1) == [.timeoutCancelled])
    }
    @Test func earlyRecognitionEndKeepsListening() {
        var m = WakeSessionStateMachine()
        m.beginCapture(at: 0)
        #expect(m.recognitionEnded(finalText: "", at: 1) == [.restartCaptureRecognition])
        #expect(m.transcriptUpdated("아니", at: 2) == [.partialQuestion("아니")])
    }
}

@MainActor @Suite struct VoiceAnswerHookTests {
    @Test func voiceTurnReportsAnswer() {
        let h = Harness(); var got: [String] = []
        h.c.onVoiceAnswer = { got.append($0) }
        h.ask(); h.b.emit(.textDelta("제출할까요?")); h.b.emit(.turnFinished)
        #expect(got == ["제출할까요?"])
    }
    @Test func typedTurnDoesNot() {
        let h = Harness(); var got: [String] = []
        h.c.onVoiceAnswer = { got.append($0) }
        h.c.openTextMode()
        h.c.submitTyped("이거 뭐야", frontApp: nil, windowTitle: nil)
        h.b.emit(.textDelta("제출할까요?")); h.b.emit(.turnFinished)
        #expect(got.isEmpty)
    }
    @Test func keepDrawingsOnReply() {
        let h = Harness(); var cleared = 0
        h.c.onClearDrawings = { cleared += 1 }
        h.c.listeningStarted(keepDrawings: true)
        #expect(cleared == 0)
        h.c.listeningStarted()
        #expect(cleared == 1)
    }
}
