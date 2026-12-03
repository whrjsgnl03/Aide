import Foundation

public enum ClaudeStreamParser {
    public static func events(fromLine line: String) -> [AgentEvent] {
        guard let data = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = obj["type"] as? String else { return [] }
        switch type {
        case "stream_event":
            guard let ev = obj["event"] as? [String: Any],
                  ev["type"] as? String == "content_block_delta",
                  let delta = ev["delta"] as? [String: Any],
                  delta["type"] as? String == "text_delta",
                  let text = delta["text"] as? String else { return [] }
            // 서브에이전트(parent_tool_use_id 있음)의 글은 답에 섞지 않는다
            if let parent = obj["parent_tool_use_id"], !(parent is NSNull) { return [] }
            return [.textDelta(text)]
        case "assistant":
            guard let msg = obj["message"] as? [String: Any],
                  let content = msg["content"] as? [[String: Any]] else { return [] }
            return content.compactMap { c in
                guard c["type"] as? String == "tool_use", let name = c["name"] as? String else { return nil }
                return .toolUse(name: name)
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
