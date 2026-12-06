import AVFoundation
import AideCore
import ApplicationServices
import AideCore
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
        if !accessibility { missing.append(L("손쉬운 사용", "Accessibility")) }
        if !microphone { missing.append(L("마이크", "Microphone")) }
        if !speech { missing.append(L("음성 인식", "Speech Recognition")) }
        return missing.isEmpty ? nil : L("권한이 필요해요: ", "Permissions needed: ") + missing.joined(separator: ", ") + L(" (시스템 설정 › 개인정보 보호)", " (System Settings › Privacy & Security)")
    }
}
