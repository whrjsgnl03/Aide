/// 받아쓰기에 쓸 마이크 고르기
public struct MicDevice: Equatable {
    public enum Transport: Equatable { case builtIn, bluetooth, other }
    public let id: UInt32, name: String, transport: Transport, hasInput: Bool
    public init(id: UInt32, name: String, transport: Transport, hasInput: Bool) {
        self.id = id; self.name = name; self.transport = transport; self.hasInput = hasInput
    }
}

public enum MicChooser {
    /// 기본 입력이 블루투스면 내장 마이크 id 를, 아니면 nil(기본 장치 그대로)을 돌려준다.
    /// 블루투스 마이크를 열면 이어폰 소리가 통화 모드(16kHz 모노)로 떨어지기 때문.
    public static func choose(defaultInput: UInt32, devices: [MicDevice]) -> UInt32? {
        guard let def = devices.first(where: { $0.id == defaultInput }), def.transport == .bluetooth else { return nil }
        return devices.first(where: { $0.transport == .builtIn && $0.hasInput })?.id
    }
}
