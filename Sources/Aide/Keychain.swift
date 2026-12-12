import AppKit
import AideCore

/// 음성 API 키 보관 (로그인 키체인, account "aide").
/// 앱이 키체인을 직접 읽으면 (자체 서명이라) 매번 암호 창이 뜨고, Dock 없는 앱이라 그 창에 입력도 안 된다.
/// 그래서 /usr/bin/security 로 쓰고 읽는다 — 이 도구가 만든 항목은 이 도구가 묻지 않고 읽는다.
enum Keychain {
    /// 없는 키도 기억한다(nil). 화면(SwiftUI body)이 그릴 때마다 읽는데, 없는 키를 매번 `security` 로 다시 찾으면
    /// `waitUntilExit` 가 그리는 도중 런루프를 돌려 SwiftUI 갱신이 멈췄다 — 설정 화면이 AI·모델을 바꿔도 옛 값으로 남던 원인 (2026-12-12).
    private static var cache: [VoiceKeys.Kind: String?] = [:]

    static func read(_ kind: VoiceKeys.Kind) -> String? {
        if let c = cache[kind] { return c }
        let (ok, out) = run(["find-generic-password", "-a", "aide", "-s", kind.service, "-w"])
        let key = ok ? VoiceKeys.clean(out) : nil
        cache[kind] = .some(key)
        return key
    }

    @discardableResult
    static func save(_ kind: VoiceKeys.Kind, key: String) -> Bool {
        cache[kind] = nil   // 다음 read 때 다시 찾음
        return run(["add-generic-password", "-U", "-a", "aide", "-s", kind.service, "-w", key]).ok
    }

    static func delete(_ kind: VoiceKeys.Kind) {
        cache[kind] = nil
        _ = run(["delete-generic-password", "-a", "aide", "-s", kind.service])
    }

    /// 아무 항목 (서비스·계정 지정) — 폰 연결 비밀 등
    static func readItem(service: String, account: String) -> String? {
        let (ok, out) = run(["find-generic-password", "-a", account, "-s", service, "-w"])
        let v = out.trimmingCharacters(in: .whitespacesAndNewlines)
        return ok && !v.isEmpty ? v : nil
    }
    @discardableResult
    static func saveItem(service: String, account: String, value: String) -> Bool {
        run(["add-generic-password", "-U", "-a", account, "-s", service, "-w", value]).ok
    }
    static func deleteItem(service: String, account: String) {
        _ = run(["delete-generic-password", "-a", account, "-s", service])
    }

    /// 예전 이름 (Gemini 만 있던 시절)
    static var geminiKey: String? { read(.gemini) }

    private static func run(_ args: [String]) -> (ok: Bool, out: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        do { try p.run() } catch { return (false, "") }
        p.waitUntilExit()
        let s = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return (p.terminationStatus == 0, s)
    }

    /// 키가 실제로 동작하는지 (가벼운 요청 하나)
    static func check(_ kind: VoiceKeys.Kind, key: String, done: @escaping (Bool, String) -> Void) {
        URLSession.shared.dataTask(with: VoiceKeys.checkRequest(kind, key: key)) { _, resp, err in
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            DispatchQueue.main.async {
                if code == 200 { done(true, L("\(kind.title) 키가 동작해요 ✓", "\(kind.title) key works ✓")) }
                else if let err { done(false, L("\(kind.title) 키 확인 실패: \(err.localizedDescription)", "\(kind.title) key check failed: \(err.localizedDescription)")) }
                else { done(false, L("\(kind.title) 키가 거부됐어요 (HTTP \(code)). 키를 다시 확인해 주세요.", "\(kind.title) key was rejected (HTTP \(code)). Please check the key.")) }
            }
        }.resume()
    }
}

/// 키 입력 창
@MainActor
enum KeyEntry {
    /// 저장하면 true
    static func ask(_ kind: VoiceKeys.Kind) -> (saved: Bool, deleted: Bool) {
        let existing = Keychain.read(kind)
        let alert = NSAlert()
        alert.messageText = L("\(kind.title) API 키", "\(kind.title) API key")
        alert.informativeText = (existing == nil ? L("아직 키가 없어요.", "No key yet.") : L("저장된 키가 있어요. 새 키를 넣으면 바뀌어요.", "A key is saved. Entering a new one replaces it."))
            + L("\n키는 이 맥의 키체인에만 저장돼요.\n키 만들기: \(kind.helpURL)", "\nThe key is stored only in this Mac's Keychain.\nGet a key: \(kind.helpURL)")
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 340, height: 24))
        field.placeholderString = kind == .gemini ? L("AIza… 또는 AQ.…", "AIza… or AQ.…") : "sk-…"
        alert.accessoryView = field
        alert.addButton(withTitle: L("저장", "Save"))
        alert.addButton(withTitle: L("취소", "Cancel"))
        if existing != nil { alert.addButton(withTitle: L("키 지우기", "Delete key")) }
        NSApp.activate(ignoringOtherApps: true)   // Dock 없는 앱이라 앞으로 가져와야 입력이 된다
        alert.window.initialFirstResponder = field
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            guard let key = VoiceKeys.clean(field.stringValue) else { return (false, false) }
            return (Keychain.save(kind, key: key), false)
        case .alertThirdButtonReturn:
            Keychain.delete(kind)
            return (false, true)
        default:
            return (false, false)
        }
    }
}
