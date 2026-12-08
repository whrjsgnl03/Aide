import AppKit
import AudioToolbox
@preconcurrency import AVFoundation
import AideCore
import ObjCCatch
import CoreAudio
@preconcurrency import Speech

/// "하이 에이드" 호출어를 상시 대기하다가 감지되면 질문을 받아 자동으로 넘긴다.
/// - 무음일 때는 음성 인식기를 꺼 두고(VAD), 말소리가 들릴 때만 직전 0.8초 버퍼와 함께 온디바이스 인식을 켠다.
/// - 기본 입력이 블루투스(AirPods 등)면 내장 마이크를 써서 이어폰 음질이 통화 모드로 떨어지지 않게 한다.
@MainActor
final class WakeWordListener {
    /// 호출어 감지됨 (한 호흡으로 이어진 초기 질문이 있을 수 있음)
    var onTriggered: ((String) -> Void)?
    /// 듣는 중 실시간 질문 텍스트
    var onPartialQuestion: ((String) -> Void)?
    /// 말 끝남 → 질문 전송
    var onSubmit: ((String) -> Void)?
    /// 호출어만 부르고 침묵 시간 초과 → 조용히 취소
    var onCancelled: (() -> Void)?
    /// 질문 수집 중 마이크 소리 크기 0…1 (물방울 애니메이션용)
    var onLevel: ((CGFloat) -> Void)?
    /// true 를 돌려주는 동안(AI 말하기/작업 중) 호출어 인식을 잠시 멈춘다
    var shouldMute: (() -> Bool)?

    /// 앱 언어에 맞는 인식기 (언어를 바꾸면 다음 듣기부터 새 인식기)
    private var recognizerCache: (locale: String, recognizer: SFSpeechRecognizer?)?
    private var recognizer: SFSpeechRecognizer? {
        let id = AppLanguage.current.speechLocale
        if let c = recognizerCache, c.locale == id { return c.recognizer }
        let r = SFSpeechRecognizer(locale: Locale(identifier: id))
        recognizerCache = (id, r)
        return r
    }
    private let feedQueue = DispatchQueue(label: "com.chogunhwy.Aide.wake.feed", qos: .userInitiated)

    private var engine: AVAudioEngine?
    private var task: SFSpeechRecognitionTask?
    private var taskGeneration = 0

    // feedQueue 전용 상태 (실시간 오디오 버퍼 순서 보장, 락 없음)
    private final class FeedBox: @unchecked Sendable {
        var preRoll: [AVAudioPCMBuffer] = []
        var maxPreRollBuffers = 40
        var activeRequest: SFSpeechAudioBufferRecognitionRequest?
    }
    private let feedBox = FeedBox()

    private var stateMachine = WakeSessionStateMachine()
    private var vad = VoiceActivityGate()
    private var timer: Timer?
    private var configObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var deviceObserver: AudioObjectPropertyListenerBlock?
    private var reconnectWork: DispatchWorkItem?

    private var enabled = false
    private var suspended = false
    /// 되물음에 대답을 듣느라 잠깐 켠 마이크 (호출어가 꺼져 있으면 끝나고 다시 끈다)
    private var replyOnly = false
    private var effectiveMuted = false
    private var unmuteAt: TimeInterval = 0
    private var lastRMS: Float = 0

    var isCapturing: Bool { stateMachine.isCapturing }
    var isRunning: Bool { engine != nil || capture != nil }
    /// 테스트/디버그용: 인식기 원문 로그 출력 여부
    var logTranscripts = false

    func start() {
        enabled = true
        guard !suspended else { return }
        startEngineIfPermitted()
    }

    func stop() {
        enabled = false
        suspended = false
        cancelCapture()
        teardownEngine()
        stopPlaybackMonitor()
        removeSystemObservers()
        AideLog.write("wake: 중지")
    }

    /// Option 길게 누르기 등 다른 마이크 사용 중 일시 정지
    func suspend() {
        suspended = true
        if stateMachine.isCapturing {
            cancelCapture()
        }
        teardownEngine()
    }

    func resume() {
        guard suspended else { return }
        suspended = false
        if enabled { startEngineIfPermitted() }
    }

    /// 즉시 음소거 설정 (답변 전송·TTS 시작 직전)
    func setMuted(_ muted: Bool) {
        if muted {
            effectiveMuted = true
            unmuteAt = .infinity
            if !stateMachine.isCapturing { stopRecognition() }
        } else {
            unmuteAt = now() + 0.35
        }
    }

    func cancelCapture() {
        let wasCapturing = stateMachine.isCapturing
        stateMachine.cancel(at: now())
        stopRecognition()
        if wasCapturing { onLevel?(0) }
        endReplyOnly()
    }

    /// AI 가 되물었을 때: 호출어 없이 바로 대답을 듣는다. 끝나면 onSubmit / 말이 없으면 onCancelled.
    /// 호출어 기능이 꺼져 있어도 이때만 마이크를 잠깐 켠다.
    func listenForReply() -> Bool {
        guard !suspended, !stateMachine.isCapturing else { return false }
        if !isRunning {
            replyOnly = true
            startEngineIfPermitted()
            guard isRunning else { replyOnly = false; return false }
        }
        effectiveMuted = false; unmuteAt = 0
        stateMachine.beginCapture(at: now())
        vad.reset()
        startRecognition(flushPreRoll: false)
        AideLog.write("wake: 되물음 → 대답 듣기 시작\(replyOnly ? " (잠깐 켠 마이크)" : "")")
        return true
    }

    private func endReplyOnly() {
        guard replyOnly else { return }
        replyOnly = false
        if !enabled { teardownEngine(); stopPlaybackMonitor(); removeSystemObservers() }
    }

    // MARK: - 오디오 엔진 관리

    private func startEngineIfPermitted() {
        guard !isRunning else { return }
        guard Permissions.microphone, Permissions.speech else {
            AideLog.write("wake: 권한 대기 (마이크 \(Permissions.microphone), 음성 인식 \(Permissions.speech))")
            return
        }
        guard let recognizer, recognizer.isAvailable else {
            AideLog.write("wake: 한국어 음성 인식기 사용 불가")
            return
        }

        installSystemObservers()
        startPlaybackMonitor()

        // 기본 마이크가 블루투스(이어폰)일 때:
        //  - 다른 앱이 소리를 내는 중(음악·영상)이면 내장 마이크 — 이어폰 마이크를 열면 통화 모드로 바뀌어 음질이 망가진다
        //  - 조용하면(설정이 켜져 있을 때) 이어폰 마이크 — 맥에서 멀리 떨어져도 "하이 에이드"가 들린다
        if AudioDevicePicker.builtInFallbackIfBluetooth() != nil, let builtIn = AudioDevicePicker.builtInMic() {
            if wantBuiltIn() { startBuiltIn(builtIn); return }
            startDefaultEngine(label: L("\(AudioDevicePicker.defaultInputName()) (이어폰 마이크 — 소리 나면 내장으로)",
                                        "\(AudioDevicePicker.defaultInputName()) (earbuds — switches to built-in when audio plays)"),
                               mode: .earbuds)
            return
        }
        // 기본 입력이 내장 마이크여도 장치를 직접 지정해 연다 — 나중에 이어폰이 붙어도 따라가지 않게
        if let mic = AudioDevicePicker.builtInForWake() { startBuiltIn(mic); return }
        startDefaultEngine(label: AudioDevicePicker.defaultInputName(), mode: .defaultInput)
    }

    private enum MicMode: String { case defaultInput, earbuds, builtIn }
    private var micMode: MicMode?
    private var capture: BuiltInMicCapture?

    /// 이어폰이 기본 입력일 때 내장 마이크를 써야 하나
    private func wantBuiltIn() -> Bool {
        !AideSettings.earbudsWake || earbudsUnstable || AudioDevicePicker.otherAppsPlayingAudio()
    }
    /// 이어폰 마이크가 '구성 변경 → 다시 연결'을 반복하면(갤럭시 Buds FE) 이번 연결 동안은 이어폰 마이크를 포기
    private var earbudsUnstable = false
    private var recentReconnects: [TimeInterval] = []

    /// 내장 마이크를 직접 연다 (시스템 기본 입력은 그대로 이어폰 — 이어폰은 음악 모드 유지)
    private func startBuiltIn(_ dev: AudioDevicePicker.Choice) {
        let cap = BuiltInMicCapture()
        let ok = cap.start(uid: AudioDevicePicker.deviceUID(of: dev.id)) { [weak self] buf in
            guard let self else { return }
            let rms = Self.computeRMS(buf)
            self.enqueueAudioBuffer(buf, rms: rms)
        }
        guard ok else {
            AideLog.write("wake: 내장 마이크 열기 실패 → 잠시 뒤 다시")
            retryStart()
            return
        }
        let box = feedBox
        feedQueue.async {
            box.preRoll.removeAll()
            box.maxPreRollBuffers = 26   // 16kHz·약 512프레임 → 0.8초
            box.activeRequest = nil
        }
        capture = cap
        micMode = .builtIn
        startRetries = 0
        vad.reset()
        startTimer()
        AideLog.write("wake: 호출어 대기 시작 — \(dev.name) (내장 마이크 직접\(AudioDevicePicker.builtInFallbackIfBluetooth() != nil ? ", 이어폰 음질 보호" : ""))")
    }

    private func startDefaultEngine(label: String, mode: MicMode) {
        let eng = AVAudioEngine()
        let input = eng.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            AideLog.write("wake: 사용 가능한 마이크 형식 없음")
            return
        }

        // 약 0.8초 분량의 프리롤 버퍼 크기 계산
        let buffersPerSec = max(10, Int(format.sampleRate / 1024.0))
        let maxPre = max(20, Int(Double(buffersPerSec) * 0.85))
        let box = feedBox
        feedQueue.async {
            box.preRoll.removeAll()
            box.maxPreRollBuffers = maxPre
            box.activeRequest = nil
        }

        // 마이크가 바뀌는 중이면 installTap 이 ObjC 예외를 던져 앱이 죽었다(12-07 두 번) → 잡고 잠시 뒤 다시
        if let err = AideTryObjC({
            input.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self] buf, _ in
                guard let self else { return }
                let rms = Self.computeRMS(buf)
                guard let copied = Self.copyBuffer(buf) else { return }
                self.enqueueAudioBuffer(copied, rms: rms)
            }
        }) {
            AideLog.write("wake: 마이크 연결 실패(\(err)) → 잠시 뒤 다시")
            retryStart()
            return
        }

        eng.prepare()
        do {
            try eng.start()
        } catch {
            input.removeTap(onBus: 0)
            AideLog.write("wake: 오디오 엔진 시작 실패 \(error.localizedDescription) → 잠시 뒤 다시")
            retryStart()
            return
        }

        engine = eng
        micMode = mode
        startRetries = 0
        vad.reset()
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: eng, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.scheduleReconnect(reason: "오디오 구성 변경") }
        }
        startTimer()
        AideLog.write("wake: 호출어 대기 시작 — \(label) (\(Int(format.sampleRate))Hz \(format.channelCount)ch)")
    }

    // MARK: - 음악·영상 재생 감지 (이어폰 ↔ 내장 마이크 전환)

    private var monitor: Timer?
    private var quietSince: TimeInterval?

    private func startPlaybackMonitor() {
        guard monitor == nil else { return }
        monitor = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkPlayback() }
        }
    }

    private func stopPlaybackMonitor() { monitor?.invalidate(); monitor = nil; quietSince = nil }

    private func checkPlayback() {
        guard enabled, !suspended, isRunning, !stateMachine.isCapturing,
              let mode = micMode, mode != .defaultInput else { return }
        if mode == .earbuds, !AideSettings.earbudsWake {
            quietSince = nil
            switchMic(reason: "이어폰으로 부르기 꺼짐")
            return
        }
        if mode == .builtIn {
            // 이어폰 호출어가 꺼져 있거나 블루투스 이어폰이 없으면 재생 감지를 돌릴 필요가 없다
            guard AideSettings.earbudsWake, AudioDevicePicker.builtInFallbackIfBluetooth() != nil else {
                quietSince = nil
                return
            }
        }
        let playing = AudioDevicePicker.otherAppsPlayingAudio()
        let t = now()
        if mode == .earbuds, playing {
            // 소리가 나기 시작 → 바로 내장 마이크로 (이어폰을 음악 모드로 돌려준다)
            quietSince = nil
            switchMic(reason: "다른 앱 소리 재생")
        } else if mode == .builtIn, !playing {
            // 3초 넘게 조용하면 이어폰 마이크로 (멀리서도 부를 수 있게)
            if let q = quietSince {
                if t - q >= 3 { quietSince = nil; switchMic(reason: "소리 멈춤") }
            } else { quietSince = t }
        } else {
            quietSince = nil
        }
    }

    private func switchMic(reason: String) {
        AideLog.write("wake: \(reason) → 마이크 바꿈")
        teardownEngine()
        startEngineIfPermitted()
    }

    private var startRetries = 0
    /// 장치가 자리 잡을 때까지 몇 번만 다시 (1.5초 간격, 최대 5번)
    private func retryStart() {
        guard startRetries < 5 else { AideLog.write("wake: 마이크 연결 포기 — 메뉴에서 호출어를 껐다 켜 주세요"); startRetries = 0; return }
        startRetries += 1
        reconnectWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.enabled, !self.suspended, !self.isRunning else { return }
            self.startEngineIfPermitted()
        }
        reconnectWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    private func teardownEngine() {
        reconnectWork?.cancel(); reconnectWork = nil
        timer?.invalidate(); timer = nil
        stopRecognition()
        if let o = configObserver { NotificationCenter.default.removeObserver(o); configObserver = nil }
        if let e = engine {
            e.stop()
            e.inputNode.removeTap(onBus: 0)
            e.reset()
            engine = nil
        }
        capture?.stop(); capture = nil
        micMode = nil
        let box = feedBox
        feedQueue.async {
            box.preRoll.removeAll()
            box.activeRequest = nil
        }
        vad.reset()
    }

    private func installSystemObservers() {
        if wakeObserver == nil {
            wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.scheduleReconnect(reason: "잠자기 해제") }
            }
        }
        if deviceObserver == nil {
            deviceObserver = AudioDevicePicker.observeDefaultInputChange(queue: .main) { [weak self] in
                Task { @MainActor in self?.scheduleReconnect(reason: "기본 입력 장치 변경") }
            }
        }
    }

    private func removeSystemObservers() {
        if let o = wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(o); wakeObserver = nil }
        if let d = deviceObserver { AudioDevicePicker.removeDefaultInputObserver(d, queue: .main); deviceObserver = nil }
    }

    private func scheduleReconnect(reason: String) {
        guard enabled, !suspended else { return }
        if reason == "기본 입력 장치 변경" { earbudsUnstable = false; recentReconnects.removeAll() }
        else if micMode == .earbuds {
            let t = now()
            recentReconnects = recentReconnects.filter { t - $0 < 20 } + [t]
            if recentReconnects.count >= 3 {
                earbudsUnstable = true
                AideLog.write("wake: 이어폰 마이크가 계속 다시 연결됨 → 이어폰을 다시 끼울 때까지 맥 마이크만")
            }
        }
        reconnectWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.enabled, !self.suspended else { return }
            AideLog.write("wake: \(reason) → 마이크 다시 연결")
            self.teardownEngine()
            self.startEngineIfPermitted()
        }
        reconnectWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    // MARK: - 오디오 버퍼 처리 & VAD

    /// 실시간 오디오 스레드 또는 테스트 파일 재생기에서 호출
    nonisolated private func enqueueAudioBuffer(_ copied: AVAudioPCMBuffer, rms: Float) {
        let box = feedBox
        feedQueue.async {
            if let req = box.activeRequest {
                req.append(copied)
            }
            // 프리롤은 항상 최근 0.85초를 유지 (시작/40초 재활용 시 앞음절 유실 방지)
            box.preRoll.append(copied)
            if box.preRoll.count > box.maxPreRollBuffers {
                box.preRoll.removeFirst(box.preRoll.count - box.maxPreRollBuffers)
            }
        }
        DispatchQueue.main.async { [weak self] in
            self?.handleRMS(rms)
        }
    }

    private func handleRMS(_ rms: Float) {
        lastRMS = rms
        let t = now()
        syncMute(at: t)

        if stateMachine.isCapturing {
            onLevel?(CGFloat(min(1, rms * 25)))
            stateMachine.audioLevel(rms: rms, at: t)
        }

        let sig = vad.process(rms: rms, at: t, muted: effectiveMuted, isCapturing: stateMachine.isCapturing)
        switch sig {
        case .none: break
        case .startRecognition:
            startRecognition(flushPreRoll: true)
        case .stopRecognition:
            stopRecognition()
        case .recycleRecognition:
            AideLog.write("wake: 장시간 연속 소리 → 인식기 재활용")
            stopRecognition()
            startRecognition(flushPreRoll: true)
        }
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func tick() {
        let t = now()
        syncMute(at: t)
        if stateMachine.isCapturing {
            handleActions(stateMachine.tick(at: t))
        } else if vad.isActive {
            // 오디오 콜백이 늦어져도 침묵 종료/음소거를 놓치지 않게 보조 확인
            let sig = vad.process(rms: 0, at: t, muted: effectiveMuted, isCapturing: false)
            if sig == .stopRecognition { stopRecognition() }
            else if sig == .recycleRecognition {
                stopRecognition()
                startRecognition(flushPreRoll: true)
            }
        }
    }

    private func syncMute(at t: TimeInterval) {
        let rawMuted = shouldMute?() ?? false
        if rawMuted {
            effectiveMuted = true
            unmuteAt = .infinity
            if !stateMachine.isCapturing && task != nil {
                stopRecognition()
                vad.reset()
            }
        } else if effectiveMuted {
            if unmuteAt == .infinity {
                // 방금 말하기가 끝남 → 스피커 잔향이 가라앉을 0.35초 뒤 해제
                unmuteAt = t + 0.35
            } else if t >= unmuteAt {
                effectiveMuted = false
                unmuteAt = 0
            }
        }
    }

    // MARK: - 온디바이스 음성 인식

    private func startRecognition(flushPreRoll: Bool) {
        guard let recognizer, recognizer.isAvailable else { return }
        stopRecognition()

        taskGeneration += 1
        let gen = taskGeneration

        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.taskHint = .dictation
        req.contextualStrings = WakeWordMatcher.contextualStrings
        if recognizer.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true }

        let box = feedBox
        feedQueue.async {
            if flushPreRoll {
                for b in box.preRoll { req.append(b) }
            }
            box.activeRequest = req
        }

        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let errMsg = error?.localizedDescription
            DispatchQueue.main.async {
                guard let self, gen == self.taskGeneration else { return }
                let t = self.now()
                if let text {
                    if self.logTranscripts { NSLog("AIDE wake-asr: %@", text) }
                    self.handleActions(self.stateMachine.transcriptUpdated(text, at: t))
                }
                if isFinal || errMsg != nil {
                    if let errMsg {
                        AideLog.write("wake: \(self.stateMachine.isCapturing ? "수집" : "대기") 인식 종료 (\(errMsg))")
                    }
                    let finalStr = text ?? ""
                    self.clearTaskHandles()
                    if self.stateMachine.isCapturing {
                        self.handleActions(self.stateMachine.recognitionEnded(finalText: finalStr, at: t))
                    } else {
                        self.vad.reset()
                    }
                }
            }
        }
    }

    private func stopRecognition() {
        taskGeneration += 1
        clearTaskHandles()
    }

    private func clearTaskHandles() {
        let box = feedBox
        feedQueue.async {
            box.activeRequest?.endAudio()
            box.activeRequest = nil
        }
        task?.cancel()
        task = nil
    }

    private func handleActions(_ actions: [WakeAction]) {
        for action in actions {
            switch action {
            case .triggered(let initial):
                onTriggered?(initial)
            case .partialQuestion(let q):
                onPartialQuestion?(q)
            case .submit(let q):
                stopRecognition()
                vad.reset()
                onLevel?(0)
                endReplyOnly()
                onSubmit?(q)
            case .timeoutCancelled:
                stopRecognition()
                vad.reset()
                onLevel?(0)
                endReplyOnly()
                onCancelled?()
            case .restartCaptureRecognition:
                startRecognition(flushPreRoll: false)
            }
        }
    }

    // MARK: - 개발/검증용: 오디오 파일 주입 (실제 SFSpeechRecognizer 파이프라인 통과)

    /// 테스트용: 녹음/합성된 오디오 파일을 실제 마이크 입력처럼 흘려보낸다
    func testWithAudioFile(_ url: URL) {
        startTimer()
        let box = feedBox
        feedQueue.async {
            box.preRoll.removeAll()
            box.maxPreRollBuffers = 40
            box.activeRequest = nil
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self, let file = try? AVAudioFile(forReading: url) else {
                NSLog("AIDE wake-test: 파일 열기 실패 %@", url.path)
                return
            }
            let fmt = file.processingFormat
            let chunkFrames: AVAudioFrameCount = 1024
            let chunkDuration = Double(chunkFrames) / fmt.sampleRate
            NSLog("AIDE wake-test: 오디오 주입 시작 %@ (%dHz %dch)", url.lastPathComponent, Int(fmt.sampleRate), fmt.channelCount)
            while file.framePosition < file.length {
                guard let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: chunkFrames) else { break }
                do { try file.read(into: buf) } catch { break }
                if buf.frameLength == 0 { break }
                let rms = Self.computeRMS(buf)
                self.enqueueAudioBuffer(buf, rms: rms)
                Thread.sleep(forTimeInterval: chunkDuration)
            }
            // 말끝 침묵 2.2초 주입해 자동 전송까지 검증
            let silentChunks = Int(2.2 / chunkDuration)
            for _ in 0..<silentChunks {
                guard let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: chunkFrames) else { break }
                buf.frameLength = chunkFrames
                self.enqueueAudioBuffer(buf, rms: 0)
                Thread.sleep(forTimeInterval: chunkDuration)
            }
            NSLog("AIDE wake-test: 오디오 주입 완료")
        }
    }

    // MARK: - 유틸

    private func now() -> TimeInterval { ProcessInfo.processInfo.systemUptime }

    nonisolated private static func computeRMS(_ buf: AVAudioPCMBuffer) -> Float {
        guard let ch = buf.floatChannelData?[0] else { return 0 }
        let n = Int(buf.frameLength)
        guard n > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<n { let v = ch[i]; sum += v * v }
        return sqrt(sum / Float(n))
    }

    nonisolated private static func copyBuffer(_ buf: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard let copy = AVAudioPCMBuffer(pcmFormat: buf.format, frameCapacity: buf.frameLength) else { return nil }
        copy.frameLength = buf.frameLength
        let chCount = Int(buf.format.channelCount)
        guard let src = buf.floatChannelData, let dst = copy.floatChannelData else { return nil }
        let bytes = Int(buf.frameLength) * MemoryLayout<Float>.size
        for ch in 0..<chCount { memcpy(dst[ch], src[ch], bytes) }
        return copy
    }
}
