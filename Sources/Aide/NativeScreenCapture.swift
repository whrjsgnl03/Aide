import AppKit
import AideCore
import CoreGraphics
import ImageIO
import ScreenCaptureKit
import UniformTypeIdentifiers

/// macOS 14+ ScreenCaptureKit(`SCScreenshotManager`) 기반 내장 화면·창 캡처.
/// `cua-driver` 없이 Aide 자신이 화면 기록 권한으로 직접 찍는다 (선택적 시각 확인·그림 `find` 용).
enum NativeScreenCapture {
    static var hasPermission: Bool { CGPreflightScreenCaptureAccess() }

    /// 주 화면 전체를 메모리 `CGImage` 로 찍는다 (Aide 자신의 물방울·그림판·대화 창은 제외)
    static func captureDisplay(maxDimension: Int = 2400) -> CGImage? {
        guard hasPermission else { return nil }
        return runSync(timeout: 4.0) {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            let mainId = CGMainDisplayID()
            guard let display = content.displays.first(where: { $0.displayID == mainId }) ?? content.displays.first else {
                return nil
            }
            let myBundle = Bundle.main.bundleIdentifier
            let excluded = content.applications.filter { app in
                if let b = myBundle, app.bundleIdentifier == b { return true }
                return app.processID == ProcessInfo.processInfo.processIdentifier
            }
            let filter = SCContentFilter(display: display, excludingApplications: excluded, exceptingWindows: [])
            let cfg = scaledConfig(width: display.width, height: display.height, maxDimension: maxDimension)
            return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
        }
    }

    /// 특정 `windowId` 창 하나를 메모리 `CGImage` 로 찍는다 (창이 뒤에 가려져 있어도 촬영 가능)
    static func captureWindow(windowId: Int, maxDimension: Int = 1280) -> CGImage? {
        guard hasPermission else { return nil }
        return runSync(timeout: 4.0) {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            guard let win = content.windows.first(where: { Int($0.windowID) == windowId }) else { return nil }
            let filter = SCContentFilter(desktopIndependentWindow: win)
            let scale = displayScale(for: win.frame, in: content.displays)
            let w = max(1, Int(win.frame.width * scale))
            let h = max(1, Int(win.frame.height * scale))
            let cfg = scaledConfig(width: w, height: h, maxDimension: maxDimension)
            return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
        }
    }

    /// `CGImage` 를 JPEG 로 인코딩해 workspace/screens 에 저장 (최근 5장만 유지)
    static func saveJPEG(_ image: CGImage, quality: Double = 0.78) -> (url: URL, data: Data)? {
        let outData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(outData, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        let data = outData as Data

        let dir = AideSettings.workspace.appendingPathComponent("screens")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("shot-\(Int(Date().timeIntervalSince1970 * 1000)).jpg")
        do {
            try data.write(to: url, options: .atomic)
            cleanupOldFiles(in: dir, keep: 5)
            return (url, data)
        } catch {
            return nil
        }
    }

    private static func scaledConfig(width: Int, height: Int, maxDimension: Int) -> SCStreamConfiguration {
        let cfg = SCStreamConfiguration()
        cfg.showsCursor = false
        let w = max(1, width), h = max(1, height)
        let longest = max(w, h)
        if maxDimension > 0 && longest > maxDimension {
            let ratio = Double(maxDimension) / Double(longest)
            cfg.width = max(1, Int((Double(w) * ratio).rounded()))
            cfg.height = max(1, Int((Double(h) * ratio).rounded()))
        } else {
            cfg.width = w
            cfg.height = h
        }
        return cfg
    }

    private static func cleanupOldFiles(in dir: URL, keep: Int) {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        let old = files.sorted { $0.lastPathComponent > $1.lastPathComponent }.dropFirst(keep)
        old.forEach { try? fm.removeItem(at: $0) }
    }

    private final class SyncBox<V>: @unchecked Sendable {
        var value: V?
        init() {}
    }

    /// 비동기 ScreenCaptureKit 호출을 백그라운드 스레드에서 동기 대기 (타임아웃 시 박스를 읽지 않아 데이터 레이스 방지)
    private static func runSync<T: Sendable>(timeout: TimeInterval, _ work: @escaping @Sendable () async throws -> T?) -> T? {
        let box = SyncBox<T>()
        let sem = DispatchSemaphore(value: 0)
        Task.detached(priority: .userInitiated) {
            box.value = try? await work()
            sem.signal()
        }
        guard sem.wait(timeout: .now() + timeout) == .success else { return nil }
        return box.value
    }

    private static func displayScale(for frame: CGRect, in displays: [SCDisplay]) -> CGFloat {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        let match = displays.first { $0.frame.contains(center) } ?? displays.first
        guard let id = match?.displayID, let mode = CGDisplayCopyDisplayMode(id), mode.width > 0 else { return 2.0 }
        return max(1.0, CGFloat(mode.pixelWidth) / CGFloat(mode.width))
    }
}
