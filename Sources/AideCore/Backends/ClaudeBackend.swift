import Foundation

public final class ClaudeBackend: AgentBackend {
    public var onEvent: ((AgentEvent) -> Void)?

    private let claudePath: String, model: String?, effort: String
    private let aideMCP: String?
    private let winMCP: String?
    private let toolsMCP: String?
    private let resumeId: String?
    private let fullTools: Bool
    private let env: [String: String], workspace: URL
    private var proc: LineProcess?
    private var turns = TurnTracker()
    private var interruptTimer: DispatchWorkItem?

    public init(claudePath: String, model: String?, effort: String = "low", resumeId: String? = nil,
                fullTools: Bool = true, aideMCP: String? = ChromeBridgeConfig.mcpCommand,
                winMCP: String? = WindowsTools.helperPath, toolsMCP: String? = WindowsTools.toolsServerPath,
                env: [String: String], workspace: URL) {
        self.winMCP = winMCP
        self.toolsMCP = toolsMCP
        self.fullTools = fullTools
        self.claudePath = claudePath; self.model = model; self.effort = effort
        self.aideMCP = aideMCP
        self.resumeId = resumeId
        self.env = env; self.workspace = workspace
    }

    static func mcpConfig(aideMCP: String? = ChromeBridgeConfig.mcpCommand, winMCP: String? = WindowsTools.helperPath,
                          toolsMCP: String? = WindowsTools.toolsServerPath) -> String {
        // alwaysLoad: Aide 도구만 처음부터 싣는다 → ToolSearch 왕복이 없어진다 (전부 싣으면 토큰이 5배)
        var servers: [String: [String: Any]] = [:]
        if let c = aideMCP {
            servers["aide-mac"] = ["command": c, "args": ["--mac-mcp"]]
            servers["aide-chrome"] = ["command": c, "args": ["--chrome-mcp"]]
        }
        if let w = winMCP { servers["aide-win"] = ["command": w, "args": [String]()] }
        if let t = toolsMCP { servers["aide-tools"] = ["command": t, "args": ["--tools-mcp"]] }
        for k in servers.keys { servers[k]!["alwaysLoad"] = true }
        let cfg: [String: Any] = ["mcpServers": servers]
        let data = try! JSONSerialization.data(withJSONObject: cfg)
        return String(data: data, encoding: .utf8)!
    }

    func arguments() -> [String] {
        var a = ["-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose",
                 "--include-partial-messages",
                 "--mcp-config", Self.mcpConfig(aideMCP: aideMCP, winMCP: winMCP, toolsMCP: toolsMCP),
                 "--dangerously-skip-permissions", "--effort", effort,
                 "--append-system-prompt", PromptBuilder.systemPrompt]
        if fullTools {
            // 전역 ~/.claude.json 은 건드리지 않고, Aide 세션에서만 예전 외부 cua 도구를 숨긴다
            a += ["--disallowedTools", "mcp__cua__*,mcp__cua-computer-use__*"]
        } else {
            // 빠르게: 사용자 MCP·플러그인·훅·스킬을 안 불러온다 (aide-mac·aide-chrome 만)
            a += ["--strict-mcp-config", "--setting-sources", "project", "--disable-slash-commands"]
        }
        if let m = model { a += ["--model", m] }
        if let r = resumeId { a += ["--resume", r] }
        return a
    }

    public func start() throws {
        var e = env
        if !fullTools { e["ENABLE_TOOL_SEARCH"] = "false" }   // 빠르게: cua 도구를 처음부터 실어 왕복 한 번 줄임
        let p = LineProcess(executable: claudePath, arguments: arguments(), environment: e, cwd: workspace)
        p.onLine = { [weak self] line in
            guard let self else { return }
            for e in ClaudeStreamParser.events(fromLine: line) {
                if e == .turnFinished || { if case .error = e { return true }; return false }() {
                    _ = self.turns.finishReceived()
                }
                self.onEvent?(e)
            }
        }
        p.onExit = { [weak self, weak p] code in
            guard let self else { return }
            self.interruptTimer?.cancel()
            self.turns.reset()
            if code != 0 && code != 15, let tail = p?.stderrTail, !tail.isEmpty {
                self.onEvent?(.error(tail))
            }
            self.onEvent?(.exited)
        }
        try p.start()
        proc = p
    }

    /// stream-json 사용자 메시지 한 줄 (화면 사진이 있으면 이미지 블록을 앞에)
    static func userLine(text: String, image: URL?) throws -> String {
        var content: [[String: Any]] = []
        if let image, let data = try? Data(contentsOf: image) {
            content.append(["type": "image", "source": ["type": "base64", "media_type": "image/jpeg",
                                                         "data": data.base64EncodedString()]])
        }
        content.append(["type": "text", "text": text])
        let msg: [String: Any] = ["type": "user", "message": ["role": "user", "content": content]]
        return String(data: try JSONSerialization.data(withJSONObject: msg), encoding: .utf8)!
    }

    public func send(_ userTurn: String) throws { try send(userTurn, image: nil) }

    public func send(_ userTurn: String, image: URL?) throws {
        guard let p = proc else { throw LineProcessError.notRunning }
        try p.write(line: try Self.userLine(text: userTurn, image: image))
        _ = turns.begin()
    }

    public func interrupt() {
        guard let p = proc, let interrupted = turns.interrupt() else { return }
        let msg: [String: Any] = ["type": "control_request", "request_id": UUID().uuidString,
                                  "request": ["subtype": "interrupt"]]
        if let data = try? JSONSerialization.data(withJSONObject: msg) {
            try? p.write(line: String(data: data, encoding: .utf8)!)
        }
        // 중단한 턴이 2초 안에 안 끝나면 프로세스를 끊는다 (→ .exited, 다음 질문 때 새로 띄움)
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.turns.shouldKill(interrupted) else { return }
            self.proc?.terminate()
        }
        interruptTimer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }

    public func stop() {
        interruptTimer?.cancel()
        proc?.onExit = nil
        proc?.onLine = nil
        proc?.terminate()
        proc = nil
    }
}
