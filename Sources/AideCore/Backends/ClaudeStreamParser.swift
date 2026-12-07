import Foundation

public enum ClaudeStreamParser {
    public static func events(fromLine line: String) -> [AgentEvent] {
        guard let data = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = obj["type"] as? String else { return [] }
        switch type {
        case "system":
            if obj["subtype"] as? String == "init", let sid = obj["session_id"] as? String { return [.session(sid)] }
            return []
        case "stream_event":
            if let parent = obj["parent_tool_use_id"], !(parent is NSNull) { return [] }
            if let ev = obj["event"] as? [String: Any], ev["type"] as? String == "message_start" { return [.messageStarted] }
            guard let ev = obj["event"] as? [String: Any],
                  ev["type"] as? String == "content_block_delta",
                  let delta = ev["delta"] as? [String: Any],
                  delta["type"] as? String == "text_delta",
                  let text = delta["text"] as? String else { return [] }
            return [.textDelta(text)]
        case "assistant":
            guard let msg = obj["message"] as? [String: Any],
                  let content = msg["content"] as? [[String: Any]] else { return [] }
            return content.compactMap { c in
                guard c["type"] as? String == "tool_use", let name = c["name"] as? String else { return nil }
                return .toolUse(name: name, detail: ActionLog.summarize(c["input"]))
            }
        case "result":
            if obj["is_error"] as? Bool == true,
               let msg = obj["result"] as? String, !msg.isEmpty {
                return [.error(msg)]
            }
            return [.turnFinished]
        default:
            return []
        }
    }
}
