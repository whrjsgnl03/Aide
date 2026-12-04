import Foundation

public enum Provider: String, CaseIterable {
    case claude, codex, agy
    public var title: String { ["claude": "Claude", "codex": "Codex", "agy": "AGY"][rawValue]! }
    public var executable: String { rawValue }
    public var modelChoices: [String?] {
        switch self {
        case .claude: return ["haiku", "sonnet", "opus"]
        // agy models 로 확인한 목록. 실측: hydrogen-low 7.1s, carbon-low 10.3s, neon-low 21s (기본 Orchestrator 는 30s+)
        case .agy: return ["gemini-4-hydrogen-low", "gemini-4-carbon-low", "gemini-4-neon-low",
                           "gemini-4-hydrogen-medium", "gemini-4-neon-high"]
        case .codex: return [nil]
        }
    }
    public var defaultModel: String? {
        switch self {
        case .claude: return "sonnet"
        case .agy: return "gemini-4-hydrogen-low"
        case .codex: return nil
        }
    }

    public static func modelLabel(_ id: String) -> String {
        let names: [String: String] = [
            "gemini-4-hydrogen-low": "Gemini 4 Hydrogen · Low (가장 빠름)",
            "gemini-4-carbon-low": "Gemini 4 Carbon · Low",
            "gemini-4-neon-low": "Gemini 4 Neon · Low",
            "gemini-4-hydrogen-medium": "Gemini 4 Hydrogen · Medium",
            "gemini-4-neon-high": "Gemini 4 Neon · High (느림)",
            "gemini-3.8-flash-tts": "Gemini 3.8 Flash (음질 좋음)",
            "gemini-3.8-flash-lite-tts": "Gemini 3.8 Flash Lite (더 저렴)",
        ]
        return names[id] ?? id
    }
}

public enum AideSettings {
    static var d: UserDefaults { .standard }

    public static var provider: Provider {
        get { Provider(rawValue: d.string(forKey: "provider") ?? "") ?? .claude }
        set { d.set(newValue.rawValue, forKey: "provider") }
    }
    public static var speakAnswers: Bool {
        get { d.object(forKey: "speakAnswers") as? Bool ?? true }
        set { d.set(newValue, forKey: "speakAnswers") }
    }
    public static func model(for p: Provider) -> String? {
        d.string(forKey: "model.\(p.rawValue)") ?? p.defaultModel
    }
    public static func setModel(_ m: String?, for p: Provider) {
        d.set(m, forKey: "model.\(p.rawValue)")
    }
    public static var workspace: URL {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Aide/workspace")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
