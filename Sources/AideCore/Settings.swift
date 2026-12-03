import Foundation

public enum Provider: String, CaseIterable {
    case claude, codex, agy
    public var title: String { ["claude": "Claude", "codex": "Codex", "agy": "AGY"][rawValue]! }
    public var executable: String { rawValue }
    public var modelChoices: [String?] { self == .claude ? ["haiku", "sonnet", "opus"] : [nil] }
    public var defaultModel: String? { self == .claude ? "sonnet" : nil }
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
