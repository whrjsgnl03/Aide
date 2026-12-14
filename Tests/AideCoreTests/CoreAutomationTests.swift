import Foundation
import Testing
@testable import AideCore

/// 윈도우·리눅스판: 루틴·예약·한 일 (맥과 같은 파일·같은 규칙)
@MainActor @Suite struct CoreAutomationTests {
    @MainActor final class Rig {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("aide-auto-\(UUID().uuidString)")
        var files: CoreServer.Files { .init(routines: dir.appendingPathComponent("routines.json"),
                                           schedules: dir.appendingPathComponent("schedules.json"),
                                           actions: dir.appendingPathComponent("actions.json")) }
        var backends: [FakeBackend] = []
        var out: [String] = []
        lazy var server = CoreServer(makeBackend: { [unowned self] in let b = FakeBackend(); self.backends.append(b); return b },
                                     store: ConversationStore(), save: { _ in }, saveSession: { _ in },
                                     output: { [unowned self] in self.out.append($0) }, files: files)
        var b: FakeBackend { backends.last! }
        func raw() -> [[String: Any]] { out.compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] } }
        func of(_ t: String) -> [[String: Any]] { raw().filter { $0["t"] as? String == t } }
    }

    @Test func toolsServerListsOnlyAideTools() throws {
        let line = AideToolsMCP.handle(line: #"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#)!
        let names = ((try JSONSerialization.jsonObject(with: Data(line.utf8)) as! [String: Any])["result"] as! [String: Any])["tools"] as! [[String: Any]]
        #expect(Set(names.compactMap { $0["name"] as? String }) == ["aide_routine", "aide_schedule"])
        let ini = AideToolsMCP.handle(line: #"{"jsonrpc":"2.0","id":2,"method":"initialize","params":{}}"#)!
        #expect(ini.contains("aide-tools"))
        #expect(AideToolsMCP.handle(line: #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#) == nil)
    }

    @Test func toolsServerSavesRoutine() throws {
        let r = Rig()
        let line = AideToolsMCP.handle(line: #"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"aide_routine","arguments":{"action":"save","name":"아침 정리","request":"바탕화면 파일을 날짜 폴더로"}}}"#,
                                       routinesURL: r.files.routines, schedulesURL: r.files.schedules)!
        #expect(line.contains("저장함"))
        #expect(Routines.load(r.files.routines).first?.name == "아침 정리")
    }

    @Test func routineNameRunsSavedRequest() throws {
        let r = Rig()
        try Routines.save([Routine(name: "아침 정리", request: "바탕화면 파일을 날짜 폴더로 옮겨")], to: r.files.routines)
        r.server.handle(line: #"{"t":"ask","id":"q1","text":"아침 정리 해 줘"}"#)
        #expect(r.b.sent.last?.contains("바탕화면 파일을 날짜 폴더로 옮겨") == true)
    }

    @Test func actionsAreLogged() {
        let r = Rig()
        r.server.handle(line: #"{"t":"ask","id":"q1","text":"메모장에 써 줘"}"#)
        r.b.emit(.toolUse(name: "mcp__aide-win__win_set_value", detail: "안녕"))
        r.b.emit(.toolUse(name: "mcp__aide-win__win_read", detail: nil))
        r.b.emit(.textDelta("썼어요")); r.b.emit(.turnFinished)
        let log = ActionLog.load(r.files.actions)
        #expect(log.count == 1)
        #expect(log.first?.actions.count == 1)   // 읽기는 기록 안 함
        #expect(log.first?.request == "메모장에 써 줘")
    }

    @Test func dueReminderIsSentToWindowAndRemoved() throws {
        let r = Rig()
        let now = Date()
        try Schedules.save([ScheduledTask(at: now.addingTimeInterval(-5), kind: .remind, text: "물 마시기")], to: r.files.schedules)
        r.server.tick(now: now)
        #expect(r.of("remind").first?["text"] as? String == "물 마시기")
        #expect(Schedules.load(r.files.schedules).isEmpty)
    }

    @Test func dueTaskRunsLikeAQuestion() throws {
        let r = Rig()
        let now = Date()
        try Schedules.save([ScheduledTask(at: now.addingTimeInterval(-5), kind: .task, text: "메일 정리")], to: r.files.schedules)
        r.server.tick(now: now)
        #expect(r.b.sent.last?.contains("메일 정리") == true)
        let turn = r.of("turn").first
        #expect(turn?["text"] as? String == "⏰ 메일 정리")
        #expect(turn?["id"] as? String != nil)
    }

    @Test func scheduleWaitsWhileBusy() throws {
        let r = Rig()
        r.server.handle(line: #"{"t":"ask","id":"q1","text":"긴 일"}"#)
        let now = Date()
        try Schedules.save([ScheduledTask(at: now.addingTimeInterval(-5), kind: .remind, text: "물")], to: r.files.schedules)
        r.server.tick(now: now)
        #expect(r.of("remind").isEmpty)
        #expect(Schedules.load(r.files.schedules).count == 1)
    }

    @Test func runSendsPromptButShowsShortText() {
        let r = Rig()
        r.server.handle(line: #"{"t":"run","id":"u1","prompt":"[되돌리기 부탁] 긴 설명","shown":"↩ 되돌리기"}"#)
        #expect(r.b.sent.last?.contains("긴 설명") == true)
        #expect(r.of("turn").first?["text"] as? String == "↩ 되돌리기")
        r.b.emit(.textDelta("됐어요")); r.b.emit(.turnFinished)
        r.server.handle(line: #"{"t":"hello"}"#)
        #expect(r.out.last?.contains("↩ 되돌리기") == true)
    }

    @Test func windowsToolsAreClassified() {
        #expect(!ActionLog.isAction("mcp__aide-win__win_read"))
        #expect(!ActionLog.isAction("mcp__aide-win__win_scroll"))
        #expect(ActionLog.isAction("mcp__aide-win__win_press"))
        #expect(ToolKind.classify("mcp__aide-win__win_screenshot") == .look)
    }

    @Test func backendsGetAideToolsServerOnWindows() throws {
        let cfg = ClaudeBackend.mcpConfig(aideMCP: nil, winMCP: nil, toolsMCP: #"C:\A\aide-core.exe"#)
        #expect(cfg.contains("aide-tools") && cfg.contains("--tools-mcp"))
        let a = CodexBackend.mcpArguments(aideMCP: nil, winMCP: nil, toolsMCP: #"C:\A\aide-core.exe"#)
        #expect(a.contains(#"mcp_servers.aide-tools.command='C:\A\aide-core.exe'"#))
        #expect(a.contains(#"mcp_servers.aide-tools.args=["--tools-mcp"]"#))
    }

    @Test func windowsPromptTeachesRoutines() {
        #expect(PromptBuilder.systemPrompt(lang: .ko, windows: true).contains("aide_routine"))
        #expect(PromptBuilder.systemPrompt(lang: .en, windows: true).contains("aide_schedule"))
    }

    @Test func listsRoutinesSchedulesAndActions() throws {
        let r = Rig()
        try Routines.save([Routine(name: "아침 정리", request: "정리해")], to: r.files.routines)
        try Schedules.save([ScheduledTask(id: "ab12", at: Date().addingTimeInterval(3600), kind: .remind, text: "물")], to: r.files.schedules)
        ActionLog.append(ActionRecord(request: "써 줘", actions: ["win_set_value — 안녕"], answer: "썼어요"), to: r.files.actions)
        r.server.handle(line: #"{"t":"lists"}"#)
        let l = try #require(r.of("lists").last)
        #expect((l["routines"] as? [[String: Any]])?.first?["name"] as? String == "아침 정리")
        let sch = (l["schedules"] as? [[String: Any]])?.first
        #expect(sch?["id"] as? String == "ab12")
        #expect((sch?["when"] as? String)?.isEmpty == false)
        #expect((l["actions"] as? [[String: Any]])?.first?["request"] as? String == "써 줘")
    }

    @Test func windowCanUseAideToolsDirectly() {
        let r = Rig()
        r.server.handle(line: #"{"t":"tool","name":"aide_schedule","args":{"action":"add","kind":"remind","text":"스트레칭","in_minutes":30}}"#)
        #expect(r.of("toolResult").last?["isError"] as? Bool == false)
        #expect(Schedules.load(r.files.schedules).first?.text == "스트레칭")
        #expect(r.of("lists").count == 1)   // 바뀐 목록을 바로 보낸다
        r.server.handle(line: #"{"t":"tool","name":"chrome_click","args":{}}"#)
        #expect(r.of("toolResult").last?["isError"] as? Bool == true)
    }

    @Test func runRoutineAndUndoByReference() throws {
        let r = Rig()
        try Routines.save([Routine(name: "아침 정리", request: "바탕화면 정리해")], to: r.files.routines)
        r.server.handle(line: #"{"t":"run","id":"u1","routine":"아침 정리"}"#)
        #expect(r.b.sent.last?.contains("바탕화면 정리해") == true)
        #expect(r.of("turn").last?["text"] as? String == "아침 정리")
        r.b.emit(.turnFinished)
        let rec = ActionRecord(request: "파일 만들어", actions: ["Write — a.txt"], answer: "만들었어요")
        ActionLog.append(rec, to: r.files.actions)
        r.server.handle(line: #"{"t":"run","id":"u2","undo":"\#(rec.id.uuidString)"}"#)
        #expect(r.b.sent.last == nil || r.b.sent.last!.contains("a.txt"))
        #expect((r.of("turn").last?["text"] as? String)?.contains("되돌리") == true)
    }
}
