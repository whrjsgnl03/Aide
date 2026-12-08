import AudioToolbox
import AideCore
import CoreAudio
import Foundation

/// 호출어 상시 대기 시 블루투스 이어폰(AirPods 등)의 음질 저하(HFP 통화 모드 전환)를 막기 위해
/// 기본 입력 장치가 블루투스면 내장 마이크를 대신 고른다.
enum AudioDevicePicker {
    struct Choice {
        let id: AudioDeviceID
        let name: String
    }

    /// 기본 입력 장치가 블루투스일 때만 내장 마이크를 돌려준다.
    /// 기본 입력이 이미 내장·USB 마이크이거나 내장 마이크가 없으면 nil (시스템 기본 사용).
    static func builtInFallbackIfBluetooth() -> Choice? {
        guard let def = defaultInputDevice(), isBluetooth(def) else { return nil }
        return builtInMic()
    }

    /// 맥 내장 마이크
    static func builtInMic() -> Choice? {
        for id in allDevices() where isAlive(id) && hasInputChannels(id) && transportType(of: id) == kAudioDeviceTransportTypeBuiltIn {
            return Choice(id: id, name: deviceName(of: id))
        }
        return nil
    }

    /// 호출어를 맥 내장 마이크로 직접 들어야 하나: 기본 입력이 내장이거나 블루투스일 때.
    /// (기본 입력을 따라가는 엔진은 이어폰이 연결되는 순간 저절로 이어폰 마이크로 옮겨 가 통화 모드로 만든다)
    /// 사용자가 USB 마이크 같은 걸 기본으로 골랐으면 nil → 그 마이크를 쓴다
    static func builtInForWake() -> Choice? {
        guard let mic = builtInMic() else { return nil }
        guard let def = defaultInputDevice() else { return mic }
        return def == mic.id || isBluetooth(def) ? mic : nil
    }

    static func defaultInputName() -> String {
        guard let id = defaultInputDevice() else { return L("없음", "None") }
        return deviceName(of: id)
    }

    static func defaultInputDevice() -> AudioDeviceID? {
        var id = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id)
        guard status == noErr, id != kAudioObjectUnknown else { return nil }
        return id
    }

    static func isBluetooth(_ id: AudioDeviceID) -> Bool {
        guard let t = transportType(of: id) else { return false }
        return t == kAudioDeviceTransportTypeBluetooth || t == kAudioDeviceTransportTypeBluetoothLE
    }

    static func transportType(of id: AudioDeviceID) -> UInt32? {
        var val: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &val)
        return status == noErr ? val : nil
    }

    static func isAlive(_ id: AudioDeviceID) -> Bool {
        var alive: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsAlive,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &alive)
        return status == noErr && alive != 0
    }

    static func hasInputChannels(_ id: AudioDeviceID) -> Bool {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &addr, 0, nil, &size) == noErr, size > 0 else { return false }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, raw) == noErr else { return false }
        let list = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return list.contains { $0.mNumberChannels > 0 }
    }

    static func deviceName(of id: AudioDeviceID) -> String {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var unmanaged: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &unmanaged)
        guard status == noErr, let cf = unmanaged?.takeRetainedValue() else { return L("마이크(\(id))", "Microphone (\(id))") }
        return cf as String
    }

    static func allDevices() -> [AudioDeviceID] {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr,
              size > 0 else { return [] }
        let count = Int(size) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else {
            return []
        }
        return ids
    }

    /// 기본 입력 장치가 바뀔 때(예: AirPods 연결·해제) 알림을 받는다
    static func observeDefaultInputChange(queue: DispatchQueue = .main,
                                          handler: @escaping () -> Void) -> AudioObjectPropertyListenerBlock {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let block: AudioObjectPropertyListenerBlock = { _, _ in handler() }
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, queue, block)
        return block
    }

    static func removeDefaultInputObserver(_ block: @escaping AudioObjectPropertyListenerBlock, queue: DispatchQueue = .main) {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, queue, block)
    }

    /// CoreAudio 장치 UID (AVCaptureDevice.uniqueID 와 같다)
    static func deviceUID(of id: AudioDeviceID) -> String {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceUID,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var unmanaged: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &unmanaged) == noErr,
              let cf = unmanaged?.takeRetainedValue() else { return "" }
        return cf as String
    }

    /// Aide 말고 다른 앱이 지금 소리를 내고 있나 (유튜브 뮤직·영상 등). macOS 14.2+ 프로세스별 오디오 정보.
    /// 알 수 없는 옛 macOS 에서는 true (= 안전하게 내장 마이크).
    static func otherAppsPlayingAudio() -> Bool {
        guard #available(macOS 14.2, *) else { return true }
        let me = ProcessInfo.processInfo.processIdentifier
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr, size > 0 else { return false }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return false }
        for obj in ids {
            var running: UInt32 = 0, rs = UInt32(MemoryLayout<UInt32>.size)
            var a = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyIsRunningOutput,
                                               mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            guard AudioObjectGetPropertyData(obj, &a, 0, nil, &rs, &running) == noErr, running != 0 else { continue }
            var pid: pid_t = 0, ps = UInt32(MemoryLayout<pid_t>.size)
            a.mSelector = kAudioProcessPropertyPID
            if AudioObjectGetPropertyData(obj, &a, 0, nil, &ps, &pid) == noErr, pid == me { continue }
            return true
        }
        return false
    }
}
