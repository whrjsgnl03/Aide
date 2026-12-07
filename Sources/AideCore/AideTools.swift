import Foundation

/// AI 가 쓰는 Aide 자체 도구 (루틴 저장, 예약). aide-chrome MCP 도우미가 같이 내놓고, 파일만 고친다
/// — Aide 앱은 파일을 다시 읽어 쓴다(예약은 몇 초마다 확인).
public enum AideTools {
    private static func obj(_ props: [String: Any], required: [String] = []) -> [String: Any] {
        ["type": "object", "properties": props, "required": required]
    }

    public static let tools: [[String: Any]] = [
        ["name": "aide_routine",
         "description": "사용자가 자주 시키는 일을 이름 붙여 저장한다(루틴). 저장해 두면 사용자가 나중에 \"<이름> 해 줘\"라고만 말해도 Aide 가 저장된 request 를 그대로 보낸다. action: save(name, request) / list / delete(name). request 는 나중에 이 글만 보고도 할 수 있게 구체적으로 써라(앱·폴더·조건·결과를 어떻게 알려 줄지). 사용자가 '방금 한 거 저장해'라고 하면 방금 한 일을 request 로 정리해라.",
         "inputSchema": obj(["action": ["type": "string", "enum": ["save", "list", "delete"]],
                             "name": ["type": "string", "description": "부를 이름 (짧게, 예: 아침 정리)"],
                             "request": ["type": "string", "description": "부르면 보낼 요청 전체"]], required: ["action"])],
        ["name": "aide_schedule",
         "description": "나중에 할 일을 예약한다. kind=remind: 그 시각에 text 를 화면에 띄우고 소리로 읽어 준다(알림). kind=task: 그 시각에 text 를 사용자가 말한 것처럼 AI 에게 보내 일을 하게 한다. 시각은 at(사용자 맥의 지역 시각 \"YYYY-MM-DDTHH:MM\", 또는 \"HH:MM\" = 오늘·지났으면 내일) 또는 in_minutes. repeat: none/daily/weekdays/weekly. action: add / list / cancel(id). 맥이 켜져 있고 Aide 가 실행 중일 때만 동작한다.",
         "inputSchema": obj(["action": ["type": "string", "enum": ["add", "list", "cancel"]],
                             "kind": ["type": "string", "enum": ["remind", "task"]],
                             "text": ["type": "string", "description": "알릴 말 또는 시킬 일 (task 는 혼자 읽어도 할 수 있게 구체적으로)"],
                             "at": ["type": "string"], "in_minutes": ["type": "number"],
                             "repeat": ["type": "string", "enum": ["none", "daily", "weekdays", "weekly"]],
                             "id": ["type": "string", "description": "cancel 할 예약 id (list 로 확인)"]], required: ["action"])],
    ]
    public static let names = Set(tools.compactMap { $0["name"] as? String })

    public static func call(_ name: String, _ args: [String: Any], routinesURL: URL = Routines.defaultURL,
                            schedulesURL: URL = Schedules.defaultURL, now: Date = Date()) -> ChromeMCP.CallResult {
        let action = args["action"] as? String ?? ""
        func str(_ k: String) -> String? {
            (args[k] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty
        }
        switch name {
        case "aide_routine":
            var list = Routines.load(routinesURL)
            switch action {
            case "list":
                if list.isEmpty { return .init(text: "저장된 루틴 없음", isError: false) }
                return .init(text: list.map { "- \($0.name): \($0.request)" }.joined(separator: "\n"), isError: false)
            case "save":
                guard let n = str("name"), let r = str("request") else { return .init(text: "name 과 request 가 필요해요", isError: true) }
                list.removeAll { Routines.key($0.name) == Routines.key(n) }
                list.append(Routine(name: n, request: r, created: now))
                do { try Routines.save(list, to: routinesURL) } catch { return .init(text: "저장 실패: \(error)", isError: true) }
                return .init(text: "저장함: \"\(n)\". 사용자가 \"\(n) 해 줘\"라고 하면 실행된다.", isError: false)
            case "delete":
                guard let n = str("name") else { return .init(text: "name 이 필요해요", isError: true) }
                let before = list.count
                list.removeAll { Routines.key($0.name) == Routines.key(n) }
                guard list.count < before else { return .init(text: "그런 이름의 루틴이 없어요", isError: true) }
                do { try Routines.save(list, to: routinesURL) } catch { return .init(text: "저장 실패: \(error)", isError: true) }
                return .init(text: "지움: \"\(n)\"", isError: false)
            default:
                return .init(text: "action 은 save/list/delete", isError: true)
            }
        case "aide_schedule":
            var list = Schedules.load(schedulesURL)
            switch action {
            case "list":
                if list.isEmpty { return .init(text: "예약 없음", isError: false) }
                return .init(text: list.map { "- [\($0.id)] \(Schedules.describe($0)) \($0.kind.rawValue): \($0.text)" }.joined(separator: "\n"), isError: false)
            case "add":
                guard let text = str("text") else { return .init(text: "text 가 필요해요", isError: true) }
                let mins = (args["in_minutes"] as? Double) ?? (args["in_minutes"] as? Int).map(Double.init)
                guard let at = Schedules.parseWhen(at: str("at"), inMinutes: mins, now: now) else {
                    return .init(text: "시각을 알아보지 못했어요. at 은 \"YYYY-MM-DDTHH:MM\" 또는 \"HH:MM\", 아니면 in_minutes", isError: true)
                }
                guard at > now.addingTimeInterval(-60) else { return .init(text: "이미 지난 시각이에요", isError: true) }
                let rep = ScheduledTask.Repeat(rawValue: str("repeat") ?? "none") ?? .none
                let kind = ScheduledTask.Kind(rawValue: str("kind") ?? "remind") ?? .remind
                let t = ScheduledTask(at: at, repeats: rep, kind: kind, text: text)
                list.append(t)
                list.sort { $0.at < $1.at }
                do { try Schedules.save(list, to: schedulesURL) } catch { return .init(text: "저장 실패: \(error)", isError: true) }
                return .init(text: "예약함 [\(t.id)] \(Schedules.describe(t)) — \(kind == .remind ? "알림" : "작업"): \(text)", isError: false)
            case "cancel":
                guard let id = str("id") else { return .init(text: "id 가 필요해요 (list 로 확인)", isError: true) }
                let before = list.count
                list.removeAll { $0.id == id.lowercased() }
                guard list.count < before else { return .init(text: "그런 id 의 예약이 없어요", isError: true) }
                do { try Schedules.save(list, to: schedulesURL) } catch { return .init(text: "저장 실패: \(error)", isError: true) }
                return .init(text: "취소함 [\(id)]", isError: false)
            default:
                return .init(text: "action 은 add/list/cancel", isError: true)
            }
        default:
            return .init(text: "모르는 도구: \(name)", isError: true)
        }
    }
}

extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
