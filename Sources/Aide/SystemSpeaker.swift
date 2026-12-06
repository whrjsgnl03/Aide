import AVFoundation
import AideCore

/// 맥 목소리 또는 OpenAI 음성(MonoRouter)으로 문장을 차례로 읽는다.
/// OpenAI 는 문장마다 바로 요청을 보내 미리 받아 두고, 받은 순서가 아니라 들어온 순서대로 재생한다.
/// 요청이 실패한 문장은 맥 목소리로 대신 읽는다.
final class SystemSpeaker: NSObject, Speaker, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
    private final class Item {
        let text: String
        var data: Data?
        var failed = false
        var task: URLSessionDataTask?
        init(text: String) { self.text = text }
    }

    private let synth = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var queue: [Item] = []
    private var playing = false
    private var token = 0
    private lazy var gemini: GeminiStreamPlayer = {
        let g = GeminiStreamPlayer(session: Self.session)
        g.onFallback = { [weak self] text in
            guard let self else { return }
            self.geminiFallback = true
            self.synth.speak(self.utterance(text))
        }
        return g
    }()
    private var geminiFallback = false
    let local = SupertonicService()

    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.httpMaximumConnectionsPerHost = 4      // 연결을 재사용해 TLS 시간을 아낀다
        return URLSession(configuration: c)
    }()

    override init() {
        super.init()
        synth.delegate = self
    }

    /// 앱 시작 때: 로컬 음성이면 모델을 미리 불러 둔다
    func warmUpIfLocal() {
        if case .local? = Self.savedChoice { local.warm() }
    }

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
        guard let v = VoicePicker.best(installed, saved: saved) else { return AVSpeechSynthesisVoice(language: AppLanguage.current.speechLocale) }
        return AVSpeechSynthesisVoice(identifier: v.identifier)
    }

    /// 질문을 시작할 때 미리 연결해 둔다 (DNS·TLS 시간 절약). 인터넷 목소리일 때만.
    func prepare() {
        var r: URLRequest
        switch Self.savedChoice {
        case .local?:
            local.warm()
            return
        case .openAI?:
            guard let env = Self.openAIConfig, let url = URL(string: env.base + "/v1/models") else { return }
            r = URLRequest(url: url)
            r.setValue("Bearer \(env.key)", forHTTPHeaderField: "Authorization")
        case .gemini?:
            guard let key = Keychain.geminiKey else { return }
            r = URLRequest(url: URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(GeminiTTS.model)")!)
            r.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        default:
            return
        }
        r.httpMethod = "HEAD"
        Self.session.dataTask(with: r).resume()
    }

    /// OpenAI 음성 연결: 메뉴에서 넣은 OpenAI 키 → 없으면 MonoRouter
    static var openAIConfig: MonoRouterEnv? {
        VoiceKeys.openAIConfig(userKey: Keychain.read(.openAI), mono: MonoRouterEnv.load())
    }

    /// 지금 나가는 소리 크기 0…1 (맥 목소리는 잴 수 없어 0)
    var outputLevel: CGFloat {
        if let p = player, p.isPlaying {
            p.updateMeters()
            let db = p.averagePower(forChannel: 0)          // -160…0
            return CGFloat(max(0, min(1, (db + 45) / 40)))
        }
        if gemini.isActive { return gemini.level }
        return 0
    }

    /// 읽는 중이거나 읽을 문장이 남아 있음
    var isSpeaking: Bool {
        synth.isSpeaking || playing || !queue.isEmpty || player?.isPlaying == true || gemini.isActive || geminiFallback
    }

    func speak(_ text: String) {
        switch Self.savedChoice {
        case .gemini(let voice)?:
            if let key = Keychain.geminiKey { gemini.enqueue(text, voice: voice, key: key); return }
        case .openAI(let voice)?:
            if let env = Self.openAIConfig { enqueueRemote(text, voice: voice, env: env); return }
        case .local(let voice)?:
            if LocalTTS.isInstalled {
                // 긴 문장은 쉼표에서 나눠 앞부분부터 바로 읽는다
                for part in SpokenText.clauses(text, maxLength: AppLanguage.current == .ko ? 25 : 60) { enqueueLocal(part, voice: voice) }
                return
            }
        default:
            break
        }
        synth.speak(utterance(text))   // 맥 목소리는 알아서 차례로 읽는다
    }

    // MARK: 바로 짧게 대답 (미리 만들어 둔 음성)

    /// 목소리별 짧은 대답 소리 (choice id + 문장 → 소리)
    private var ackCache: [String: Data] = [:]

    private func ackKey(_ phrase: String) -> String? {
        guard let c = Self.savedChoice else { return nil }
        if case .gemini = c { return c.id + "|" + GeminiTTS.model + "|" + phrase }
        return c.id + "|" + phrase
    }

    /// 지금 목소리로 짧은 대답들을 미리 만들어 둔다 (앱 시작·목소리 바꿀 때)
    func warmAcks() {
        guard let choice = Self.savedChoice else { return }
        for phrase in Ack.phrases {
            guard let key = ackKey(phrase), ackCache[key] == nil else { continue }
            switch choice {
            case .apple: return   // 맥 목소리는 바로 읽으니 필요 없다
            case .gemini(let voice):
                guard let k = Keychain.read(.gemini) else { return }
                Task { [weak self] in
                    guard let self, let pcm = await self.gemini.fetchAll(phrase, voice: voice, key: k) else { return }
                    await MainActor.run { self.ackCache[key] = pcm }
                }
            case .openAI(let voice):
                guard let env = Self.openAIConfig else { return }
                Self.session.dataTask(with: OpenAITTS.request(text: phrase, voice: voice, env: env)) { [weak self] data, resp, _ in
                    guard (resp as? HTTPURLResponse)?.statusCode == 200, let data else { return }
                    DispatchQueue.main.async { self?.ackCache[key] = data }
                }.resume()
            case .local(let voice):
                guard LocalTTS.isInstalled else { return }
                local.synthesize(phrase, voice: voice) { [weak self] url in
                    guard let url, let data = try? Data(contentsOf: url) else { return }
                    try? FileManager.default.removeItem(at: url)
                    self?.ackCache[key] = data
                }
            }
        }
    }

    /// 짧은 대답을 바로 들려준다 (준비 안 됐으면 건너뜀). 이어지는 답은 그 뒤에 읽힌다.
    func acknowledge(_ phrase: String) {
        guard let choice = Self.savedChoice else { synth.speak(utterance(phrase)); return }
        if case .apple = choice { synth.speak(utterance(phrase)); return }
        guard let key = ackKey(phrase), let data = ackCache[key] else {
            AideLog.write("ack: '\(phrase)' 아직 준비 안 됨 → 건너뜀"); warmAcks(); return
        }
        AideLog.write("ack: '\(phrase)' 바로 재생")
        if case .gemini = choice {
            gemini.enqueueReady(pcm: data, text: phrase)
        } else {
            let item = Item(text: phrase)
            item.data = data
            queue.append(item)
            playNext()
        }
    }

    func stop() {
        token += 1
        queue.forEach { $0.task?.cancel() }
        queue.removeAll()
        playing = false
        player?.stop(); player = nil
        gemini.stop()
        local.cancelAll()
        geminiFallback = false
        synth.stopSpeaking(at: .immediate)
    }

    // MARK: - 내부

    private func utterance(_ text: String) -> AVSpeechUtterance {
        let u = AVSpeechUtterance(string: text)
        u.voice = Self.appleVoice
        return u
    }

    /// 로컬(Supertonic) — 문장마다 바로 맡기고, 들어온 순서대로 재생
    private func enqueueLocal(_ text: String, voice: String) {
        let item = Item(text: text)
        queue.append(item)
        let my = token
        let started = Date()
        local.synthesize(text, voice: voice) { [weak self] url in
            guard let self, my == self.token else { return }
            if let url, let data = try? Data(contentsOf: url) {
                item.data = data
                try? FileManager.default.removeItem(at: url)
                NSLog("Aide: 로컬 음성 받음 (%.2fs)", Date().timeIntervalSince(started))
            } else {
                item.failed = true
            }
            self.playNext()
        }
    }

    private func enqueueRemote(_ text: String, voice: String, env: MonoRouterEnv) {
        let item = Item(text: text)
        queue.append(item)
        let my = token
        let started = Date()
        item.task = Self.session.dataTask(with: OpenAITTS.request(text: text, voice: voice, env: env)) { [weak self] data, resp, err in
            DispatchQueue.main.async {
                guard let self, my == self.token else { return }
                if (resp as? HTTPURLResponse)?.statusCode == 200, let data {
                    item.data = data
                    NSLog("Aide: OpenAI 음성 받음 (%.1fs)", Date().timeIntervalSince(started))
                } else {
                    item.failed = true
                    NSLog("Aide: OpenAI 음성 실패 (\(err?.localizedDescription ?? "status \((resp as? HTTPURLResponse)?.statusCode ?? 0)")) → 맥 목소리")
                }
                self.playNext()
            }
        }
        item.task?.resume()
    }

    private func playNext() {
        guard !playing, let first = queue.first else { return }
        if let data = first.data, let p = try? AVAudioPlayer(data: data) {
            queue.removeFirst()
            playing = true
            player = p
            p.isMeteringEnabled = true
            p.delegate = self
            p.play()
        } else if first.failed || first.data != nil {
            queue.removeFirst()
            playing = true
            synth.speak(utterance(first.text))     // 끝나면 delegate 가 playNext
        }
        // 아직 안 받았으면 기다린다
    }

    func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self, p === self.player else { return }
            self.playing = false
            self.player = nil
            self.playNext()
        }
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if self.geminiFallback { self.geminiFallback = false; self.gemini.fallbackFinished(); return }
            guard self.playing, self.player == nil else { return }
            self.playing = false
            self.playNext()
        }
    }
}
