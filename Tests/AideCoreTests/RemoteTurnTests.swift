import Foundation
import Testing
@testable import AideCore

@MainActor @Suite struct RemoteTurnTests {

    @Test func remoteTurnStreamsDeltasAndDone() {
        let h = Harness()
        var events: [RemoteMessage] = []
        h.c.onRemoteEvent = { events.append($0) }
        #expect(h.c.submitRemote(id: "r1", text: "hi", spoken: true))
        #expect(h.b.sent.count == 1)
        #expect(h.b.sent[0].contains(PromptBuilder.remoteLine))
        #expect(h.b.sent[0].contains("hi"))
        #expect(h.b.images == [nil])
        h.b.emit(.textDelta("안녕"))
        h.b.emit(.textDelta("하세요"))
        h.b.emit(.turnFinished)
        #expect(events.contains(.delta(id: "r1", text: "안녕")))
        #expect(events.contains(.delta(id: "r1", text: "안녕하세요")))
        #expect(events.last == .done(id: "r1", text: "안녕하세요"))
    }

    @Test func remoteTurnReportsStatus() {
        let h = Harness()
        var events: [RemoteMessage] = []
        h.c.onRemoteEvent = { events.append($0) }
        _ = h.c.submitRemote(id: "r1", text: "hi", spoken: false)
        h.b.emit(.toolUse(name: "mac_read"))
        h.b.emit(.toolUse(name: "mac_press"))
        #expect(events.contains(.status(id: "r1", phase: "thinking")))
        #expect(events.contains(.status(id: "r1", phase: "looking")))
        #expect(events.contains(.status(id: "r1", phase: "working")))
    }

    @Test func remoteTurnIsSilent() {
        let h = Harness(); h.speak = true
        var voice = 0
        h.c.onVoiceAnswer = { _ in voice += 1 }
        _ = h.c.submitRemote(id: "r1", text: "hi", spoken: true)
        h.b.emit(.textDelta("첫 문장이에요. 둘째 문장이에요."))
        h.b.emit(.turnFinished)
        #expect(h.speaker.spoken.isEmpty)
        #expect(voice == 0)
    }

    @Test func remoteTurnWhileBusyReturnsBusy() {
        let h = Harness()
        h.c.submitTyped("로컬 질문", frontApp: nil, windowTitle: nil)
        let b = h.b
        #expect(h.c.submitRemote(id: "r2", text: "폰 질문", spoken: false) == false)
        #expect(b.interruptCount == 0)
        #expect(b.sent.count == 1)
        #expect(h.c.isBusy)
        #expect(h.c.remoteTurnId == nil)
    }

    @Test func remoteTurnErrorEmitsError() {
        let h = Harness()
        var events: [RemoteMessage] = []
        h.c.onRemoteEvent = { events.append($0) }
        _ = h.c.submitRemote(id: "r3", text: "hi", spoken: false)
        h.b.emit(.error("로그인이 필요해요"))
        #expect(events.last == .error(id: "r3", message: "로그인이 필요해요"))
        #expect(h.c.remoteTurnId == nil)
    }

    @Test func remoteTurnIdClearsAtEnd() {
        let h = Harness()
        _ = h.c.submitRemote(id: "r4", text: "hi", spoken: false)
        #expect(h.c.remoteTurnId == "r4")
        h.b.emit(.turnFinished)
        #expect(h.c.remoteTurnId == nil)
        // 다음 로컬 턴은 다시 소리 낸다
        h.ask("로컬"); h.b.emit(.textDelta("답이에요.")); h.b.emit(.turnFinished)
        #expect(h.speaker.spoken == ["답이에요."])
    }

    @Test func remoteTurnExitEmitsError() {
        let h = Harness()
        var events: [RemoteMessage] = []
        h.c.onRemoteEvent = { events.append($0) }
        _ = h.c.submitRemote(id: "r5", text: "hi", spoken: false)
        h.b.emit(.exited)
        if case .error(let id, _) = events.last { #expect(id == "r5") } else { Issue.record("expected error, got \(String(describing: events.last))") }
        #expect(h.c.remoteTurnId == nil)
    }

    @Test func silentTurnStaysUntilNextLocalTurn() {
        let h = Harness()
        _ = h.c.submitRemote(id: "r6", text: "hi", spoken: false)
        #expect(h.c.silentTurn)
        h.b.emit(.textDelta("답")); h.b.emit(.turnFinished)
        #expect(h.c.silentTurn)          // 끝난 뒤에도 맥 말풍선을 띄우지 않게
        h.c.listeningStarted()
        #expect(!h.c.silentTurn)
    }
}
