/// 백엔드 턴 상태. 중단한 턴의 늦은 확인과 새 턴을 구분한다.
public struct TurnTracker {
    private var seq = 0
    private var current: Int?
    private var unacked: [Int] = []      // 중단했지만 아직 끝 신호가 안 온 턴 (오래된 순)

    public init() {}

    public var inTurn: Bool { current != nil }

    public mutating func begin() -> Int {
        seq += 1
        current = seq
        return seq
    }

    /// 진행 중 턴을 중단 표시. 진행 중이 아니면 nil.
    public mutating func interrupt() -> Int? {
        guard let c = current else { return nil }
        current = nil
        unacked.append(c)
        return c
    }

    /// 턴 끝/오류 신호를 받음. 현재 턴의 것이면 true.
    public mutating func finishReceived() -> Bool {
        if !unacked.isEmpty { unacked.removeFirst(); return false }
        let wasCurrent = current != nil
        current = nil
        return wasCurrent
    }

    /// 중단한 턴이 아직 끝나지 않았으면 프로세스를 끊어야 한다
    public func shouldKill(_ interrupted: Int) -> Bool { unacked.contains(interrupted) }

    public mutating func reset() { current = nil; unacked.removeAll() }
}
