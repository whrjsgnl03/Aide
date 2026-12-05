import Foundation
import AideCore

/// 질문하는 동안 기본 작업 대상 창을 미리 찍어 둔다 (AI 가 화면 보기 도구를 왕복하지 않게).
/// cua-driver 의 화면 기록 권한으로 찍는다 (약 0.25초, 1280px JPEG).
@MainActor
final class ScreenGrab {
    private var proc: Process?
    private var url: URL?
    private var done = false

    static var dir: URL {
        let d = AideSettings.workspace.appendingPathComponent("screens")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    func start(pid: Int32?, windowId: Int?) {
        cancel()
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

    /// 다 찍혔으면 그 파일, 아니면 최대 wait 초 기다렸다가 없으면 nil
    func take(wait: TimeInterval = 0.3, _ completion: @escaping (URL?) -> Void) {
        let deadline = Date().addingTimeInterval(wait)
        func check() {
            if done, let u = url, FileManager.default.fileExists(atPath: u.path) { completion(u); reset(); return }
            if Date() >= deadline || url == nil { completion(nil); reset(); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: check)
        }
        check()
    }

    func cancel() { proc?.terminate(); reset() }
    private func reset() { proc = nil; url = nil; done = false }

    /// 오래된 사진은 지운다 (최근 5장만)
    private func cleanup() {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: Self.dir, includingPropertiesForKeys: [.creationDateKey])) ?? []
        let old = files.sorted { $0.lastPathComponent > $1.lastPathComponent }.dropFirst(5)
        old.forEach { try? fm.removeItem(at: $0) }
    }
}
