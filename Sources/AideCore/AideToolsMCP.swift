import Foundation

/// 윈도우·리눅스판 MCP 서버 (`aide-core --tools-mcp`): aide_routine·aide_schedule + 브라우저 확장 도구 chrome_*.
/// 맥은 aide-chrome 도우미가 같이 내놓는다. 루틴·예약은 파일만 고치고(실행은 CoreServer.tick), chrome_* 는 Aide 창의 허브로 넘긴다(BrowserHub).
public enum AideToolsMCP {
    public static func handle(line: String, routinesURL: URL = Routines.defaultURL, schedulesURL: URL = Schedules.defaultURL,
                              chrome: ((String, [String: Any]) -> ChromeMCP.CallResult)? = nil) -> String? {
        guard let d = line.data(using: .utf8), let msg = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let method = msg["method"] as? String, let id = msg["id"] else { return nil }
        let params = msg["params"] as? [String: Any] ?? [:]
        let result: [String: Any]
        switch method {
        case "initialize":
            result = ["protocolVersion": params["protocolVersion"] as? String ?? "2025-06-18",
                      "capabilities": ["tools": [String: Any]()],
                      "serverInfo": ["name": "aide-tools", "version": "1.0"],
                      "instructions": chrome == nil ? "aide_routine(자주 하는 일 저장)·aide_schedule(나중에 알림·작업 예약)."
                          : "aide_routine(자주 하는 일 저장)·aide_schedule(나중에 알림·작업 예약). chrome_* = 사용자의 Chrome·Edge 를 Aide 확장으로 직접 다룸(빠르고 마우스를 안 움직임)."]
        case "tools/list":
            result = ["tools": AideTools.tools + (chrome == nil ? [] : ChromeMCP.tools)]
        case "tools/call":
            let name = params["name"] as? String ?? ""
            let args = params["arguments"] as? [String: Any] ?? [:]
            let r = AideTools.names.contains(name)
                ? AideTools.call(name, args, routinesURL: routinesURL, schedulesURL: schedulesURL)
                : ChromeMCP.toolNames.contains(name) && chrome != nil ? chrome!(name, args)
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
