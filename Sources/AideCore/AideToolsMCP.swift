import Foundation

/// 윈도우·리눅스판: aide_routine·aide_schedule 만 내놓는 MCP 서버 (`aide-core --tools-mcp`).
/// 맥은 aide-chrome 도우미가 같이 내놓는다. 파일만 고치고, 예약 실행은 aide-core 본체(CoreServer.tick)가 한다.
public enum AideToolsMCP {
    public static func handle(line: String, routinesURL: URL = Routines.defaultURL, schedulesURL: URL = Schedules.defaultURL) -> String? {
        guard let d = line.data(using: .utf8), let msg = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let method = msg["method"] as? String, let id = msg["id"] else { return nil }
        let params = msg["params"] as? [String: Any] ?? [:]
        let result: [String: Any]
        switch method {
        case "initialize":
            result = ["protocolVersion": params["protocolVersion"] as? String ?? "2025-06-18",
                      "capabilities": ["tools": [String: Any]()],
                      "serverInfo": ["name": "aide-tools", "version": "1.0"],
                      "instructions": "aide_routine(자주 하는 일 저장)·aide_schedule(나중에 알림·작업 예약)."]
        case "tools/list":
            result = ["tools": AideTools.tools]
        case "tools/call":
            let name = params["name"] as? String ?? ""
            let args = params["arguments"] as? [String: Any] ?? [:]
            let r = AideTools.names.contains(name)
                ? AideTools.call(name, args, routinesURL: routinesURL, schedulesURL: schedulesURL)
                : ChromeMCP.CallResult(text: "모르는 도구: \(name)", isError: true)
            result = ["content": [["type": "text", "text": r.text]], "isError": r.isError]
        case "ping":
            result = [:]
        default:
            return ChromeMCP.encode(["jsonrpc": "2.0", "id": id, "error": ["code": -32601, "message": "지원하지 않음: \(method)"]])
        }
        return ChromeMCP.encode(["jsonrpc": "2.0", "id": id, "result": result])
    }
}
