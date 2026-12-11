import Foundation

/// 폰이 놓치면 안 되는 결과(끝·오류·바쁨·파일)를 폰이 ack 할 때까지 쥐고 있다.
/// 상태·답 조각은 실시간으로만 — 마지막 done 에 전체 답이 들어 있다.
public struct RemoteOutbox: Sendable {
    public enum Item: Equatable, Sendable {
        case message(RemoteMessage)
        /// 파일은 바이트 대신 경로만 — 보낼 때 다시 읽어 조각낸다
        case file(start: RemoteMessage, path: URL)

        var id: String {
            switch self {
            case .file(let start, _): return start.id ?? ""
            case .message(let m): return m.id ?? ""
            }
        }
    }

    public static let cap = 20
    private var items: [Item] = []

    public init() {}

    public mutating func enqueue(_ m: RemoteMessage) {
        switch m {
        case .done, .error, .busy: push(.message(m))
        default: break
        }
    }

    public mutating func enqueueFile(start: RemoteMessage, path: URL) {
        push(.file(start: start, path: path))
    }

    /// 지운 것 없이 순서대로 (ack 를 받아야 지운다)
    public func drain() -> [Item] { items }

    public mutating func ack(_ id: String) {
        items.removeAll { $0.id == id }
    }

    private mutating func push(_ i: Item) {
        items.removeAll { $0.id == i.id && $0 == i }
        items.append(i)
        if items.count > Self.cap { items.removeFirst(items.count - Self.cap) }
    }
}

extension RemoteMessage {
    /// 이 메시지가 속한 턴·파일 id (없으면 nil)
    public var id: String? {
        switch self {
        case .ask(let id, _, _), .delta(let id, _), .status(let id, _), .done(let id, _), .error(let id, _),
             .busy(let id), .screenshotRequest(let id), .fileStart(let id, _, _, _, _), .fileChunk(let id, _, _),
             .fileEnd(let id, _, _), .ack(let id):
            return id
        case .hello, .history, .macState:
            return nil
        }
    }
}
