import Foundation
import Testing
@testable import AideCore

/// 윈도우·리눅스판 메인 창: 대화방 목록·고르기·지우기·AI 바꾸기 (맥 AppDelegate 와 같은 규칙)
@MainActor @Suite struct CoreRoomsTests {
    @MainActor final class Rig {
        var made: [(Provider, FakeBackend)] = []
        var out: [String] = []
        var provider: Provider = .claude
        lazy var server = CoreServer(makeBackend: { [unowned self] in self.make(self.provider) },
                                     store: ConversationStore(), provider: { [unowned self] in self.provider },
                                     save: { _ in }, saveSession: { _ in }, output: { [unowned self] in self.out.append($0) },
                                     files: .init(routines: tmp("r"), schedules: tmp("s"), actions: tmp("a")),
                                     makeBackendFor: { [unowned self] p in self.make(p) },
                                     setProvider: { [unowned self] p in self.provider = p })
        func make(_ p: Provider) -> FakeBackend { let b = FakeBackend(); made.append((p, b)); return b }
        var b: FakeBackend { made.last!.1 }
        func last(_ t: String) -> [String: Any]? {
            out.compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }.last { $0["t"] as? String == t }
        }
        func rooms() -> [[String: Any]] { (last("rooms")?["rooms"] as? [[String: Any]]) ?? [] }
        func ask(_ id: String, _ text: String, answer: String) {
            server.handle(line: #"{"t":"ask","id":"\#(id)","text":"\#(text)"}"#)
            b.emit(.textDelta(answer)); b.emit(.turnFinished)
        }
    }
    static func tmp(_ n: String) -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("aide-rooms-\(n)-\(UUID().uuidString).json") }

    @Test func listsRoomsNewestFirst() {
        let r = Rig()
        r.ask("q1", "첫 방 질문", answer: "답1")
        r.server.handle(line: #"{"t":"new"}"#)
        r.ask("q2", "둘째 방 질문", answer: "답2")
        r.server.handle(line: #"{"t":"rooms"}"#)
        let rooms = r.rooms()
        #expect(rooms.count == 2)
        #expect(rooms.first?["title"] as? String == "둘째 방 질문")
        #expect(r.last("rooms")?["current"] as? String == rooms.first?["id"] as? String)
        #expect(r.last("rooms")?["provider"] as? String == "claude")
    }

    @Test func selectingRoomShowsItsHistoryAndUsesItsAI() {
        let r = Rig()
        r.ask("q1", "클로드 방", answer: "답1")
        r.server.handle(line: #"{"t":"provider","provider":"codex"}"#)
        r.ask("q2", "코덱스 방", answer: "답2")
        #expect(r.made.last?.0 == .codex)
        r.server.handle(line: #"{"t":"rooms"}"#)
        let claudeRoom = r.rooms().first { $0["provider"] as? String == "claude" }!["id"] as! String
        r.server.handle(line: #"{"t":"room","id":"\#(claudeRoom)"}"#)
        #expect(r.provider == .claude)
        #expect(r.out.last { $0.contains(#""t":"history""#) }?.contains("클로드 방") == true)
        r.ask("q3", "다시", answer: "답3")
        #expect(r.made.last?.0 == .claude)
    }

    @Test func switchingProviderOpensItsLatestRoomOrNew() {
        let r = Rig()
        r.ask("q1", "클로드 질문", answer: "답")
        r.server.handle(line: #"{"t":"provider","provider":"agy"}"#)
        #expect(r.provider == .agy)
        #expect(r.last("rooms")?["provider"] as? String == "agy")
        #expect(r.out.last { $0.contains(#""t":"history""#) }?.contains("클로드 질문") == false)
    }

    @Test func deletingCurrentRoomMovesToAnother() {
        let r = Rig()
        r.ask("q1", "남길 방", answer: "답")
        r.server.handle(line: #"{"t":"new"}"#)
        r.ask("q2", "지울 방", answer: "답")
        r.server.handle(line: #"{"t":"rooms"}"#)
        let del = r.rooms().first!["id"] as! String
        r.server.handle(line: #"{"t":"delete","id":"\#(del)"}"#)
        #expect(r.rooms().count == 1)
        #expect(r.rooms().first?["title"] as? String == "남길 방")
        #expect(r.out.last { $0.contains(#""t":"history""#) }?.contains("남길 방") == true)
    }
}
