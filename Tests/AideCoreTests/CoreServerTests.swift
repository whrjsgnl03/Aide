import Foundation
import Testing
@testable import AideCore

/// 윈도우·리눅스 껍데기 ⇄ aide-core 사이 JSON 줄 통신 (폰 원격과 같은 메시지 모양)
@MainActor @Suite struct CoreServerTests {
    @MainActor final class Rig {
        var backends: [FakeBackend] = []
        var out: [String] = []
        var saves = 0
        var sessions: [String?] = []
        lazy var server = CoreServer(makeBackend: { [unowned self] in let b = FakeBackend(); self.backends.append(b); return b },
                                     store: ConversationStore(), save: { [unowned self] _ in self.saves += 1 },
                                     saveSession: { [unowned self] in self.sessions.append($0) },
                                     output: { [unowned self] in self.out.append($0) })
        var b: FakeBackend { backends.last! }
        func messages() -> [RemoteMessage] { out.compactMap { try? RemoteMessage.decode(Data($0.utf8)) } }
        func raw() -> [[String: Any]] { out.compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] } }
    }

    @Test func askStreamsAnswerAsJsonLines() {
        let r = Rig()
        r.server.handle(line: #"{"t":"ask","id":"q1","text":"안녕"}"#)
        #expect(r.b.sent.count == 1)
        #expect(r.b.sent[0].contains("안녕"))
        #expect(!r.b.sent[0].contains(PromptBuilder.remoteLine))   // 폰이 아니다 — "밖에서 폰으로" 안내를 붙이지 않음
        r.b.emit(.textDelta("반가"))
        r.b.emit(.textDelta("워요"))
        r.b.emit(.turnFinished)
        let m = r.messages()
        #expect(m.contains(.status(id: "q1", phase: "thinking")))
        #expect(m.contains(.delta(id: "q1", text: "반가워요")))
        #expect(m.last == .done(id: "q1", text: "반가워요"))
        #expect(!r.out.contains { $0.contains("\n") })   // 한 메시지 = 한 줄
    }

    @Test func conversationIsSavedAndReturnedOnHello() {
        let r = Rig()
        r.server.handle(line: #"{"t":"ask","id":"q1","text":"첫 질문"}"#)
        r.b.emit(.textDelta("첫 답")); r.b.emit(.turnFinished)
        #expect(r.saves >= 2)
        r.out.removeAll()
        r.server.handle(line: #"{"t":"hello"}"#)
        guard case .history(let items)? = r.messages().first else { Issue.record("history 없음"); return }
        #expect(items.map(\.role) == ["user", "assistant"])
        #expect(items.map(\.text) == ["첫 질문", "첫 답"])
    }

    @Test func askWhileBusyAnswersBusy() {
        let r = Rig()
        r.server.handle(line: #"{"t":"ask","id":"q1","text":"하나"}"#)
        r.server.handle(line: #"{"t":"ask","id":"q2","text":"둘"}"#)
        #expect(r.messages().contains(.busy(id: "q2")))
        #expect(r.b.sent.count == 1)
    }

    @Test func stopInterruptsTurn() {
        let r = Rig()
        r.server.handle(line: #"{"t":"ask","id":"q1","text":"길게"}"#)
        r.server.handle(line: #"{"t":"stop"}"#)
        #expect(r.b.interruptCount == 1)
        #expect(r.messages().contains { if case .error(id: "q1", _) = $0 { return true }; return false })
    }

    @Test func newStartsFreshRoom() {
        let r = Rig()
        r.server.handle(line: #"{"t":"ask","id":"q1","text":"예전 얘기"}"#)
        r.b.emit(.turnFinished)
        r.server.handle(line: #"{"t":"new"}"#)
        r.out.removeAll()
        r.server.handle(line: #"{"t":"hello"}"#)
        #expect(r.messages().first == .history(messages: []))
    }

    @Test func sessionIdIsKeptForResume() {
        let r = Rig()
        r.server.handle(line: #"{"t":"ask","id":"q1","text":"안녕"}"#)
        r.b.emit(.session("sess-1"))
        #expect(r.server.store.current?.sessionId == "sess-1")
        #expect(r.sessions == ["sess-1"])
    }

    @Test func badLineReportsErrorAndKeepsGoing() {
        let r = Rig()
        r.server.handle(line: "이건 JSON 아님")
        #expect(r.raw().first?["t"] as? String == "error")
        r.server.handle(line: #"{"t":"ask","id":"q1","text":"괜찮아?"}"#)
        #expect(r.b.sent.count == 1)
    }
}
