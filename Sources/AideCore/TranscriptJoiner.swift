import Foundation

/// 쉬었다 말하면 받아쓰기가 앞말을 버리고 새로 시작할 때가 있다 → 끝난 토막을 모아 이어 붙인다.
/// 앞말까지 늘 다시 주는 인식기에서는 두 번 붙이지 않는다.
public struct TranscriptJoiner {
    private var done = ""        // 확정된 앞 토막들
    private var current = ""     // 지금 토막
    private var ended = false    // 지금 토막이 끝났다고 했다
    public init() {}

    public var text: String { done.isEmpty ? current : current.isEmpty ? done : done + " " + current }

    public mutating func feed(_ new: String, segmentEnded: Bool) -> String {
        let new = new.trimmingCharacters(in: .whitespacesAndNewlines)
        if new.isEmpty { ended = ended || segmentEnded; return text }
        if ended, new.commonPrefix(with: current).count * 2 < current.count {
            done = text
        }
        current = new
        ended = segmentEnded
        return text
    }
}
