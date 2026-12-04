import AVFoundation
import AideCore
import CoreAudio
import Speech

enum SpeechError: LocalizedError {
    case noMicrophone
    var errorDescription: String? { "마이크를 찾을 수 없어요." }
}

/// 누르는 동안 한국어 받아쓰기 (가능하면 기기 내 인식).
/// 마이크는 듣는 동안에만 연다 — 엔진을 매번 새로 만들고 끝나면 버린다.
/// (마이크를 쥐고 있으면 블루투스 이어폰이 통화 모드로 떨어져 음질이 나빠진다)
final class SpeechInput {
    var onPartial: ((String) -> Void)?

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
        if let mic = Self.preferredMic(), let unit = input.audioUnit {
            var id = mic
            AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
                                 &id, UInt32(MemoryLayout<AudioDeviceID>.size))
        }
        let format = input.outputFormat(forBus: 0)
        // 마이크가 없으면 installTap 이 예외로 앱을 죽인다
        guard format.sampleRate > 0, format.channelCount > 0 else { throw SpeechError.noMicrophone }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buf, _ in req.append(buf) }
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

    // MARK: - 마이크 고르기 (CoreAudio)

    static func preferredMic() -> AudioDeviceID? {
        guard let def = defaultInputDevice() else { return nil }
        let devices = allDevices().map { id in
            MicDevice(id: id, name: "", transport: transport(id), hasInput: hasInput(id))
        }
        return MicChooser.choose(defaultInput: def, devices: devices)
    }

    private static func defaultInputDevice() -> AudioDeviceID? {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id) == noErr else { return nil }
        return id
    }

    private static func allDevices() -> [AudioDeviceID] {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func transport(_ id: AudioDeviceID) -> MicDevice.Transport {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyTransportType,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var t: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &t) == noErr else { return .other }
        switch t {
        case kAudioDeviceTransportTypeBuiltIn: return .builtIn
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return .bluetooth
        default: return .other
        }
    }

    private static func hasInput(_ id: AudioDeviceID) -> Bool {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams,
                                              mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &addr, 0, nil, &size) == noErr && size > 0
    }
}
