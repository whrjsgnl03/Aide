import AVFoundation
import Speech

enum SpeechError: LocalizedError {
    case noMicrophone
    var errorDescription: String? { "마이크를 찾을 수 없어요." }
}

/// 누르는 동안 한국어 받아쓰기 (가능하면 기기 내 인식).
/// 마이크는 듣는 동안에만 연다 — 엔진을 매번 새로 만들고 끝나면 버린다.
/// (마이크를 쥐고 있으면 블루투스 이어폰이 통화 모드로 떨어져 음질이 나빠진다. 기본 마이크=이어폰을 쓰므로
///  듣는 동안만 통화 모드가 되고, 놓으면 돌아온다)
final class SpeechInput {
    var onPartial: ((String) -> Void)?
    /// 마이크 소리 크기 0…1 (로고 애니메이션용, 오디오 스레드에서 호출)
    var onLevel: ((CGFloat) -> Void)?

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ko-KR"))
    private var engine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var latest = ""
    private var completion: ((String) -> Void)?

    func start() throws {
        cancel()
        latest = ""
        guard let recognizer, recognizer.isAvailable,
              SFSpeechRecognizer.authorizationStatus() == .authorized else { return }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true }

        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        // 마이크가 없으면 installTap 이 예외로 앱을 죽인다
        guard format.sampleRate > 0, format.channelCount > 0 else { throw SpeechError.noMicrophone }
        let levelSink = onLevel
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buf, _ in
            req.append(buf)
            guard let levelSink, let ch = buf.floatChannelData?[0] else { return }
            let n = Int(buf.frameLength)
            var sum: Float = 0
            for i in stride(from: 0, to: n, by: 4) { sum += ch[i] * ch[i] }
            let rms = sqrt(sum / Float(max(1, n / 4)))
            levelSink(CGFloat(min(1, rms * 12)))
        }
        engine.prepare()
        try engine.start()
        self.engine = engine
        request = req

        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let result {
                    self.latest = result.bestTranscription.formattedString
                    self.onPartial?(self.latest)
                    if result.isFinal { self.complete() }
                }
                if error != nil { self.complete() }
            }
        }
    }

    /// 녹음을 끝내고 최종 문장을 돌려준다 (최대 1.5초 대기)
    func finish(completion: @escaping (String) -> Void) {
        guard request != nil else { completion(""); return }
        self.completion = completion
        releaseMic()
        request?.endAudio()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.complete() }
    }

    func cancel() {
        completion = nil
        releaseMic()
        task?.cancel()
        task = nil
        request = nil
    }

    private func complete() {
        guard let c = completion else { return }
        completion = nil
        task?.cancel(); task = nil; request = nil
        c(latest)
    }

    /// 마이크를 완전히 놓는다
    private func releaseMic() {
        guard let e = engine else { return }   // 듣지 않을 땐 inputNode 를 건드리지 않는다
        e.stop()
        e.inputNode.removeTap(onBus: 0)
        e.reset()
        engine = nil
    }
}
