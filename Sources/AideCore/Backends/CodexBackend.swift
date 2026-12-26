import Foundation

public final class CodexBackend: AgentBackend {
    public var onEvent: ((AgentEvent) -> Void)?

    private let codexPath: String, model: String?, effort: String
    private let aideMCP: String?
    private let winMCP: String?
    private let toolsMCP: String?
    private var resumeId: String?
    private let fullTools: Bool
    private var threadRequestId = 2
    private let env: [String: String], workspace: URL
    private var proc: LineProcess?
    private var nextId = 10
    private var threadId: String?
    private var turnId: String?
    private var turnRequestId: Int?
    private var pending: [(String, URL?)] = []
    private var turns = TurnTracker()
    private var interruptOnTurnId = false
    private var interruptTimer: DispatchWorkItem?

    static var developerInstructions: String { PromptBuilder.systemPrompt + L(" 중간 설명 없이 최종 답만 말하라.", " Give only the final answer, no running commentary.") }

    /// Aide 도구 사용법 (맥). 이게 없으면 모델이 도구를 찾느라 왕복 한 번을 더 쓴다.
    static let toolGuide: String = {
        let lines = MacMCP.tools.map { ToolSignature.line(server: "aide-mac", tool: $0) }
            + ChromeMCP.allTools.map { ToolSignature.line(server: "aide-chrome", tool: $0) }
        return """
        [aide-mac·aide-chrome 도구 사용법 — 여기 다 있으니 ALL_TOOLS 나 도구 검색으로 다시 찾지 말고 바로 불러라. exec 안에서는 text(await tools.이름({...})). 왕복이 가장 느리다: 서로 상관없는 호출과, 앞 결과를 코드로 골라 이어 갈 수 있는 호출은 exec 한 번에 묶어라. ? 는 선택 인자. 여기 없는 도구만 찾아라.]
        """ + "\n" + lines.joined(separator: "\n")
    }()

    /// 끌 MCP 서버: 전부 쓰기면 cua-driver 와 겹치는 것만, 빠르게면 전부
    static func serversToDisable(configText: String, fullTools: Bool) -> [String] {
        let names = otherMcpServers(configText: configText)
        guard fullTools else { return names }
        // 섹션별로 command 에 cua-driver 가 들어간 것만
        var result: [String] = []
        var current: String?
        for line in configText.split(separator: "\n", omittingEmptySubsequences: false) {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("[") {
                current = names.first { t == "[mcp_servers.\($0)]" }
                continue
            }
            if let c = current, t.hasPrefix("command"), t.contains("cua-driver"), !result.contains(c) { result.append(c) }
        }
        return result
    }

    public init(codexPath: String, model: String?, effort: String = "low", resumeId: String? = nil,
                fullTools: Bool = true, aideMCP: String? = ChromeBridgeConfig.mcpCommand,
                winMCP: String? = WindowsTools.helperPath, toolsMCP: String? = WindowsTools.toolsServerPath,
                env: [String: String], workspace: URL) {
        self.winMCP = winMCP
        self.toolsMCP = toolsMCP
        self.fullTools = fullTools
        self.aideMCP = aideMCP
        self.codexPath = codexPath; self.model = model; self.effort = effort
        self.resumeId = resumeId
        self.env = env; self.workspace = workspace
    }

    /// 사용자 config.toml 의 다른 MCP 서버 이름 (꺼서 빠르게)
    static func otherMcpServers(configText: String) -> [String] {
        let re = try! NSRegularExpression(pattern: #"^\[mcp_servers\.([^.\]]+)\]"#, options: .anchorsMatchLines)
        let ns = configText as NSString
        return re.matches(in: configText, range: NSRange(location: 0, length: ns.length))
            .map { ns.substring(with: $0.range(at: 1)) }
            .filter { !["aide-mac", "aide-chrome", "aide-win", "aide-tools"].contains($0) }
    }

    /// Aide 도구 서버를 -c 로 넘긴다. 윈도우 경로는 \ 가 TOML 기본 문자열에서 이스케이프로 읽히니 작은따옴표 리터럴로.
    static func mcpArguments(aideMCP: String?, winMCP: String?, toolsMCP: String? = nil) -> [String] {
        var a: [String] = []
        if let c = aideMCP {
            a += ["-c", "mcp_servers.aide-mac.command=\"\(c)\"", "-c", "mcp_servers.aide-mac.args=[\"--mac-mcp\"]"]
            a += ["-c", "mcp_servers.aide-chrome.command=\"\(c)\"", "-c", "mcp_servers.aide-chrome.args=[\"--chrome-mcp\"]"]
        }
        if let w = winMCP { a += ["-c", "mcp_servers.aide-win.command='\(w)'"] }
        if let t = toolsMCP { a += ["-c", "mcp_servers.aide-tools.command='\(t)'", "-c", "mcp_servers.aide-tools.args=[\"--tools-mcp\"]"] }
        return a
    }

    /// 저장된 스레드가 있으면 이어 붙이고, 없으면 새로 시작
    /// thread/resume 은 -c 로 준 모델·effort 를 무시하고 예전 것을 쓴다 → 요청에도 넣는다
    static func threadRequest(resumeId: String?, cwd: String, model: String? = nil, effort: String? = nil,
                              aideTools: Bool = false) -> (method: String, params: [String: Any]) {
        var p: [String: Any] = ["cwd": cwd, "approvalPolicy": "never", "sandbox": "danger-full-access",
                                "developerInstructions": developerInstructions + (aideTools ? "\n\n" + toolGuide : "")]
        if let model { p["model"] = model }
        if let effort { p["config"] = ["model_reasoning_effort": effort] }
        if let r = resumeId { p["threadId"] = r; return ("thread/resume", p) }
        return ("thread/start", p)
    }

    private func sendThreadRequest() {
        let (method, params) = Self.threadRequest(resumeId: resumeId, cwd: workspace.path, model: model, effort: effort, aideTools: aideMCP != nil)
        try? proc?.write(line: CodexRPC.request(id: threadRequestId, method: method, params: params))
    }

    func arguments() -> [String] {
        var a = ["app-server",
                 "-c", "model_reasoning_effort=\"\(effort)\""]
        a += Self.mcpArguments(aideMCP: aideMCP, winMCP: winMCP, toolsMCP: toolsMCP)
        let cfg = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex/config.toml")
        if let text = try? String(contentsOf: cfg, encoding: .utf8) {
            for n in Self.serversToDisable(configText: text, fullTools: fullTools) { a += ["-c", "mcp_servers.\(n).enabled=false"] }
        }
        if let m = model { a += ["-c", "model=\"\(m)\""] }
        return a
    }

    public func start() throws {
        let p = LineProcess(executable: codexPath, arguments: arguments(), environment: env, cwd: workspace)
        p.onLine = { [weak self] in self?.handle(line: $0) }
        p.onExit = { [weak self, weak p] code in
            guard let self else { return }
            self.interruptTimer?.cancel()
            self.turns.reset()
            if code != 0 && code != 15, let tail = p?.stderrTail, !tail.isEmpty { self.onEvent?(.error(tail)) }
            self.onEvent?(.exited)
        }
        try p.start()
        proc = p
        try p.write(line: CodexRPC.request(id: 1, method: "initialize",
                                           params: ["clientInfo": ["name": "aide", "version": "1.0"]]))
    }

    static func turnInput(text: String, image: URL?) -> [[String: Any]] {
        var input: [[String: Any]] = [["type": "text", "text": text]]
        if let image { input.append(["type": "localImage", "path": image.path]) }
        return input
    }

    public func send(_ userTurn: String) throws { try send(userTurn, image: nil) }

    public func send(_ userTurn: String, image: URL?) throws {
        guard proc != nil else { throw LineProcessError.notRunning }
        _ = turns.begin()
        interruptOnTurnId = false
        if threadId == nil { pending.append((userTurn, image)); return }
        try startTurn(userTurn, image: image)
    }

    private func startTurn(_ text: String, image: URL?) throws {
        guard let p = proc, let tid = threadId else { return }
        nextId += 1
        turnRequestId = nextId
        turnId = nil
        try p.write(line: CodexRPC.request(id: nextId, method: "turn/start",
                                           params: ["threadId": tid, "input": Self.turnInput(text: text, image: image)]))
    }

    public func interrupt() {
        guard proc != nil, let interrupted = turns.interrupt() else { return }
        if !pending.isEmpty {
            // 아직 보내지도 않은 턴: 보내지 않고 끝난 것으로 처리
            pending.removeAll()
            _ = turns.finishReceived()
            onEvent?(.turnFinished)
            return
        }
        if turnId != nil { sendTurnInterrupt() } else { interruptOnTurnId = true }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.turns.shouldKill(interrupted) else { return }
            self.proc?.terminate()
        }
        interruptTimer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }

    private func sendTurnInterrupt() {
        guard let p = proc, let tid = threadId, let turn = turnId else { return }
        nextId += 1
        try? p.write(line: CodexRPC.request(id: nextId, method: "turn/interrupt",
                                            params: ["threadId": tid, "turnId": turn]))
    }

    public func stop() {
        interruptTimer?.cancel()
        proc?.onExit = nil
        proc?.onLine = nil
        proc?.terminate()
        proc = nil
    }

    private func handle(line: String) {
        switch CodexRPC.parse(line: line) {
        case .response(let id, let result, let error):
            if error != nil, id == threadRequestId, resumeId != nil {
                // 이어 붙이기 실패 → 새 스레드로
                resumeId = nil
                threadRequestId = 3
                sendThreadRequest()
                return
            }
            if let error, id <= 3 || id == turnRequestId {
                _ = turns.finishReceived()
                onEvent?(.error(error)); return
            }
            if id == 1 {
                try? proc?.write(line: CodexRPC.notification(method: "initialized"))
                sendThreadRequest()
            } else if id == threadRequestId {
                threadId = CodexRPC.threadId(fromThreadStart: result) ?? resumeId
                if let t = threadId { onEvent?(.session(t)) }
                let queued = pending; pending.removeAll()
                for (t, img) in queued { try? startTurn(t, image: img) }
            } else if id == turnRequestId {
                turnId = CodexRPC.turnId(fromTurnStart: result)
                if interruptOnTurnId { interruptOnTurnId = false; sendTurnInterrupt() }
            }
        case .event(let e):
            if e == .turnFinished || { if case .error = e { return true }; return false }() {
                _ = turns.finishReceived()
            }
            onEvent?(e)
        case .ignored:
            break
        }
    }
}
