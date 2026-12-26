import Foundation

/// MCP 도구 정의 → 한 줄 사용법. Codex 는 MCP 도구를 숨겨 두고 시작해서 모델이 쓸 때마다 "무슨 도구가 있지"를 찾느라
/// 왕복 한 번(약 2초)을 버린다 → 지시문에 미리 적어 준다. 순서는 늘 같아야 한다(프롬프트 캐시).
enum ToolSignature {
    static func line(server: String, tool: [String: Any]) -> String {
        let name = tool["name"] as? String ?? "?"
        let args = object(tool["inputSchema"] as? [String: Any] ?? [:])
        return "mcp__\(server.replacingOccurrences(of: "-", with: "_"))__\(name)(\(args))"
    }

    private static func object(_ schema: [String: Any]) -> String {
        let props = schema["properties"] as? [String: [String: Any]] ?? [:]
        guard !props.isEmpty else { return "{}" }
        let required = schema["required"] as? [String] ?? []
        let names = props.keys.sorted { (required.contains($0) ? 0 : 1, $0) < (required.contains($1) ? 0 : 1, $1) }
        return "{" + names.map { "\($0)\(required.contains($0) ? "" : "?"): \(type(props[$0]!))" }.joined(separator: ", ") + "}"
    }

    private static func type(_ p: [String: Any]) -> String {
        if let e = p["enum"] as? [String] { return e.joined(separator: "|") }
        switch p["type"] as? String {
        case "array"?: return "[" + type(p["items"] as? [String: Any] ?? [:]) + "]"
        case "object"? where p["properties"] != nil: return object(p)
        case let t?: return t
        case nil: return "any"
        }
    }
}
