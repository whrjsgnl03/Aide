import Foundation

/// Aide Chrome 확장과 이어지는 연결 정보 (내 컴퓨터 안에서만, 토큰으로 확인)
public enum ChromeBridgeConfig {
    public static func port(dev: Bool) -> UInt16 { dev ? 47822 : 47821 }

    /// AI 가 띄울 Chrome 도구 도우미 (앱 안에서 돌 때만)
    public static var mcpCommand: String? {
        guard let p = Bundle.main.executablePath, p.contains(".app/Contents/MacOS/") else { return nil }
        return p
    }

    public static var isDev: Bool { Bundle.main.bundleIdentifier?.hasSuffix(".dev") ?? false }

    public static var supportDir: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Aide")
    }
    public static func tokenURL(dev: Bool) -> URL { supportDir.appendingPathComponent(dev ? "chrome-token-dev" : "chrome-token") }
    public static func extensionDir(dev: Bool) -> URL { supportDir.appendingPathComponent(dev ? "ChromeExtension-dev" : "ChromeExtension") }

    /// 처음이면 무작위 토큰을 만들어 나만 읽을 수 있게(0600) 저장한다
    public static func loadOrCreateToken(at url: URL) throws -> String {
        if let t = try? String(contentsOf: url, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines), t.count >= 32 { return t }
        var bytes = [UInt8](repeating: 0, count: 32)
        for i in bytes.indices { bytes[i] = UInt8.random(in: 0...255) }
        let token = bytes.map { String(format: "%02x", $0) }.joined()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: url.path, contents: Data(token.utf8), attributes: [.posixPermissions: 0o600])
        return token
    }

    /// 확장 폴더에 넣을 연결 정보
    public static func extensionConfigJS(port: UInt16, token: String, build: String = "") -> String {
        "// Aide 가 만든 파일 — 고치지 마세요\nself.AIDE_CONFIG = { port: \(port), token: \"\(token)\", build: \"\(build)\" };\n"
    }

    /// 확장 파일 내용의 지문 (바뀌면 확장이 스스로 다시 불러온다)
    public static func buildId(of files: [Data]) -> String {
        var h: UInt64 = 0xcbf29ce484222325
        for d in files { for b in d { h = (h ^ UInt64(b)) &* 0x100000001b3 } }
        return String(h, radix: 16)
    }
}

/// AI CLI 가 띄우는 MCP 서버(표준 입출력)의 규칙 처리. 실제 일은 call 로 넘긴다.
public enum ChromeMCP {
    public struct CallResult { public let text: String; public let isError: Bool
        public init(text: String, isError: Bool) { self.text = text; self.isError = isError } }

    private static func obj(_ props: [String: Any], required: [String] = []) -> [String: Any] {
        ["type": "object", "properties": props, "required": required]
    }
    private static let tabProp: [String: Any] = ["type": "integer", "description": "탭 id (chrome_tabs). 없으면 지금 보고 있는 탭"]

    public static let tools: [[String: Any]] = [
        ["name": "chrome_tabs",
         "description": "사용자 Chrome 에 열린 탭 목록 (id, 제목, 주소, 보고 있는 탭인지). 마우스를 움직이지 않는다.",
         "inputSchema": obj([:])],
        ["name": "chrome_read",
         "description": "Chrome 탭의 페이지를 글로 읽는다: 제목·주소·본문 글, 그리고 누르거나 입력할 수 있는 요소 목록([번호] 종류 이름, Shadow DOM·iframe 포함). 번호로 chrome_click/chrome_type/chrome_batch 를 쓴다. 스크린샷보다 훨씬 빠르다. 탭이 뒤에 있어도 된다.",
         "inputSchema": obj(["tab": tabProp,
                             "find": ["type": "string", "description": "이 글이 들어간 요소·문단만 (선택)"],
                             "max_chars": ["type": "integer", "description": "본문 글 최대 길이 (기본 6000)"],
                             "max_elements": ["type": "integer", "description": "최대 요소 수 (기본 200)"]])],
        ["name": "chrome_click",
         "description": "chrome_read 또는 질문 스냅샷의 [번호] 요소를 누른다 (페이지 안에서 눌러 실제 마우스는 안 움직인다). 페이지 이동 시 완료를 기다리고, 모달·알림이 뜨면 새 버튼 번호까지 짧게 알려 준다.",
         "inputSchema": obj(["tab": tabProp, "ref": ["type": "integer", "description": "요소 번호"]], required: ["ref"])],
        ["name": "chrome_type",
         "description": "chrome_read 또는 질문 스냅샷의 [번호] 입력칸에 글을 넣는다 (선택 상자는 그 값으로 고른다). submit=true 면 넣은 뒤 Enter/제출.",
         "inputSchema": obj(["tab": tabProp, "ref": ["type": "integer"], "text": ["type": "string"],
                             "submit": ["type": "boolean"], "append": ["type": "boolean", "description": "기존 글 뒤에 붙이기 (기본: 지우고 넣기)"]],
                            required: ["ref", "text"])],
        ["name": "chrome_open",
         "description": "주소를 연다. new_tab=true 면 새 탭(기본은 뒤에서 열어 사용자를 방해하지 않음, show=true 면 앞으로). 아니면 지금 탭(또는 tab)에서 연다. url 에 \"back\"/\"forward\"/\"reload\" 도 된다. 다 열릴 때까지 기다린다.",
         "inputSchema": obj(["url": ["type": "string"], "tab": tabProp, "new_tab": ["type": "boolean"], "show": ["type": "boolean"]], required: ["url"])],
        ["name": "chrome_scroll",
         "description": "페이지를 스크롤한다 (dy 픽셀, 아래가 +). to=\"top\"/\"bottom\" 도 된다. 무한 스크롤 페이지에서 더 불러올 때 wait_ms 를 늘릴 수 있다(기본 60ms).",
         "inputSchema": obj(["tab": tabProp, "dy": ["type": "integer"], "to": ["type": "string"],
                             "wait_ms": ["type": "integer", "description": "스크롤 후 추가 대기 ms (기본 60, 최대 2000)"]])],
        ["name": "chrome_batch",
         "description": "여러 Chrome 동작(chrome_type, chrome_click, chrome_scroll, chrome_open, chrome_read)을 한 번의 호출로 연속 실행한다(최대 20단계, 오류 시 중단). 양식 입력·연속 클릭에 매우 빠르다.",
         "inputSchema": obj(["tab": tabProp,
                             "delay_ms": ["type": "integer", "description": "단계 사이 대기 ms (기본 40, 최대 2000)"],
                             "steps": ["type": "array",
                                       "description": "순서대로 실행할 {tool, args} 배열",
                                       "items": obj(["tool": ["type": "string"],
                                                     "args": ["type": "object"]], required: ["tool"])]],
                            required: ["steps"])],
    ]
    static let toolNames = Set(tools.compactMap { $0["name"] as? String })
    /// MCP 에 내놓는 전체 도구 (Chrome + Aide 자체 도구)
    static var allTools: [[String: Any]] { tools + AideTools.tools + [AideTools.sendToPhoneTool] }

    /// 한 줄(JSON-RPC)을 처리해 답 한 줄을 돌려준다. 알림이면 nil.
    public static func handle(line: String, call: (String, [String: Any]) -> CallResult) -> String? {
        guard let d = line.data(using: .utf8), let msg = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let method = msg["method"] as? String else { return nil }
        guard let id = msg["id"] else { return nil }   // 알림
        let params = msg["params"] as? [String: Any] ?? [:]
        let result: [String: Any]
        switch method {
        case "initialize":
            result = ["protocolVersion": params["protocolVersion"] as? String ?? "2025-06-18",
                      "capabilities": ["tools": [String: Any]()],
                      "serverInfo": ["name": "aide-chrome", "version": "1.0"],
                      "instructions": "사용자의 실제 Chrome 을 Aide 확장으로 다룬다. 웹페이지 읽기·클릭·입력은 이 도구를 먼저 쓴다 (빠르고 마우스를 안 움직인다). aide_routine(자주 하는 일 저장)·aide_schedule(나중에 알림·작업 예약)도 여기 있다."]
        case "tools/list":
            result = ["tools": allTools]
        case "tools/call":
            let name = params["name"] as? String ?? ""
            let args = params["arguments"] as? [String: Any] ?? [:]
            let r: CallResult
            if name == AideTools.sendToPhoneName {
                if let e = AideTools.validateSendToPhone(path: args["path"] as? String ?? "") { r = CallResult(text: e, isError: true) }
                else { r = call(name, args) }   // Aide 본체가 폰으로 보낸다
            } else {
            r = AideTools.names.contains(name) ? AideTools.call(name, args)
                : toolNames.contains(name) ? call(name, args) : CallResult(text: "모르는 도구: \(name)", isError: true)
            }
            result = ["content": [["type": "text", "text": r.text]], "isError": r.isError]
        case "ping":
            result = [:]
        default:
            return encode(["jsonrpc": "2.0", "id": id, "error": ["code": -32601, "message": "지원하지 않음: \(method)"]])
        }
        return encode(["jsonrpc": "2.0", "id": id, "result": result])
    }

    static func encode(_ o: [String: Any]) -> String {
        let d = (try? JSONSerialization.data(withJSONObject: o)) ?? Data("{}".utf8)
        return String(data: d, encoding: .utf8) ?? "{}"
    }
}
