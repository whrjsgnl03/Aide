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
            ? PromptBuilder.systemPrompt + " 화면 조작은 call_mcp_tool 로 cua-computer-use 도구를 써라. 중간 설명 없이 최종 답만 말하라."
            : PromptBuilder.systemPrompt + " 스킬 문서나 파일을 읽지 말고, 명령도 실행하지 말고, call_mcp_tool 로 cua-computer-use 도구를 바로 써라. 중간 설명 없이 최종 답만 말하라."
    }
    static var instructions: String { instructions(fullTools: AideSettings.fullTools) }

    /// cua-driver 는 agy 전역 설정(cua-computer-use)에 이미 있어 따로 붙이지 않는다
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

    public func send(_ userTurn: String) throws {
        guard let p = proc else { throw LineProcessError.notRunning }
        let text = sentInstructions ? userTurn : Self.firstTurn(userTurn)
        try p.write(line: AgyStreamParser.userLine(text))
        sentInstructions = true
        _ = turns.begin()
    }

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
