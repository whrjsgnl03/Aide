import AVFoundation
import AideCore

/// 맥 목소리 또는 OpenAI 음성(MonoRouter)으로 읽는다. OpenAI 가 실패하면 맥 목소리로 대신 읽는다.
final class SystemSpeaker: NSObject, Speaker {
    private let synth = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var task: URLSessionDataTask?
    private var token = 0
    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.httpMaximumConnectionsPerHost = 2      // 연결을 재사용해 TLS 시간을 아낀다
        return URLSession(configuration: c)
    }()

    static var installed: [VoiceInfo] {
        AVSpeechSynthesisVoice.speechVoices().map {
            VoiceInfo(identifier: $0.identifier, name: $0.name, language: $0.language, quality: $0.quality.rawValue)
        }
    }

    static var savedChoice: VoiceChoice? {
        UserDefaults.standard.string(forKey: "voice").map(VoiceChoice.init(id:))
    }

    /// 맥 목소리 중 쓸 것 (OpenAI 를 골랐어도 실패 대비용으로 필요)
    static var appleVoice: AVSpeechSynthesisVoice? {
        var saved: String?
        if case .apple(let id)? = savedChoice { saved = id }
        guard let v = VoicePicker.best(installed, saved: saved) else { return AVSpeechSynthesisVoice(language: "ko-KR") }
        return AVSpeechSynthesisVoice(identifier: v.identifier)
    }

    func speak(_ text: String) {
        stop()
        if case .openAI(let voice)? = Self.savedChoice, let env = MonoRouterEnv.load() {
            speakRemote(text, voice: voice, env: env)
        } else {
            speakApple(text)
        }
    }

    /// 질문을 시작할 때 미리 연결해 둔다 (DNS·TLS 시간 절약). OpenAI 목소리일 때만.
    func prepare() {
        guard case .openAI? = Self.savedChoice, let env = MonoRouterEnv.load(),
              let url = URL(string: env.base + "/v1/models") else { return }
        var r = URLRequest(url: url)
        r.httpMethod = "HEAD"
        r.setValue("Bearer \(env.key)", forHTTPHeaderField: "Authorization")
        Self.session.dataTask(with: r).resume()
    }

    func stop() {
        token += 1
        task?.cancel(); task = nil
        player?.stop(); player = nil
        synth.stopSpeaking(at: .immediate)
    }

    private func speakApple(_ text: String) {
        let u = AVSpeechUtterance(string: text)
        u.voice = Self.appleVoice
        synth.speak(u)
    }

    private func speakRemote(_ text: String, voice: String, env: MonoRouterEnv) {
        let my = token
        let started = Date()
        let req = OpenAITTS.request(text: text, voice: voice, env: env)
        task = Self.session.dataTask(with: req) { [weak self] data, resp, err in
            DispatchQueue.main.async {
                guard let self, my == self.token else { return }   // 그새 멈췄거나 다음 답이 왔다
                self.task = nil
                let ok = (resp as? HTTPURLResponse)?.statusCode == 200
                if ok, let data, let p = try? AVAudioPlayer(data: data) {
                    self.player = p
                    p.play()
                    NSLog("Aide: OpenAI 음성 재생 (%.1fs)", Date().timeIntervalSince(started))
                } else {
                    NSLog("Aide: OpenAI 음성 실패 (\(err?.localizedDescription ?? "status \((resp as? HTTPURLResponse)?.statusCode ?? 0)")) → 맥 목소리")
                    self.speakApple(text)
                }
            }
        }
        task?.resume()
    }
}
