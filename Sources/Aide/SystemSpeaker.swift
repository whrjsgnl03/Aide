import AVFoundation
import AideCore

final class SystemSpeaker: Speaker {
    private let synth = AVSpeechSynthesizer()
    func speak(_ text: String) {
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "ko-KR")
        synth.speak(u)
    }
    func stop() { synth.stopSpeaking(at: .immediate) }
}
