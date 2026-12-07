import Foundation

/// agy --print= --input-format/--output-format stream-json
public struct AgyStreamParser {
    private var lastTextStep: Int?

    public init() {}

    public static func userLine(_ text: String) -> String {
        let obj: [String: Any] = ["event": "user", "message": ["content": text]]
        let data = try! JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys, .withoutEscapingSlashes])
        return String(data: data, encoding: .utf8)!
    }

    public mutating func events(fromLine line: String) -> [AgentEvent] {
        guard let data = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let event = obj["event"] as? String else { return [] }
        switch event {
        case "init":
            if let cid = obj["conversation_id"] as? String, !cid.isEmpty { return [.session(cid)] }
            return []
        case "step_update":
            let su = obj["step_update"] as? [String: Any] ?? [:]
            let step = su["step_index"] as? Int ?? -1
            switch su["step_type"] as? String {
            case "agent_response":
                guard let text = su["text_delta"] as? String, !text.isEmpty else { return [] }
                if lastTextStep != step { lastTextStep = step; return [.messageStarted, .textDelta(text)] }
                return [.textDelta(text)]
            case "tool":
                guard su["state"] as? String == "ACTIVE", let name = su["tool_name"] as? String else { return [] }
                let params = (su["tool_info"] as? [String: Any])?["parameters"] as? [String: Any]
                if name == "call_mcp_tool", let params, let inner = params["ToolName"] as? String {
                    return [.toolUse(name: inner, detail: ActionLog.summarize(params["Arguments"] ?? params["arguments"]))]
                }
                // agy 내장 도구(read_file, run_command 등)는 화면 조작이 아니다 → 대문자 표기로 '보는 중' 처리
                return [.toolUse(name: "AGY." + name, detail: ActionLog.summarize(params))]
            default:
                return []
            }
        case "result":
            lastTextStep = nil
            let r = obj["result"] as? [String: Any] ?? [:]
            if r["status"] as? String == "ERROR" {
                return [.error(r["error"] as? String ?? L("AGY 오류", "AGY error"))]
            }
            return [.turnFinished]
        default:
            return []
        }
    }
}
