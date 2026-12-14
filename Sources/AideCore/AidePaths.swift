import Foundation

/// Aide 데이터 폴더 (OS 마다 다름). 맥: ~/Library/Application Support/Aide
/// 윈도우: %APPDATA%\Aide · 리눅스: $XDG_DATA_HOME/Aide (없으면 ~/.local/share/Aide)
public enum AidePaths {
    public static var support: URL { support(environment: ProcessInfo.processInfo.environment) }

    static func support(environment env: [String: String]) -> URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        #if os(macOS)
        return home.appendingPathComponent("Library/Application Support/Aide")
        #elseif os(Windows)
        if let a = env["APPDATA"], !a.isEmpty { return URL(fileURLWithPath: a).appendingPathComponent("Aide") }
        return home.appendingPathComponent("AppData/Roaming/Aide")
        #else
        if let x = env["XDG_DATA_HOME"], !x.isEmpty { return URL(fileURLWithPath: x).appendingPathComponent("Aide") }
        return home.appendingPathComponent(".local/share/Aide")
        #endif
    }
}
