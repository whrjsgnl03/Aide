import AVFoundation
import AideCore

final class SystemSpeaker: Speaker {
    private let synth = AVSpeechSynthesizer()

    static var installed: [VoiceInfo] {
        AVSpeechSynthesisVoice.speechVoices().map {
            VoiceInfo(identifier: $0.identifier, name: $0.name, language: $0.language, quality: $0.quality.rawValue)
        }
    }

    /// 매번 다시 골라서, 새로 받은 프리미엄 목소리를 바로 쓴다
    static var currentVoice: AVSpeechSynthesisVoice? {
        let saved = UserDefaults.standard.string(forKey: "voice")
        guard let v = VoicePicker.best(installed, saved: saved) else { return AVSpeechSynthesisVoice(language: "ko-KR") }
        return AVSpeechSynthesisVoice(identifier: v.identifier)
    }

    func speak(_ text: String) {
        let u = AVSpeechUtterance(string: text)
        u.voice = Self.currentVoice
        synth.speak(u)
    }
    func stop() { synth.stopSpeaking(at: .immediate) }
}
