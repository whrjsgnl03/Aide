import AVFoundation
import AideCore
import ObjCCatch
import Speech

enum SpeechError: LocalizedError {
    case noMicrophone
    var errorDescription: String? { L("마이크를 찾을 수 없어요.", "Can't find a microphone.") }
}

/// 누르는 동안 한국어 받아쓰기 (가능하면 기기 내 인식).
/// 마이크는 듣는 동안에만 연다 — 엔진을 매번 새로 만들고 끝나면 버린다.
/// (블루투스 이어폰은 마이크를 여는 순간 통화 모드로 바뀌며 오디오 구성이 바뀐다 → 그때 다시 연결한다)
final class SpeechInput {
    var onPartial: ((String) -> Void)?
    /// 마이크 소리 크기 0…1 (로고 애니메이션용, 오디오 스레드에서 호출)
    var onLevel: ((CGFloat) -> Void)?

    /// 앱 언어에 맞는 인식기 (언어를 바꾸면 다음 듣기부터 새 인식기)
    private var recognizerCache: (locale: String, recognizer: SFSpeechRecognizer?)?
    private var recognizer: SFSpeechRecognizer? {
        let id = AppLanguage.current.speechLocale
        if let c = recognizerCache, c.locale == id { return c.recognizer }
        let r = SFSpeechRecognizer(locale: Locale(identifier: id))
        recognizerCache = (id, r)
        return r
    }
    private var engine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var latest = ""
    private var joiner = TranscriptJoiner()
    private var completion: ((String) -> Void)?
    private var configObserver: NSObjectProtocol?
    private var buffers = 0
    private var peak: Float = 0
    /// 마지막 듣기의 소리 묶음 수·최대 크기 (실수로 누른 건지 판단)
    var lastBuffers: Int { buffers }
    var lastPeak: Float { peak }

    func start() throws {
        cancel()
        latest = ""; joiner = TranscriptJoiner(); buffers = 0; peak = 0
        guard let recognizer else { AideLog.write("speech: 한국어 인식기 없음"); return }
        guard recognizer.isAvailable else { AideLog.write("speech: 인식기 사용 불가"); return }
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
            AideLog.write("speech: 음성 인식 권한 없음 (\(SFSpeechRecognizer.authorizationStatus().rawValue))"); return
        }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true }
        request = req

        let engine = AVAudioEngine()
        self.engine = engine
        try installTapAndStart(engine, req)
        configObserver = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange,
                                                                object: engine, queue: .main) { [weak self] _ in
            self?.reconnect()
        }

        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let result {
                    self.latest = self.joiner.feed(result.bestTranscription.formattedString,
                                                   segmentEnded: result.speechRecognitionMetadata != nil)
                    self.onPartial?(self.latest)
                    if result.isFinal { self.complete() }
                }
                if let error {
                    AideLog.write("speech: 인식 오류 \(error.localizedDescription)")
                    self.complete()
                }
            }
        }
        AideLog.write("speech: 시작")
    }

    private func installTapAndStart(_ engine: AVAudioEngine, _ req: SFSpeechAudioBufferRecognitionRequest) throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        // 마이크가 없으면 installTap 이 예외로 앱을 죽인다
        guard format.sampleRate > 0, format.channelCount > 0 else { throw SpeechError.noMicrophone }
        AideLog.write("speech: 입력 형식 \(Int(format.sampleRate))Hz \(format.channelCount)ch")
        let levelSink = onLevel
        var tapErr: String?
        tapErr = AideTryObjC({ input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buf, _ in
            req.append(buf)
            guard let ch = buf.floatChannelData?[0] else { return }
            let n = Int(buf.frameLength)
            var sum: Float = 0, peak: Float = 0
            for i in 0..<n { let v = ch[i]; sum += v * v; peak = max(peak, abs(v)) }
            let rms = sqrt(sum / Float(max(1, n)))
            self?.buffers += 1
            self?.peak = max(self?.peak ?? 0, peak)
            // 말소리는 rms 0.02~0.2 정도 → 0…1 로 크게 키운다
            levelSink?(CGFloat(min(1, rms * 25)))
        } })
        // 마이크가 바뀌는 순간엔 형식 불일치 예외 → 앱이 죽지 않고 '마이크 없음'으로
        if let e = tapErr { AideLog.write("speech: 마이크 연결 실패 \(e)"); throw SpeechError.noMicrophone }
        engine.prepare()
        try engine.start()
    }

    /// 오디오 구성이 바뀌면(블루투스 통화 모드 전환 등) 같은 받아쓰기에 다시 연결
    private func reconnect() {
        guard let engine, let req = request, completion == nil else { return }
        AideLog.write("speech: 오디오 구성 변경 → 다시 연결")
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        do { try installTapAndStart(engine, req) } catch { AideLog.write("speech: 다시 연결 실패 \(error)") }
    }

    /// 녹음을 끝내고 최종 문장을 돌려준다 (최대 1.5초 대기)
    func finish(completion: @escaping (String) -> Void) {
        guard request != nil else { completion(""); return }
        self.completion = completion
        AideLog.write(String(format: "speech: 끝 — 소리 묶음 %d개, 최대 크기 %.3f, 받아쓴 말 \"%@\"", buffers, peak, latest))
        releaseMic()
        request?.endAudio()
        DispatchQueue.main.asyncAfter(deadline: .now() + Ack.finalWait) { [weak self] in self?.complete() }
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
        AideLog.write("speech: 최종 \"\(latest)\"")
        task?.cancel(); task = nil; request = nil
        c(latest)
    }

    /// 마이크를 완전히 놓는다
    private func releaseMic() {
        if let o = configObserver { NotificationCenter.default.removeObserver(o); configObserver = nil }
        guard let e = engine else { return }   // 듣지 않을 땐 inputNode 를 건드리지 않는다
        e.stop()
        e.inputNode.removeTap(onBus: 0)
        e.reset()
        engine = nil
    }
}
