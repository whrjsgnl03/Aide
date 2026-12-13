import AppKit
import AideCore

/// 질문하는 동안 기본 작업 대상 창의 접근성 프리-스냅샷(요소 번호 e1, e2…)과 선택된 글·파일을 미리 읽어 둔다.
/// 스크린샷 없이 초고속(≤0.35초)으로 읽어 AI 가 첫 턴에 바로 행동할 수 있게 한다.
@MainActor
final class ScreenGrab {
    private var snapshot: String?
    private var snapshotDone = true
    private var snapshotToken = 0
    // 사용자가 선택해 둔 글·파일 (같이 읽어 둔다)
    private var selection: SelectionContext?
    private var selectionDone = true
    private var selectionToken = 0

    func start(pid: Int32?, windowId: Int?) {
        cancel()
        // Aide 자기 창이 맨 앞이면 읽지 않는다 — 뒤 스레드에서 자기 AX 를 읽으면 앱이 멈춘다 (OwnProcess)
        let pid = OwnProcess.externalTarget(pid)
        startSelection(pid: pid)
        startPreSnapshot(pid: pid, windowId: windowId)
    }

    /// Aide Chrome 확장이 동작하는 Chromium 계열 브라우저(Chrome · Aside · Arc · Brave · Edge)
    private static let extensionBrowserBundleIds: Set<String> = [
        "com.google.Chrome",
        "com.google.Chrome.canary",
        "at.studio.AsideBrowser",
        "company.thebrowser.Browser",
        "com.brave.Browser",
        "com.microsoft.edgemac",
    ]

    private func startPreSnapshot(pid: Int32?, windowId: Int?) {
        snapshotToken += 1
        snapshot = nil
        guard let pid else { snapshotDone = true; return }
        snapshotDone = false
        let token = snapshotToken
        let bundleId = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? ""
        let isExtBrowser = Self.extensionBrowserBundleIds.contains(bundleId)
        DispatchQueue.global(qos: .userInitiated).async {
            // Chrome/Aside 등 확장 연결 브라우저가 맨 앞이면 DOM 프리-스냅샷을 최우선으로 읽어 첫 턴 chrome_read 를 생략한다
            let snap: String?
            if isExtBrowser, ChromeHub.shared.extensionConnected,
               let chromeSnap = ChromeHub.shared.captureActiveTabSnapshot(budget: 0.35) {
                snap = chromeSnap
            } else {
                snap = MacAutomationEngine.shared.capturePreSnapshot(pid: pid, windowId: windowId, budget: 0.35)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self, token == self.snapshotToken else { return }
                self.snapshot = snap; self.snapshotDone = true
            }
        }
    }

    private func startSelection(pid: Int32?) {
        selectionToken += 1
        selection = nil
        guard let pid else { selectionDone = true; return }
        selectionDone = false
        let token = selectionToken
        let finder = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.apple.finder"
        DispatchQueue.global(qos: .userInitiated).async {
            let sel = SelectionReader.read(pid: pid, finder: finder)
            DispatchQueue.main.async { [weak self] in
                guard let self, token == self.selectionToken else { return }
                self.selection = sel; self.selectionDone = true
            }
        }
    }

    /// 프리-스냅샷과 선택 컨텍스트가 준비되면 전달 (최대 wait 초 대기)
    func take(wait: TimeInterval = 0.35, _ completion: @escaping (String?, SelectionContext?) -> Void) {
        let deadline = Date().addingTimeInterval(max(wait, 0.35))
        func check() {
            if (snapshotDone && selectionDone) || Date() >= deadline {
                let snap = snapshot.flatMap { $0.isEmpty ? nil : $0 }
                let sel = selection.flatMap { $0.isEmpty ? nil : $0 }
                completion(snap, sel); reset(); return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.03, execute: check)
        }
        check()
    }

    func cancel() { reset() }
    private func reset() {
        snapshotToken += 1; snapshot = nil; snapshotDone = true
        selectionToken += 1; selection = nil; selectionDone = true
    }
}

/// 맨 앞 앱에서 선택해 둔 글(손쉬운 사용 API)과, Finder 면 선택한 파일 경로를 읽는다. 키보드·클립보드는 건드리지 않는다.
enum SelectionReader {
    static func read(pid: Int32, finder: Bool) -> SelectionContext {
        var text: String?
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.3)
        var f: CFTypeRef?
        if AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &f) == .success, let f,
           CFGetTypeID(f) == AXUIElementGetTypeID() {
            let el = f as! AXUIElement
            AXUIElementSetMessagingTimeout(el, 0.3)
            var v: CFTypeRef?
            if AXUIElementCopyAttributeValue(el, kAXSelectedTextAttribute as CFString, &v) == .success { text = v as? String }
        }
        return SelectionContext(text: text, files: finder ? finderSelection() : [])
    }

    /// Finder 에서 선택한 항목 (처음 한 번 "Finder 제어" 허락을 묻는다). 1.5초 넘으면 포기
    static func finderSelection() -> [String] {
        let script = """
        tell application "Finder"
          set out to ""
          repeat with i in (get selection)
            set out to out & POSIX path of (i as alias) & linefeed
          end repeat
          return out
        end tell
        """
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", script]
        let out = Pipe()
        p.standardOutput = out; p.standardError = Pipe()
        let sem = DispatchSemaphore(value: 0)
        p.terminationHandler = { _ in sem.signal() }
        do { try p.run() } catch { return [] }
        if sem.wait(timeout: .now() + 1.5) == .timedOut { p.terminate(); return [] }
        let s = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return s.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
    }
}
