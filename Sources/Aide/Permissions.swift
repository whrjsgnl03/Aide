import AVFoundation
import ApplicationServices
import Speech

enum Permissions {
    static func requestAll() {
        AVCaptureDevice.requestAccess(for: .audio) { _ in }
        SFSpeechRecognizer.requestAuthorization { _ in }
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    static var microphone: Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }
    static var speech: Bool { SFSpeechRecognizer.authorizationStatus() == .authorized }
    static var accessibility: Bool { AXIsProcessTrusted() }

    /// 빠진 권한을 한 줄로
    static var missingNotice: String? {
        var missing: [String] = []
        if !accessibility { missing.append("손쉬운 사용") }
        if !microphone { missing.append("마이크") }
        if !speech { missing.append("음성 인식") }
        return missing.isEmpty ? nil : "권한이 필요해요: " + missing.joined(separator: ", ") + " (시스템 설정 › 개인정보 보호)"
    }
}
