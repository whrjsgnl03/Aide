import Foundation

/// 폰 ↔ 맥 메시지. JSON 의 "t" 가 종류. Data 는 base64, 날짜는 epoch 밀리초.
public enum RemoteMessage: Codable, Equatable, Sendable {
    public struct HistoryItem: Codable, Equatable, Sendable {
        public let id: String
        public let role: String     // user | assistant
        public let text: String
        public let date: Int64
        public init(id: String, role: String, text: String, date: Int64) {
            self.id = id; self.role = role; self.text = text; self.date = date
        }
    }

    case hello(lastSeen: String?)
    case ask(id: String, text: String, spoken: Bool)
    case delta(id: String, text: String)
    case status(id: String, phase: String)
    case done(id: String, text: String)
    case error(id: String, message: String)
    case busy(id: String)
    case screenshotRequest(id: String)
    case fileStart(id: String, name: String, size: Int, mime: String, caption: String?)
    case fileChunk(id: String, index: Int, data: Data)
    case fileEnd(id: String, chunks: Int, sha256: String)
    case history(messages: [HistoryItem])
    case ack(id: String)
    case macState(awake: Bool, screen: Bool)

    private enum K: String, CodingKey {
        case t, id, text, spoken, phase, message, name, size, mime, caption, index, data, chunks, sha256, messages, lastSeen, awake, screen
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        let t = try c.decode(String.self, forKey: .t)
        func s(_ k: K) throws -> String { try c.decode(String.self, forKey: k) }
        switch t {
        case "hello": self = .hello(lastSeen: try c.decodeIfPresent(String.self, forKey: .lastSeen))
        case "ask": self = .ask(id: try s(.id), text: try s(.text), spoken: try c.decodeIfPresent(Bool.self, forKey: .spoken) ?? false)
        case "delta": self = .delta(id: try s(.id), text: try s(.text))
        case "status": self = .status(id: try s(.id), phase: try s(.phase))
        case "done": self = .done(id: try s(.id), text: try s(.text))
        case "error": self = .error(id: try s(.id), message: try s(.message))
        case "busy": self = .busy(id: try s(.id))
        case "screenshot": self = .screenshotRequest(id: try s(.id))
        case "fileStart":
            self = .fileStart(id: try s(.id), name: try s(.name), size: try c.decode(Int.self, forKey: .size),
                              mime: try s(.mime), caption: try c.decodeIfPresent(String.self, forKey: .caption))
        case "fileChunk": self = .fileChunk(id: try s(.id), index: try c.decode(Int.self, forKey: .index), data: try c.decode(Data.self, forKey: .data))
        case "fileEnd": self = .fileEnd(id: try s(.id), chunks: try c.decode(Int.self, forKey: .chunks), sha256: try s(.sha256))
        case "history": self = .history(messages: try c.decode([HistoryItem].self, forKey: .messages))
        case "ack": self = .ack(id: try s(.id))
        case "macState": self = .macState(awake: try c.decode(Bool.self, forKey: .awake), screen: try c.decode(Bool.self, forKey: .screen))
        default: throw DecodingError.dataCorruptedError(forKey: .t, in: c, debugDescription: "unknown t=\(t)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: K.self)
        switch self {
        case .hello(let l): try c.encode("hello", forKey: .t); try c.encodeIfPresent(l, forKey: .lastSeen)
        case .ask(let id, let text, let spoken):
            try c.encode("ask", forKey: .t); try c.encode(id, forKey: .id); try c.encode(text, forKey: .text); try c.encode(spoken, forKey: .spoken)
        case .delta(let id, let text): try c.encode("delta", forKey: .t); try c.encode(id, forKey: .id); try c.encode(text, forKey: .text)
        case .status(let id, let p): try c.encode("status", forKey: .t); try c.encode(id, forKey: .id); try c.encode(p, forKey: .phase)
        case .done(let id, let text): try c.encode("done", forKey: .t); try c.encode(id, forKey: .id); try c.encode(text, forKey: .text)
        case .error(let id, let m): try c.encode("error", forKey: .t); try c.encode(id, forKey: .id); try c.encode(m, forKey: .message)
        case .busy(let id): try c.encode("busy", forKey: .t); try c.encode(id, forKey: .id)
        case .screenshotRequest(let id): try c.encode("screenshot", forKey: .t); try c.encode(id, forKey: .id)
        case .fileStart(let id, let name, let size, let mime, let caption):
            try c.encode("fileStart", forKey: .t); try c.encode(id, forKey: .id); try c.encode(name, forKey: .name)
            try c.encode(size, forKey: .size); try c.encode(mime, forKey: .mime); try c.encodeIfPresent(caption, forKey: .caption)
        case .fileChunk(let id, let index, let data):
            try c.encode("fileChunk", forKey: .t); try c.encode(id, forKey: .id); try c.encode(index, forKey: .index); try c.encode(data, forKey: .data)
        case .fileEnd(let id, let chunks, let sha):
            try c.encode("fileEnd", forKey: .t); try c.encode(id, forKey: .id); try c.encode(chunks, forKey: .chunks); try c.encode(sha, forKey: .sha256)
        case .history(let m): try c.encode("history", forKey: .t); try c.encode(m, forKey: .messages)
        case .ack(let id): try c.encode("ack", forKey: .t); try c.encode(id, forKey: .id)
        case .macState(let a, let s): try c.encode("macState", forKey: .t); try c.encode(a, forKey: .awake); try c.encode(s, forKey: .screen)
        }
    }

    public func encoded() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try e.encode(self)
    }

    public static func decode(_ data: Data) throws -> RemoteMessage {
        try JSONDecoder().decode(RemoteMessage.self, from: data)
    }
}
