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

    /// Node 버전 관리 도구로 깐 CLI(npm i -g …)가 있는 곳. 셸 설정에서만 PATH 에 들어가서 Finder 로 켠 앱은 모른다.
    /// nvm 은 버전마다 폴더가 따로라 최신부터.
    static func nodeManagerPaths(home: String) -> [String] {
        let nvm = "\(home)/.nvm/versions/node"
        let versions = ((try? FileManager.default.contentsOfDirectory(atPath: nvm)) ?? [])
            .filter { $0.hasPrefix("v") }
            .sorted { $0.compare($1, options: .numeric) == .orderedDescending }
        return versions.map { "\(nvm)/\($0)/bin" } + [
            "\(home)/.volta/bin", "\(home)/.local/share/fnm/aliases/default/bin",
            "\(home)/Library/Application Support/fnm/aliases/default/bin",
            "\(home)/.local/share/mise/shims", "\(home)/.asdf/shims", "\(home)/Library/pnpm",
        ]
    }

    public static func make(from env: [String: String], home: String, windows: Bool = Platform.isWindows) -> [String: String] {
        var out = env.filter { key, _ in
            keptKeys.contains(key) ||
            (!removedKeys.contains(key) && !removedPrefixes.contains(where: { key.hasPrefix($0) }))
        }
        if windows {
            // 윈도우: 키 이름이 보통 "Path", 구분자는 ";"
            let key = out.keys.first { $0.uppercased() == "PATH" } ?? "Path"
            var parts = (out[key] ?? "").split(separator: ";").map(String.init)
            for p in windowsExtraPaths(home: home).reversed() where !parts.contains(p) { parts.insert(p, at: 0) }
            out[key] = parts.joined(separator: ";")
            return out
        }
        var parts = (env["PATH"] ?? "").split(separator: ":").map(String.init)
        for p in extraPaths(home: home).reversed() where !parts.contains(p) { parts.insert(p, at: 0) }
        for p in ["/usr/bin", "/bin", "/usr/sbin", "/sbin"] where !parts.contains(p) { parts.append(p) }
        for p in nodeManagerPaths(home: home) where !parts.contains(p) { parts.append(p) }   // 맨 뒤: 원래 찾던 게 먼저
        out["PATH"] = parts.joined(separator: ":")
        return out
    }

    /// 윈도우에서 CLI 가 깔리는 곳: Claude 공식 설치(.local\bin), Antigravity 공식 설치(AppData\Local\agy\bin), npm 전역, bun
    public static func windowsExtraPaths(home: String) -> [String] {
        [home + #"\.local\bin"#, home + #"\AppData\Local\agy\bin"#, home + #"\AppData\Roaming\npm"#, home + #"\.bun\bin"#]
    }
}

public enum ExecutableLocator {
    /// 윈도우의 isExecutableFile 은 확장자만 보고 없는 .cmd 도 true 라서(실제 CI 에서 확인) 파일이 진짜 있는지 본다
    public static func runnable(_ path: String) -> Bool {
        #if os(Windows)
        var dir: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &dir) && !dir.boolValue
        #else
        return FileManager.default.isExecutableFile(atPath: path)
        #endif
    }

    /// custom: 사용자가 메뉴에서 직접 지정한 경로 (있고 실행 가능하면 우선)
    public static func find(_ name: String, env: [String: String], home: String, custom: String? = nil,
                            windows: Bool = Platform.isWindows,
                            isExecutable: (String) -> Bool = ExecutableLocator.runnable) -> String? {
        if let custom, isExecutable(custom) { return custom }
        let clean = CleanEnvironment.make(from: env, home: home, windows: windows)
        if windows {
            let path = clean.first { $0.key.uppercased() == "PATH" }?.value ?? ""
            // 모든 폴더에서 .exe 먼저 (공식 설치), 없으면 npm 이 만드는 .cmd
            for ext in [".exe", ".cmd", ".bat"] {
                for dir in path.split(separator: ";") {
                    let candidate = "\(dir)\\\(name)\(ext)"
                    if isExecutable(candidate) { return candidate }
                }
            }
            return nil
        }
        for dir in (clean["PATH"] ?? "").split(separator: ":") {
            let candidate = "\(dir)/\(name)"
            if isExecutable(candidate) { return candidate }
        }
        return nil
    }
}
