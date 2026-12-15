import Foundation
import Testing
@testable import AideCore

final class FakeBackend: AgentBackend {
    var onEvent: ((AgentEvent) -> Void)?
    var started = 0, interruptCount = 0, stopCount = 0
    var sent: [String] = []
    var images: [URL?] = []
    var sendError: Error?
    var interruptEndsProcess = false
    func start() throws { started += 1 }
    func send(_ userTurn: String) throws { try send(userTurn, image: nil) }
    func send(_ userTurn: String, image: URL?) throws { if let e = sendError { throw e }; sent.append(userTurn); images.append(image) }
    func interrupt() { interruptCount += 1 }
    func stop() { stopCount += 1 }
    func emit(_ e: AgentEvent) { onEvent?(e) }
}
final class FakeSpeaker: Speaker {
    var spoken: [String] = []; var stopCount = 0
    func speak(_ text: String) { spoken.append(text) }
    func stop() { stopCount += 1 }
}
struct Boom: LocalizedError { var errorDescription: String? { "터졌어요" } }

@MainActor
final class Harness {
    var backends: [FakeBackend] = []
    let speaker = FakeSpeaker()
    var speak = true
    var clock = Date(timeIntervalSince1970: 0)
    var saved: [String?] = []
    lazy var c = SessionController(makeBackend: { [unowned self] in let b = FakeBackend(); self.backends.append(b); return b },
                                   speaker: speaker, speakAnswers: { [unowned self] in self.speak }, now: { [unowned self] in self.clock },
                                   saveSession: { [unowned self] in self.saved.append($0) })
    var b: FakeBackend { backends.last! }
    func ask(_ s: String = "이거 뭐야") { c.listeningStarted(); c.finalTranscript(s, frontApp: "Safari", windowTitle: nil) }
}

@MainActor @Suite struct SessionControllerTests {
    @Test func fullTurn() {
        let h = Harness(); h.c.warmUp()
        h.c.listeningStarted()
        #expect(h.c.phase == .listening)
        h.c.finalTranscript("이거 뭐야", frontApp: "Safari", windowTitle: nil)
        #expect(h.b.sent.count == 1)
        #expect(h.c.phase == .thinking)
        h.b.emit(.toolUse(name: "get_window_state")); #expect(h.c.phase == .looking)
        h.b.emit(.toolUse(name: "click")); #expect(h.c.phase == .working)
        h.b.emit(.textDelta("BST예요.")); #expect(h.c.answerText == "BST예요.")
        h.b.emit(.turnFinished)
        #expect(h.c.phase == .answered)
        #expect(h.speaker.spoken == ["BST예요."])
    }
    @Test func speakDisabled() {
        let h = Harness(); h.speak = false; h.ask()
        h.b.emit(.textDelta("답")); h.b.emit(.turnFinished)
        #expect(h.speaker.spoken.isEmpty)
    }
    @Test func emptyTranscriptSendsNothing() {
        let h = Harness(); h.c.warmUp()
        h.c.listeningStarted(); h.c.finalTranscript("  ", frontApp: nil, windowTitle: nil)
        #expect(h.b.sent.isEmpty)
        if case .error = h.c.phase {} else { Issue.record("빈 받아쓰기는 안내해야 함") }
    }
    @Test func newHoldWhileBusyInterrupts() {
        let h = Harness(); h.ask()
        let first = h.b
        h.b.emit(.textDelta("반쯤"))
        h.c.listeningStarted()
        #expect(first.interruptCount == 1)
        #expect(h.speaker.stopCount >= 1)
        #expect(h.c.phase == .listening)
        h.c.finalTranscript("다른 질문", frontApp: nil, windowTitle: nil)
        #expect(h.backends.count == 1)
        #expect(first.sent.count == 2)
    }
    /// AGY: 끊기 = 프로세스 죽이기. 죽어 가는 프로세스에 새 질문을 쓰면 "error: interrupted" 로 그 질문까지 날아갔다 (12-15)
    @Test func askWhileBusyOnKillingBackendUsesFreshBackend() {
        let h = Harness(); h.ask("해결해")
        let first = h.b; first.interruptEndsProcess = true
        h.c.submitTyped("왜 이렇게 오래걸려", frontApp: nil, windowTitle: nil)
        #expect(first.sent.count == 1)
        #expect(h.backends.count == 2)
        #expect(h.b.sent.count == 1)
        first.emit(.error("error: interrupted")); first.emit(.exited)
        #expect(h.c.phase == .thinking)
        h.b.emit(.textDelta("답")); h.b.emit(.turnFinished)
        #expect(h.c.answerText == "답")
    }
    @Test func lateEventsFromInterruptedTurnIgnored() {
        let h = Harness(); h.ask()
        h.c.listeningStarted()
        h.b.emit(.textDelta("늦은 조각")); h.b.emit(.turnFinished)
        #expect(h.c.phase == .listening)
        #expect(h.c.answerText.isEmpty)
    }
    @Test func escapeWhileBusy() {
        let h = Harness(); h.ask()
        h.b.emit(.textDelta("중간"))
        h.c.escapePressed()
        #expect(h.b.interruptCount == 1)
        #expect(h.speaker.stopCount >= 1)
        #expect(h.c.phase == .answered)
        #expect(h.c.answerText == "중간")
    }
    @Test func escapeWithNoTextHides() {
        let h = Harness(); h.ask()
        h.c.escapePressed()
        #expect(h.c.phase == .hidden)
    }
    @Test func escapeWhenIdleDoesNothing() {
        let h = Harness(); h.c.warmUp()
        h.c.escapePressed()
        #expect(h.b.interruptCount == 0)
    }
    @Test func backendErrorShowsAndRecreates() {
        let h = Harness(); h.ask()
        h.b.emit(.error("로그인이 필요해요"))
        #expect(h.c.phase == .error("로그인이 필요해요"))
        h.ask("다시")
        #expect(h.backends.count == 2)
        #expect(h.b.sent.count == 1)
    }
    @Test func exitedMidTurnShowsError() {
        let h = Harness(); h.ask()
        h.b.emit(.exited)
        if case .error = h.c.phase {} else { Issue.record("expected error, got \(h.c.phase)") }
        h.ask("다시")
        #expect(h.backends.count == 2)
    }
    @Test func sendThrowsShowsError() {
        let h = Harness(); h.c.warmUp(); h.b.sendError = Boom()
        h.ask()
        #expect(h.c.phase == .error("터졌어요"))
    }
    @Test func longIdleKeepsConversation() {
        // 사용자 요청: 대화를 기억해야 한다 → 시간이 지나도 새 대화로 바꾸지 않는다
        let h = Harness(); h.ask(); h.b.emit(.turnFinished)
        h.clock = h.clock.addingTimeInterval(3 * 3600); h.ask()
        #expect(h.backends.count == 1)
        #expect(h.b.sent.count == 2)
    }
    @Test func deltasAccumulateAndResetPerTurn() {
        let h = Harness(); h.ask()
        h.b.emit(.textDelta("하나")); h.b.emit(.textDelta("둘")); h.b.emit(.turnFinished)
        #expect(h.c.answerText == "하나둘")
        h.ask("또")
        h.b.emit(.textDelta("셋"))
        #expect(h.c.answerText == "셋")
    }
}

@MainActor @Suite struct ShutdownTests {
    @Test func shutdownStopsBackend() {
        let h = Harness(); h.c.warmUp()
        h.c.shutdown()
        #expect(h.b.stopCount == 1)
    }
}

@MainActor @Suite struct HeardNothingTests {
    @Test func emptyVoiceTranscriptTellsUser() {
        let h = Harness(); h.c.warmUp()
        h.c.listeningStarted()
        h.c.finalTranscript("", frontApp: nil, windowTitle: nil)
        #expect(h.c.phase == .error("못 알아들었어요. \(AideSettings.holdKey.label) 를 누른 채 다시 말해 주세요."))
        #expect(h.b.sent.isEmpty)
    }
}
