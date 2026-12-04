import Foundation

/// CLI를 구독 로그인으로만 돌리기 위해 API 라우팅 변수를 지우고, Finder 실행 시의 최소 PATH를 보강한다.
public enum CleanEnvironment {
    static let removedKeys: Set<String> = [
        "ANTHROPIC_BASE_URL", "ANTHROPIC_AUTH_TOKEN", "ANTHROPIC_API_KEY",
        "GEMINI_API_KEY", "GOOGLE_API_KEY", "GOOGLE_GEMINI_BASE_URL",
        "CLAUDECODE", "CLAUDE_PID", "CLAUDE_EFFORT",
    ]
    static let keptKeys: Set<String> = ["CLAUDE_CODE_OAUTH_TOKEN"]
    static let removedPrefixes = ["OPENAI_", "LITELLM_", "MONOROUTER_", "CLAUDE_CODE_", "CMUX_"]   // CLAUDE_CODE_*: 부모 세션에 붙지 않게

    public static func extraPaths(home: String) -> [String] {
        ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "\(home)/.bun/bin", "\(home)/.npm-global/bin"]
    }

    public static func make(from env: [String: String], home: String) -> [String: String] {
        var out = env.filter { key, _ in
            keptKeys.contains(key) ||
            (!removedKeys.contains(key) && !removedPrefixes.contains(where: { key.hasPrefix($0) }))
        }
        var parts = (env["PATH"] ?? "").split(separator: ":").map(String.init)
        for p in extraPaths(home: home).reversed() where !parts.contains(p) { parts.insert(p, at: 0) }
        for p in ["/usr/bin", "/bin", "/usr/sbin", "/sbin"] where !parts.contains(p) { parts.append(p) }
        out["PATH"] = parts.joined(separator: ":")
        return out
    }
}

public enum ExecutableLocator {
    /// custom: 사용자가 메뉴에서 직접 지정한 경로 (있고 실행 가능하면 우선)
    public static func find(_ name: String, env: [String: String], home: String, custom: String? = nil,
                            isExecutable: (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }) -> String? {
        if let custom, isExecutable(custom) { return custom }
        let path = CleanEnvironment.make(from: env, home: home)["PATH"] ?? ""
        for dir in path.split(separator: ":") {
            let candidate = "\(dir)/\(name)"
            if isExecutable(candidate) { return candidate }
        }
        return nil
    }
}
