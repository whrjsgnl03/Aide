import Foundation

public enum BackendFactory {
    public static func make(_ provider: Provider) -> AgentBackend {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let raw = ProcessInfo.processInfo.environment
        let env = CleanEnvironment.make(from: raw, home: home)
        guard let cua = ExecutableLocator.find("cua-driver", env: raw, home: home) else {
            return UnavailableBackend(message: "cua-driver를 찾을 수 없어요.")
        }
        guard let exe = ExecutableLocator.find(provider.executable, env: raw, home: home) else {
            return UnavailableBackend(message: "\(provider.executable)를 찾을 수 없어요.")
        }
        let model = AideSettings.model(for: provider)
        let effort = AideSettings.effort(for: provider)
        let resume = AideSettings.session(for: provider)
        let ws = AideSettings.workspace
        switch provider {
        case .claude: return ClaudeBackend(claudePath: exe, cuaDriverPath: cua, model: model, effort: effort, resumeId: resume, env: env, workspace: ws)
        case .codex: return CodexBackend(codexPath: exe, cuaDriverPath: cua, model: model, effort: effort, resumeId: resume, env: env, workspace: ws)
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
