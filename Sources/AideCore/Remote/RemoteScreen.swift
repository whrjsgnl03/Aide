import Foundation

public enum RemoteScreen {
    /// 폰의 "화면" 요청에 사진을 못 찍을 때 읽을 수 있는 이유 (찍을 수 있으면 nil)
    public static func unavailableReason(hasDisplay: Bool, hasPermission: Bool) -> String? {
        if !hasDisplay {
            return L("맥 뚜껑이 닫혀 있거나 화면이 꺼져 있어서 사진을 못 찍어요.",
                     "The Mac's lid is closed or its display is off, so I can't take a picture.")
        }
        if !hasPermission {
            return L("맥에서 Aide 의 화면 기록 권한이 꺼져 있어서 사진을 못 찍어요.",
                     "Aide doesn't have Screen Recording permission on the Mac, so I can't take a picture.")
        }
        return nil
    }
}

/// 보내는 쪽 순번: 밀리초 시각에서 시작해 다시 연결해도 항상 앞 연결보다 크다
public struct RemoteSeq: Sendable {
    private var value: UInt64
    public init(now: Date = Date()) { value = UInt64(now.timeIntervalSince1970 * 1000) << 10 }
    public mutating func next() -> UInt64 { value += 1; return value }
}

/// 받는 쪽: 이미 본 순번 이하는 버린다 (다시 보내기 공격)
public struct RemoteReplayGuard: Sendable {
    private var last: UInt64 = 0
    public init() {}
    public mutating func accept(_ seq: UInt64) -> Bool {
        guard seq > last else { return false }
        last = seq
        return true
    }
}
