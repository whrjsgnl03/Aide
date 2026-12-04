import Testing
@testable import AideCore

@Suite struct NewConversationCommandTests {
    @Test func matchesCommands() {
        for t in ["새 대화", "새대화", "새 대화.", "새 대화 시작", "새 대화 시작해 줘", "대화 초기화", "처음부터 다시", "새 대화 해줘"] {
            #expect(NewConversationCommand.matches(t), "\(t)")
        }
    }
    @Test func ignoresNormalQuestions() {
        for t in ["새 대화창 여는 법 알려줘", "이 화면에서 새 대화 버튼이 어디 있어?", "대화가 뭐야", "카톡에서 새 대화 만들어줘"] {
            #expect(!NewConversationCommand.matches(t), "\(t)")
        }
    }
}

@MainActor @Suite struct NewConversationFlowTests {
    @Test func spokenCommandStartsNewConversation() {
        let h = Harness(); h.ask(); h.b.emit(.session("abc")); h.b.emit(.turnFinished)
        h.c.listeningStarted()
        h.c.finalTranscript("새 대화", frontApp: nil, windowTitle: nil)
        #expect(h.backends.count == 2)                 // 새로 띄움
        #expect(h.backends[0].sent.count == 1)         // 명령은 AI에 보내지 않음
        #expect(h.backends[1].sent.isEmpty)
        #expect(h.saved.last == .some(nil))
        #expect(h.c.phase == .answered)
        #expect(h.c.answerText == "새 대화를 시작했어요.")
        #expect(h.speaker.spoken.last == "새 대화를 시작했어요.")
    }
    @Test func typedCommandWorksSilently() {
        let h = Harness(); h.c.warmUp()
        h.c.startTyping(); h.c.submitTyped("새 대화", frontApp: nil, windowTitle: nil)
        #expect(h.backends.count == 2)
        #expect(h.c.answerText == "새 대화를 시작했어요.")
        #expect(h.speaker.spoken.isEmpty)
    }
}
