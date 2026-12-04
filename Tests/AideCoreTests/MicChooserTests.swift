import Testing
@testable import AideCore

@Suite struct MicChooserTests {
    let builtIn = MicDevice(id: 10, name: "MacBook Pro 마이크", transport: .builtIn, hasInput: true)
    let earbuds = MicDevice(id: 20, name: "SOUNDPEATS", transport: .bluetooth, hasInput: true)
    let usb = MicDevice(id: 30, name: "USB Mic", transport: .other, hasInput: true)
    let speaker = MicDevice(id: 40, name: "스피커", transport: .builtIn, hasInput: false)

    @Test func bluetoothDefaultUsesBuiltIn() {
        // 블루투스 마이크를 열면 이어폰이 통화 모드(16kHz 모노)로 떨어진다
        #expect(MicChooser.choose(defaultInput: 20, devices: [speaker, builtIn, earbuds]) == 10)
    }
    @Test func nonBluetoothDefaultKept() {
        #expect(MicChooser.choose(defaultInput: 30, devices: [builtIn, usb]) == nil)   // nil = 기본 장치 그대로
        #expect(MicChooser.choose(defaultInput: 10, devices: [builtIn, earbuds]) == nil)
    }
    @Test func bluetoothWithoutBuiltInKeepsDefault() {
        #expect(MicChooser.choose(defaultInput: 20, devices: [earbuds]) == nil)
    }
}
