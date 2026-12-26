import Foundation

/// agy 는 중단 메시지를 지원하지 않아 interrupt 는 프로세스를 끊는다 (→ .exited, 다음 질문 때 새로 띄움)
public final class AgyBackend: AgentBackend {
    public var onEvent: ((AgentEvent) -> Void)?

    private let agyPath: String, model: String?, resumeId: String?
    private let env: [String: String], workspace: URL
    private var proc: LineProcess?
    private var parser = AgyStreamParser()
    private var sentInstructions = false
    /// 켜진 뒤 첫 질문인지 (이어 붙인 대화여도 최신 지시를 다시 붙인다 — 지시는 버전마다 바뀐다)
    var needsInstructions: Bool { !sentInstructions }

    static func firstTurn(_ userTurn: String) -> String { instructions + "\n\n" + userTurn }
    private var turns = TurnTracker()

    static func instructions(fullTools: Bool) -> String {
        fullTools
            ? PromptBuilder.systemPrompt + L(" 화면 조작은 call_mcp_tool 로 \(PromptBuilder.toolServer) 도구를 써라. 중간 설명 없이 최종 답만 말하라.",
                                             " For screen control use the \(PromptBuilder.toolServer) tools via call_mcp_tool. Give only the final answer, no running commentary.")
            : PromptBuilder.systemPrompt + L(" 스킬 문서나 파일을 읽지 말고, 명령도 실행하지 말고, call_mcp_tool 로 \(PromptBuilder.toolServer) 도구를 바로 써라. 중간 설명 없이 최종 답만 말하라.",
                                             " Don't read skill docs or files and don't run commands; use the \(PromptBuilder.toolServer) tools via call_mcp_tool directly. Give only the final answer, no running commentary.")
    }
    static func instructions(fullTools: Bool, macTools: Bool) -> String {
        instructions(fullTools: fullTools) + (macTools ? "\n\n" + toolGuide : "")
    }
    static var instructions: String { instructions(fullTools: AideSettings.fullTools, macTools: !Platform.isWindows) }

    /// Aide 도구 사용법 (맥). 이게 없으면 AGY 가 첫 작업 때 도구 설명 파일부터 읽느라 왕복을 더 쓴다.
    static let toolGuide: String = {
        func lines(_ server: String, _ tools: [[String: Any]]) -> String {
            let prefix = "mcp__\(server.replacingOccurrences(of: "-", with: "_"))__"
            return "\(server):\n" + tools.map { String(ToolSignature.line(server: server, tool: $0).dropFirst(prefix.count)) }.joined(separator: "\n")
        }
        return """
        [aide-mac·aide-chrome 도구 사용법 — 여기 다 있으니 도구 설명·스키마 파일을 읽지 말고 call_mcp_tool 로 바로 불러라. 이어지는 행동은 mac_batch·chrome_batch 한 번으로 묶어라. ? 는 선택 인자.]
        """ + "\n" + lines("aide-mac", MacMCP.tools) + "\n" + lines("aide-chrome", ChromeMCP.allTools)
    }()

    /// aide-mac 과 aide-chrome 은 AgyMCPConfig 가 agy 전역 설정에 등록한다
    public init(agyPath: String, model: String?, resumeId: String? = nil, env: [String: String], workspace: URL) {
        self.agyPath = agyPath; self.model = model; self.resumeId = resumeId; self.env = env; self.workspace = workspace
    }

    func arguments() -> [String] {
        var a = ["--print=", "--input-format", "stream-json", "--output-format", "stream-json",
                 "--dangerously-skip-permissions"]
        if let m = model { a += ["--model", m] }
        if let r = resumeId { a += ["--conversation", r] }
        return a
    }

    public func start() throws {
        let p = LineProcess(executable: agyPath, arguments: arguments(), environment: env, cwd: workspace)
        p.onLine = { [weak self] line in
            guard let self else { return }
            for e in self.parser.events(fromLine: line) {
                if e == .turnFinished || { if case .error = e { return true }; return false }() { _ = self.turns.finishReceived() }
                self.onEvent?(e)
            }
        }
        p.onExit = { [weak self, weak p] code in
            guard let self else { return }
            let wasInTurn = self.turns.inTurn
            self.turns.reset()
            if wasInTurn, code != 0, code != 15, let tail = p?.stderrTail, !tail.isEmpty { self.onEvent?(.error(tail)) }
            self.onEvent?(.exited)
        }
        try p.start()
        proc = p
    }

    static func withImage(_ text: String, image: URL?) -> String {
        guard let image else { return text }
        return L("[화면 사진 파일: \(image.path) — 화면을 봐야 하면 이 이미지 파일을 먼저 보라]\n", "[Screenshot file: \(image.path) — look at this image first if you need to see the screen]\n") + text
    }

    public func send(_ userTurn: String) throws { try send(userTurn, image: nil) }

    public func send(_ userTurn: String, image: URL?) throws {
        guard let p = proc else { throw LineProcessError.notRunning }
        let turn = Self.withImage(userTurn, image: image)
        let text = sentInstructions ? turn : Self.firstTurn(turn)
        try p.write(line: AgyStreamParser.userLine(text))
        sentInstructions = true
        _ = turns.begin()
    }

    public var interruptEndsProcess: Bool { true }

    public func interrupt() {
        guard turns.interrupt() != nil else { return }
        proc?.terminate()
    }

    public func stop() {
        proc?.onExit = nil
        proc?.onLine = nil
        proc?.terminate()
        proc = nil
    }
}
