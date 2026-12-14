import Foundation

public enum BackendFactory {
    /// CLI 를 못 찾았을 때: 맥은 메뉴바 메뉴, 윈도우·리눅스는 Aide 창의 설정
    public static func notFoundMessage(_ p: Provider, lang: AppLanguage = AppLanguage.current, windows: Bool = !isMacOS) -> String {
        if windows {
            return lang == .ko ? "\(p.title)를 찾을 수 없어요. 설치하고 로그인했는지 확인하고, 그래도 안 되면 Aide 설정 › AI 에서 프로그램 경로를 지정해 주세요."
                               : "Can't find \(p.title). Make sure it's installed and signed in, or set its program path in Aide Settings › AI."
        }
        return lang == .ko ? "\(p.title)를 찾을 수 없어요. 메뉴 › AI 연결에서 경로를 지정해 주세요." : "Can't find \(p.title). Set its path in menu › AI Connection."
    }
    public static var isMacOS: Bool {
        #if os(macOS)
        return true
        #else
        return false
        #endif
    }

    /// resume: 저장된 대화를 이어 붙일지 (연결 테스트는 false — 내 대화에 테스트 문장을 섞지 않는다)
    public static func make(_ provider: Provider, resume: Bool = true) -> AgentBackend {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let raw = ProcessInfo.processInfo.environment
        let env = CleanEnvironment.make(from: raw, home: home)
        guard let exe = ExecutableLocator.find(provider.executable, env: raw, home: home,
                                               custom: AideSettings.customPath(for: provider)) else {
            return UnavailableBackend(message: notFoundMessage(provider))
        }
        let model = AideSettings.model(for: provider)
        let effort = AideSettings.effort(for: provider)
        let resume = resume ? AideSettings.session(for: provider) : nil
        let ws = AideSettings.workspace
        switch provider {
        case .claude: return ClaudeBackend(claudePath: exe, model: model, effort: effort, resumeId: resume, fullTools: AideSettings.fullTools, env: env, workspace: ws)
        case .codex: return CodexBackend(codexPath: exe, model: model, effort: effort, resumeId: resume, fullTools: AideSettings.fullTools, env: env, workspace: ws)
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
