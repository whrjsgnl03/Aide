import Foundation

/// codex app-server (JSON-RPC 2.0, 줄 단위) 메시지 만들기/읽기
public enum CodexRPC {
    public enum Incoming: Equatable {
        case response(id: Int, result: NSDictionary?, error: String?)
        case event(AgentEvent)
        case ignored
    }

    public static func request(id: Int, method: String, params: [String: Any]) -> String {
        line(["jsonrpc": "2.0", "id": id, "method": method, "params": params])
    }

    public static func notification(method: String) -> String {
        line(["jsonrpc": "2.0", "method": method])
    }

    static func line(_ obj: [String: Any]) -> String {
        let data = try! JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])
        return String(data: data, encoding: .utf8)!
    }

    public static func threadId(fromThreadStart result: NSDictionary?) -> String? {
        (result?["thread"] as? [String: Any])?["id"] as? String
    }

    public static func turnId(fromTurnStart result: NSDictionary?) -> String? {
        (result?["turn"] as? [String: Any])?["id"] as? String
    }

    public static func parse(line: String) -> Incoming {
        guard let data = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return .ignored }

        if let id = obj["id"] as? Int, obj["method"] == nil {
            let err = (obj["error"] as? [String: Any])?["message"] as? String
            return .response(id: id, result: obj["result"] as? NSDictionary, error: err)
        }
        guard let method = obj["method"] as? String else { return .ignored }
        let params = obj["params"] as? [String: Any] ?? [:]

        switch method {
        case "item/agentMessage/delta":
            guard let d = params["delta"] as? String else { return .ignored }
            return .event(.textDelta(d))
        case "item/started":
            let item = params["item"] as? [String: Any] ?? [:]
            switch item["type"] as? String {
            case "agentMessage": return .event(.messageStarted)
            case "mcpToolCall": return .event(.toolUse(name: item["tool"] as? String ?? "mcp", detail: ActionLog.summarize(item["arguments"])))
            case "commandExecution":
                // 읽기·찾기만 하는 명령은 '한 일'이 아니다
                let kinds = (item["commandActions"] as? [[String: Any]] ?? []).compactMap { $0["type"] as? String }
                let readOnly = !kinds.isEmpty && kinds.allSatisfy { ["read", "listFiles", "search"].contains($0) }
                return .event(.toolUse(name: readOnly ? "Read" : "shell", detail: ActionLog.summarize(item["command"])))
            case "fileChange":
                let paths = (item["changes"] as? [[String: Any]] ?? []).compactMap { $0["path"] as? String }
                return .event(.toolUse(name: "apply_patch", detail: paths.isEmpty ? nil : ActionLog.summarize(paths.joined(separator: ", "))))
            default: return .ignored
            }
        case "turn/completed":
            let turn = params["turn"] as? [String: Any] ?? [:]
            if turn["status"] as? String == "failed" {
                let msg = (turn["error"] as? [String: Any])?["message"] as? String ?? L("Codex 오류", "Codex error")
                return .event(.error(msg))
            }
            return .event(.turnFinished)
        case "error":
            if params["willRetry"] as? Bool == true { return .ignored }
            let msg = (params["error"] as? [String: Any])?["message"] as? String ?? L("Codex 오류", "Codex error")
            return .event(.error(msg))
        default:
            return .ignored
        }
    }
}
