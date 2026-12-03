import AVFoundation
import Speech

/// 누르는 동안 한국어 받아쓰기 (가능하면 기기 내 인식)
final class SpeechInput {
    var onPartial: ((String) -> Void)?

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ko-KR"))
    private let engine = AVAudioEngine()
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
        request = req

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buf, _ in req.append(buf) }
        engine.prepare()
        try engine.start()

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
        stopAudio()
        request?.endAudio()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.complete() }
    }

    func cancel() {
        completion = nil
        stopAudio()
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

    private func stopAudio() {
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
    }
}
