import Foundation
import Testing
@testable import AideCore

/// 윈도우·리눅스판 설정 화면 ⇄ aide-core: AI 모델·생각 수준·프로그램 경로
@MainActor @Suite(.serialized) struct CoreConfigTests {
    @MainActor final class Rig {
        var made: [Provider] = []
        var out: [String] = []
        lazy var server = CoreServer(makeBackend: { FakeBackend() }, store: ConversationStore(), provider: { .claude },
                                     save: { _ in }, saveSession: { _ in }, output: { [unowned self] in self.out.append($0) },
                                     files: .init(routines: CoreRoomsTests.tmp("r"), schedules: CoreRoomsTests.tmp("s"), actions: CoreRoomsTests.tmp("a")),
                                     makeBackendFor: { [unowned self] p in self.made.append(p); return FakeBackend() })
        func config() -> [String: Any]? {
            out.compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }.last { $0["t"] as? String == "config" }
        }
    }

    @Test func reportsModelsEffortsAndPath() throws {
        let r = Rig()
        r.server.handle(line: #"{"t":"config"}"#)
        let c = try #require(r.config())
        #expect(c["provider"] as? String == "claude")
        #expect((c["models"] as? [[String: Any]])?.map { $0["id"] as? String } == ["haiku", "sonnet", "opus"])
        #expect((c["efforts"] as? [String])?.contains("high") == true)
        #expect(c["fullTools"] is Bool)
        // 설정 도우미: 세 AI 가 깔려 있는지 한 번에 ("" = 못 찾음)
        let clis = try #require(c["clis"] as? [String: String])
        #expect(Set(clis.keys) == ["claude", "codex", "agy"])
    }

    @Test func changingModelRebuildsTheAI() throws {
        let before = AideSettings.model(for: .claude), effort = AideSettings.effort(for: .claude)
        defer { AideSettings.setModel(before, for: .claude); AideSettings.setEffort(effort, for: .claude) }
        let r = Rig()
        r.server.handle(line: #"{"t":"set","key":"model","value":"opus"}"#)
        r.server.handle(line: #"{"t":"set","key":"effort","value":"high"}"#)
        #expect(AideSettings.model(for: .claude) == "opus")
        #expect(AideSettings.effort(for: .claude) == "high")
        #expect(r.config()?["model"] as? String == "opus")
        r.server.handle(line: #"{"t":"ask","id":"q","text":"x"}"#)
        #expect(r.made.last == .claude)
    }

    @Test func customPathIsSavedAndCleared() {
        let before = AideSettings.customPath(for: .claude)
        defer { AideSettings.setCustomPath(before, for: .claude) }
        let r = Rig()
        r.server.handle(line: #"{"t":"set","key":"path","value":"C:/tools/claude.exe"}"#)
        #expect(AideSettings.customPath(for: .claude) == "C:/tools/claude.exe")
        #expect(r.config()?["path"] as? String == "C:/tools/claude.exe")
        r.server.handle(line: #"{"t":"set","key":"path","value":""}"#)
        #expect(AideSettings.customPath(for: .claude) == nil)
    }

    @Test func notFoundMessagePointsToRightPlace() {
        let m = BackendFactory.notFoundMessage(.claude, lang: .ko, windows: true)
        #expect(m.contains("설정") && !m.contains("메뉴"))
        #expect(BackendFactory.notFoundMessage(.claude, lang: .ko, windows: false).contains("메뉴"))
    }
}
