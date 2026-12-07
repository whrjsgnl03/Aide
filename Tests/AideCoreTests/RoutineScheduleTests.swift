import Foundation
import Testing
@testable import AideCore

@MainActor @Suite struct RoutineTests {
    let list = [Routine(name: "아침 정리", request: "다운로드 폴더를 정리하고 메일을 요약해"),
                Routine(name: "Morning cleanup", request: "tidy downloads")]

    @Test func matchesNameWithRunWords() {
        for s in ["아침 정리", "아침 정리 해 줘", "아침정리해줘.", "아침 정리 루틴 실행해 줘", "아침 정리를 해 줘", "루틴 아침 정리 시작"] {
            #expect(Routines.match(s, in: list)?.name == "아침 정리", "\(s)")
        }
        #expect(Routines.match("run morning cleanup please", in: list)?.name == "Morning cleanup")
    }

    @Test func ordinaryRequestsDontMatch() {
        for s in ["아침 정리 어떻게 하는 게 좋아?", "다운로드 폴더 정리해 줘", "아침", "정리 해 줘", ""] {
            #expect(Routines.match(s, in: list) == nil, "\(s)")
        }
    }

    @Test func toolSavesListsDeletes() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let ru = dir.appendingPathComponent("r.json"), su = dir.appendingPathComponent("s.json")
        func call(_ a: [String: Any]) -> ChromeMCP.CallResult { AideTools.call("aide_routine", a, routinesURL: ru, schedulesURL: su) }
        #expect(!call(["action": "save", "name": "아침 정리", "request": "A"]).isError)
        #expect(!call(["action": "save", "name": "아침정리", "request": "B"]).isError)   // 같은 이름은 덮어쓴다
        #expect(Routines.load(ru).map(\.request) == ["B"])
        #expect(call(["action": "list"]).text.contains("아침정리: B"))
        #expect(call(["action": "save", "name": "x"]).isError)
        #expect(!call(["action": "delete", "name": "아침 정리"]).isError)
        #expect(Routines.load(ru).isEmpty)
        #expect(call(["action": "delete", "name": "없음"]).isError)
    }

    @Test func sessionSendsSavedRequestForRoutineName() {
        let h = Harness()
        h.c.routines = { [Routine(name: "아침 정리", request: "다운로드 폴더 정리")] }
        h.c.finalTranscript("아침 정리 해 줘", frontApp: nil, windowTitle: nil)
        #expect(h.b.sent.last?.contains("다운로드 폴더 정리") == true)
        #expect(h.c.userText == "아침 정리 해 줘")
    }
}

@Suite struct ScheduleTests {
    var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Seoul")!; return c }
    func date(_ s: String) -> Date {
        let f = DateFormatter(); f.calendar = cal; f.timeZone = cal.timeZone; f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"; return f.date(from: s)!
    }

    @Test func parsesTimes() {
        let now = date("2026-12-07 22:30")   // 월요일
        #expect(Schedules.parseWhen(at: nil, inMinutes: 30, now: now, calendar: cal) == date("2026-12-07 23:00"))
        #expect(Schedules.parseWhen(at: "2026-12-08T07:15", inMinutes: nil, now: now, calendar: cal) == date("2026-12-08 07:15"))
        #expect(Schedules.parseWhen(at: "23:00", inMinutes: nil, now: now, calendar: cal) == date("2026-12-07 23:00"))
        #expect(Schedules.parseWhen(at: "07:00", inMinutes: nil, now: now, calendar: cal) == date("2026-12-08 07:00"))   // 지났으면 내일
        #expect(Schedules.parseWhen(at: "곧", inMinutes: nil, now: now, calendar: cal) == nil)
    }

    @Test func dueFiresOnceAndMovesRepeats() {
        let now = date("2026-12-07 23:00")
        let once = ScheduledTask(id: "a", at: date("2026-12-07 22:59"), kind: .remind, text: "물 마시기")
        let daily = ScheduledTask(id: "b", at: date("2026-12-07 23:00"), repeats: .daily, kind: .task, text: "정리")
        let later = ScheduledTask(id: "c", at: date("2026-12-08 09:00"), kind: .remind, text: "회의")
        let d = Schedules.due([later, once, daily], now: now, calendar: cal)
        #expect(Set(d.fire.map(\.id)) == ["a", "b"])
        #expect(d.remaining.map(\.id) == ["c", "b"])   // 시각 순
        #expect(d.remaining.last?.at == date("2026-12-08 23:00"))
        #expect(d.late.isEmpty)
    }

    @Test func weekdaysSkipWeekendAndStaleTasksAreDropped() {
        let fri = ScheduledTask(id: "w", at: date("2026-12-11 08:00"), repeats: .weekdays, kind: .task, text: "x")   // 금요일
        #expect(Schedules.next(fri, after: date("2026-12-11 08:01"), calendar: cal) == date("2026-12-14 08:00"))
        let stale = ScheduledTask(id: "s", at: date("2026-12-07 08:00"), kind: .task, text: "old job")
        let oldNote = ScheduledTask(id: "n", at: date("2026-12-07 08:00"), kind: .remind, text: "old note")
        let d = Schedules.due([stale, oldNote], now: date("2026-12-07 20:00"), calendar: cal)
        #expect(d.fire.map(\.id) == ["n"] && d.late == ["n"] && d.remaining.isEmpty)
    }

    @Test func toolAddsListsCancels() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let ru = dir.appendingPathComponent("r.json"), su = dir.appendingPathComponent("s.json")
        let now = date("2026-12-07 22:30")
        func call(_ a: [String: Any]) -> ChromeMCP.CallResult { AideTools.call("aide_schedule", a, routinesURL: ru, schedulesURL: su, now: now) }
        #expect(!call(["action": "add", "kind": "remind", "text": "스트레칭", "in_minutes": 30]).isError)
        #expect(!call(["action": "add", "kind": "task", "text": "오늘 공부 정리", "at": "23:00", "repeat": "daily"]).isError)
        #expect(call(["action": "add", "text": "x", "at": "언젠가"]).isError)
        let list = Schedules.load(su)
        #expect(list.count == 2 && list[1].repeats == .daily && list[1].kind == .task)
        #expect(!call(["action": "cancel", "id": list[0].id]).isError)
        #expect(Schedules.load(su).count == 1)
    }

    @Test func mcpListsAideTools() {
        let r = ChromeMCP.handle(line: #"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#) { _, _ in .init(text: "", isError: true) } ?? ""
        #expect(r.contains("aide_routine") && r.contains("aide_schedule") && r.contains("chrome_read"))
    }
}

@MainActor @Suite struct SelectionAndActionTests {
    @Test func selectionGoesIntoPrompt() {
        let sel = SelectionContext(text: "  광합성은 빛 에너지를…  ", files: ["/Users/me/a.pdf"])
        let s = PromptBuilder.userTurn(transcript: "이거 쉽게 설명해 줘", frontApp: "Safari", windowTitle: nil, selection: sel)
        #expect(s.contains("광합성은 빛 에너지를…") && s.contains("/Users/me/a.pdf") && s.hasSuffix("이거 쉽게 설명해 줘"))
        #expect(SelectionContext(text: "   ", files: []).isEmpty)
        let long = SelectionContext(text: String(repeating: "가", count: 9000)).lines.joined()
        #expect(long.count < 6200)
    }

    @Test func promptHasCurrentTime() {
        let s = PromptBuilder.userTurn(transcript: "30분 뒤에 알려 줘", frontApp: nil, windowTitle: nil, now: Date(timeIntervalSince1970: 0))
        #expect(s.contains("1970-01-01"))
    }

    @Test func classifiesActions() {
        #expect(ActionLog.isAction("mcp__cua__click"))
        #expect(ActionLog.isAction("Bash") && ActionLog.isAction("Edit") && ActionLog.isAction("chrome_type"))
        #expect(!ActionLog.isAction("mcp__cua__get_window_state") && !ActionLog.isAction("Read") && !ActionLog.isAction("WebSearch"))
        #expect(!ActionLog.isAction("chrome_read") && !ActionLog.isAction("mcp__aide-chrome__aide_routine"))
        #expect(ActionLog.isAction("AGY.run_command") && !ActionLog.isAction("AGY.view_file"))
    }

    @Test func summarizesInputs() {
        #expect(ActionLog.summarize(["command": "mv a b", "description": "x"]) == "mv a b")
        #expect(ActionLog.summarize(#"{"file_path":"/tmp/x.txt"}"#) == "/tmp/x.txt")
        #expect(ActionLog.describe("mcp__cua__click", detail: "보내기") == "click — 보내기")
    }

    @Test func turnWithActionsIsRecorded() {
        let h = Harness()
        var got: (String, [String], String)?
        h.c.onActions = { got = ($0, $1, $2) }
        h.c.finalTranscript("파일 정리해 줘", frontApp: nil, windowTitle: nil)
        h.b.emit(.toolUse(name: "mcp__cua__get_window_state"))
        h.b.emit(.toolUse(name: "Bash", detail: "mv a.pdf 문서/"))
        h.b.emit(.textDelta("정리했어요."))
        h.b.emit(.turnFinished)
        #expect(got?.0 == "파일 정리해 줘" && got?.1 == ["Bash — mv a.pdf 문서/"] && got?.2 == "정리했어요.")
    }

    @Test func lookOnlyTurnIsNotRecorded() {
        let h = Harness()
        var called = false
        h.c.onActions = { _, _, _ in called = true }
        h.c.finalTranscript("이거 뭐야", frontApp: nil, windowTitle: nil)
        h.b.emit(.toolUse(name: "mcp__cua__get_window_state"))
        h.b.emit(.turnFinished)
        #expect(!called)
    }

    @Test func undoPromptListsActions() {
        let p = ActionLog.undoPrompt(ActionRecord(request: "정리", actions: ["Bash — mv a b"], answer: ""))
        #expect(p.contains("1. Bash — mv a b") && p.contains("정리"))
    }

    @Test func instructionShowsShortText() {
        let h = Harness()
        h.c.runInstruction("[되돌리기 부탁] 긴 지시", shownAs: "되돌리기: 정리")
        #expect(h.c.userText == "되돌리기: 정리")
        #expect(h.b.sent.last?.contains("긴 지시") == true)
    }
}
