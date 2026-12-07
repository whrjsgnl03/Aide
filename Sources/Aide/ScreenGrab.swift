import AppKit
import AideCore

/// 질문하는 동안 기본 작업 대상 창을 미리 찍어 둔다 (AI 가 화면 보기 도구를 왕복하지 않게).
/// cua-driver 의 화면 기록 권한으로 찍는다 (약 0.25초, 1280px JPEG).
@MainActor
final class ScreenGrab {
    private var proc: Process?
    private var url: URL?
    private var done = false
    // 사용자가 선택해 둔 글·파일 (같이 읽어 둔다)
    private var selection: SelectionContext?
    private var selectionDone = true
    private var selectionToken = 0

    static var dir: URL {
        let d = AideSettings.workspace.appendingPathComponent("screens")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    func start(pid: Int32?, windowId: Int?) {
        cancel()
        startSelection(pid: pid)
        guard let pid, let windowId, let cua = Connections.cuaDriverPath else { return }
        cleanup()
        let out = Self.dir.appendingPathComponent("shot-\(Int(Date().timeIntervalSince1970 * 1000)).jpg")
        let args = #"{"pid":\#(pid),"window_id":\#(windowId),"include_accessibility_tree":false,"screenshot_out_file":"\#(out.path)","screenshot_format":"jpeg","max_image_dimension":1280}"#
        let p = Process()
        p.executableURL = URL(fileURLWithPath: cua)
        p.arguments = ["call", "get_window_state", args]
        p.standardOutput = Pipe(); p.standardError = Pipe()
        p.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async { self?.done = true }
        }
        url = out; done = false; proc = p
        do { try p.run() } catch { url = nil }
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

    /// 다 찍혔으면 그 파일, 아니면 최대 wait 초 기다렸다가 없으면 nil. 선택해 둔 글·파일도 같이 (못 읽었으면 nil)
    func take(wait: TimeInterval = 0.3, _ completion: @escaping (URL?, SelectionContext?) -> Void) {
        let deadline = Date().addingTimeInterval(max(wait, 0.3))
        func check() {
            let shotReady = url == nil || (done && FileManager.default.fileExists(atPath: url!.path))
            if (shotReady && selectionDone) || Date() >= deadline {
                let u = shotReady ? url : nil
                let sel = selection.flatMap { $0.isEmpty ? nil : $0 }
                completion(u, sel); reset(); return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: check)
        }
        check()
    }

    func cancel() { proc?.terminate(); reset() }
    private func reset() { proc = nil; url = nil; done = false; selectionToken += 1; selection = nil; selectionDone = true }

    /// 오래된 사진은 지운다 (최근 5장만)
    private func cleanup() {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: Self.dir, includingPropertiesForKeys: [.creationDateKey])) ?? []
        let old = files.sorted { $0.lastPathComponent > $1.lastPathComponent }.dropFirst(5)
        old.forEach { try? fm.removeItem(at: $0) }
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
