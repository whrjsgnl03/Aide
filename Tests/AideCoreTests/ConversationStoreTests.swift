import Foundation
import Testing
@testable import AideCore

@Suite struct ConversationStoreTests {
    func tmp() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("aide-conv-\(UUID().uuidString).json") }
    let t0 = Date(timeIntervalSince1970: 1000)

    @Test func newRoomBecomesCurrent() {
        var s = ConversationStore()
        let id = s.newRoom(provider: .claude, now: t0)
        #expect(s.currentId == id)
        #expect(s.current?.provider == .claude)
        #expect(s.current?.title == "새 대화")
    }
    @Test func firstUserMessageSetsTitle() {
        var s = ConversationStore()
        _ = s.newRoom(provider: .agy, now: t0)
        s.append(role: .user, text: "이진 탐색 트리가 뭔지 아주 자세하게 설명해 줘 그림도 같이", now: t0)
        s.append(role: .assistant, text: "정렬된…", now: t0)
        #expect(s.current?.title == "이진 탐색 트리가 뭔지 아주 자세하게 설명해…")
        #expect(s.current?.messages.count == 2)
    }
    @Test func sessionIdStoredPerRoom() {
        var s = ConversationStore()
        let a = s.newRoom(provider: .claude, now: t0)
        s.setSession("S-A", now: t0)
        let b = s.newRoom(provider: .claude, now: t0)
        #expect(s.room(a)?.sessionId == "S-A")
        #expect(s.room(b)?.sessionId == nil)
        s.select(a)
        #expect(s.current?.sessionId == "S-A")
    }
    @Test func roomsSortedRecentFirst() {
        var s = ConversationStore()
        let a = s.newRoom(provider: .claude, now: t0)
        s.append(role: .user, text: "처음", now: t0)
        _ = s.newRoom(provider: .codex, now: t0.addingTimeInterval(10))
        s.append(role: .user, text: "코덱스", now: t0.addingTimeInterval(10))
        s.select(a)
        s.append(role: .user, text: "다시", now: t0.addingTimeInterval(20))
        #expect(s.sortedRooms.first?.id == a)
    }
    @Test func latestRoomForProvider() {
        var s = ConversationStore()
        let a = s.newRoom(provider: .claude, now: t0)
        s.append(role: .user, text: "a", now: t0)
        _ = s.newRoom(provider: .agy, now: t0.addingTimeInterval(5))
        #expect(s.latestRoom(for: .claude)?.id == a)
        #expect(s.latestRoom(for: .codex) == nil)
    }
    @Test func deleteRoomMovesCurrent() {
        var s = ConversationStore()
        let a = s.newRoom(provider: .claude, now: t0)
        s.append(role: .user, text: "a", now: t0)
        let b = s.newRoom(provider: .claude, now: t0.addingTimeInterval(1))
        s.delete(b)
        #expect(s.room(b) == nil)
        #expect(s.currentId == a)
    }
    @Test func emptyRoomsNotKeptWhenLeaving() {
        // 아무 말도 안 한 빈 방은 다른 방으로 옮기면 지운다 (목록이 지저분해지지 않게)
        var s = ConversationStore()
        let a = s.newRoom(provider: .claude, now: t0)
        s.append(role: .user, text: "안녕", now: t0)
        let empty = s.newRoom(provider: .claude, now: t0)
        s.select(a)
        #expect(s.room(empty) == nil)
    }
    @Test func saveAndLoadRoundTrip() throws {
        let url = tmp()
        var s = ConversationStore()
        _ = s.newRoom(provider: .codex, now: t0)
        s.append(role: .user, text: "질문", now: t0)
        s.setSession("T1", now: t0)
        try s.save(to: url)
        let l = try ConversationStore.load(from: url)
        #expect(l.current?.messages.first?.text == "질문")
        #expect(l.current?.sessionId == "T1")
        #expect(l.current?.provider == .codex)
    }
    @Test func loadMissingFileGivesEmpty() throws {
        let l = try ConversationStore.load(from: tmp())
        #expect(l.rooms.isEmpty && l.currentId == nil)
    }
}

@MainActor @Suite struct TranscriptHookTests {
    @Test func userAndAnswerReported() {
        let h = Harness()
        var log: [String] = []
        h.c.onUserTurn = { log.append("U:" + $0) }
        h.c.onAnswer = { log.append("A:" + $0) }
        h.ask("이거 뭐야")
        h.b.emit(.textDelta(#"크롬이에요. <draw>{"shapes":[]}</draw>"#)); h.b.emit(.turnFinished)
        #expect(log == ["U:이거 뭐야", "A:크롬이에요. "])
    }
    @Test func interruptedPartialAnswerReported() {
        let h = Harness()
        var answers: [String] = []
        h.c.onAnswer = { answers.append($0) }
        h.ask(); h.b.emit(.textDelta("반쯤 답"))
        h.c.escapePressed()
        #expect(answers == ["반쯤 답 (중단됨)"])
    }
    @Test func openTextModeKeepsAnswer() {
        let h = Harness(); h.ask(); h.b.emit(.textDelta("답")); h.b.emit(.turnFinished)
        h.c.openTextMode()
        #expect(h.c.textMode)
        #expect(h.c.answerText == "답")
        #expect(h.b.interruptCount == 0)
    }
}

@MainActor @Suite struct NoticeAndNewRoomTests {
    @Test func showMessageIsNotice() {
        let h = Harness()
        h.c.showMessage("연결됨")
        #expect(h.c.isNotice)
        h.ask()
        #expect(!h.c.isNotice)
    }
    @Test func newConversationReported() {
        let h = Harness(); h.c.warmUp()
        var n = 0
        h.c.onNewConversation = { n += 1 }
        h.c.newConversation()
        h.ask("새 대화")
        #expect(n == 2)
    }
}
