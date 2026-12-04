import Foundation

enum Keychain {
    private static var cached: String?

    /// `security add-generic-password -a aide -s aide-gemini-key` 로 넣은 Gemini 키.
    /// 앱이 키체인을 직접 읽으면 (자체 서명 앱이라) 매번 로그인 암호 창이 뜨고, Dock 없는 앱이라 그 창에 입력도 안 된다.
    /// 그래서 항목을 만든 /usr/bin/security 로 읽는다 — 이 도구는 항목의 접근 목록에 있어 묻지 않는다.
    static var geminiKey: String? {
        if let cached { return cached }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        p.arguments = ["find-generic-password", "-a", "aide", "-s", "aide-gemini-key", "-w"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        do { try p.run() } catch { return nil }
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { return nil }
        let s = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let s, !s.isEmpty else { return nil }
        cached = s
        return s
    }
}
