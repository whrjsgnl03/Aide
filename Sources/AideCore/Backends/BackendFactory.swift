import Foundation

public enum BackendFactory {
    /// resume: 저장된 대화를 이어 붙일지 (연결 테스트는 false — 내 대화에 테스트 문장을 섞지 않는다)
    public static func make(_ provider: Provider, resume: Bool = true) -> AgentBackend {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let raw = ProcessInfo.processInfo.environment
        let env = CleanEnvironment.make(from: raw, home: home)
        guard let cua = ExecutableLocator.find("cua-driver", env: raw, home: home) else {
            return UnavailableBackend(message: L("cua-driver가 필요해요. 메뉴 › AI 연결 › cua-driver 설치하기를 눌러 주세요.", "cua-driver is needed. Choose menu › AI Connection › Install cua-driver."))
        }
        guard let exe = ExecutableLocator.find(provider.executable, env: raw, home: home,
                                               custom: AideSettings.customPath(for: provider)) else {
            return UnavailableBackend(message: L("\(provider.title)를 찾을 수 없어요. 메뉴 › AI 연결에서 경로를 지정해 주세요.", "Can't find \(provider.title). Set its path in menu › AI Connection."))
        }
        let model = AideSettings.model(for: provider)
        let effort = AideSettings.effort(for: provider)
        let resume = resume ? AideSettings.session(for: provider) : nil
        let ws = AideSettings.workspace
        switch provider {
        case .claude: return ClaudeBackend(claudePath: exe, cuaDriverPath: cua, model: model, effort: effort, resumeId: resume, fullTools: AideSettings.fullTools, env: env, workspace: ws)
        case .codex: return CodexBackend(codexPath: exe, cuaDriverPath: cua, model: model, effort: effort, resumeId: resume, fullTools: AideSettings.fullTools, env: env, workspace: ws)
        case .agy: return AgyBackend(agyPath: exe, model: model.map { Provider.agyModelId($0, effort: effort) }, resumeId: resume, env: env, workspace: ws)
        }
    }
}

public final class UnavailableBackend: AgentBackend {
    public var onEvent: ((AgentEvent) -> Void)?
    let message: String
    public init(message: String) { self.message = message }
    public func start() throws { throw Unavailable(message: message) }
    public func send(_ userTurn: String) throws { throw Unavailable(message: message) }
    public func interrupt() {}
    public func stop() {}
    struct Unavailable: LocalizedError { let message: String; var errorDescription: String? { message } }
}
