import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

/// 윈도우·리눅스판 폰 연결의 규칙 (맥 RemoteBridge 에서 네트워크만 뺀 것). WebSocket 은 창(Electron)이 열고,
/// 여기서는 암호 프레임을 만들고 열고, 폰 질문을 넘기고, 놓치면 안 되는 결과를 ack 까지 쥐고 있는다.
@MainActor
public final class RemoteLink {
    public enum Out { case frame(Data), text(String) }

    public let pairing: RemotePairing
    public private(set) var phoneOnline = false
    private var seq = RemoteSeq()
    private var replay = RemoteReplayGuard()
    private var outbox = RemoteOutbox()
    private var files: [String: (start: RemoteMessage, data: Data)] = [:]   // 다시 보낼 파일 (outbox 는 경로만 쥐어서 따로)
    private let out: (Out) -> Void
    private let submit: (String, String, Bool) -> Bool
    private let history: () -> [RemoteMessage.HistoryItem]
    private let screenshot: (String) -> Void
    public var onChange: (() -> Void)?

    public init(pairing: RemotePairing, out: @escaping (Out) -> Void, submit: @escaping (String, String, Bool) -> Bool,
                history: @escaping () -> [RemoteMessage.HistoryItem], screenshot: @escaping (String) -> Void) {
        self.pairing = pairing; self.out = out; self.submit = submit; self.history = history; self.screenshot = screenshot
    }

    /// 창이 열 주소와 머리 (맥 RemoteBridge.connect 와 같음)
    public var connectURL: String {
        var c = URLComponents(url: pairing.relay, resolvingAgainstBaseURL: false)!
        c.path = "/v1/room/\(pairing.roomId)"
        c.queryItems = [.init(name: "role", value: "mac")]
        return c.url!.absoluteString
    }
    public var authorization: String { "Bearer \(pairing.macToken)" }

    public func opened() { control(["relay": "presence"]) }
    public func closed() { setOnline(false) }

    public func received(text: String) {
        guard text != "pong", let o = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] else { return }
        switch o["relay"] as? String {
        case "presence": setOnline(o["phone"] as? Bool ?? false)
        case "peer-offline": setOnline(false)
        default: break
        }
    }

    public func received(frame: Data) {
        guard let o = try? RemoteCrypto.open(frame, key: pairing.key), o.sender == .phone,
              replay.accept(o.seq), let m = try? RemoteMessage.decode(o.plain) else { return }
        setOnline(true)
        switch m {
        case .hello:
            send(.history(messages: history()))
            send(.macState(awake: true, screen: true))
            for item in outbox.drain() {
                switch item {
                case .message(let msg): send(msg)
                case .file(let start, _): if let id = start.id, let f = files[id] { stream(f.start, f.data) }
                }
            }
        case .ack(let id):
            outbox.ack(id); files[id] = nil
        case .ask(let id, let text, let spoken):
            if !submit(id, text, spoken) { let b = RemoteMessage.busy(id: id); outbox.enqueue(b); send(b) }
        case .screenshotRequest(let id):
            screenshot(id)
        default:
            break
        }
    }

    /// 폰 턴의 진행·답
    public func fromSession(_ m: RemoteMessage) {
        outbox.enqueue(m)
        send(m)
        switch m {
        case .done, .error: control(["relay": "notify"])
        default: break
        }
    }

    /// 화면 사진·파일 보내기 (fileStart → 조각 → fileEnd)
    public func sendFile(id: String, name: String, mime: String, data: Data, caption: String?) {
        let start = RemoteMessage.fileStart(id: id, name: name, size: data.count, mime: mime, caption: caption)
        files[id] = (start, data)
        outbox.enqueueFile(start: start, path: URL(fileURLWithPath: name))
        stream(start, data)
    }

    private func stream(_ start: RemoteMessage, _ data: Data) {
        guard let id = start.id else { return }
        let chunks = RemoteChunker.chunks(of: data)
        send(start)
        for (i, c) in chunks.enumerated() { send(.fileChunk(id: id, index: i, data: c)) }
        let sha = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        send(.fileEnd(id: id, chunks: chunks.count, sha256: sha))
    }

    private func send(_ m: RemoteMessage) {
        guard let plain = try? m.encoded(), let f = try? RemoteCrypto.seal(plain, key: pairing.key, sender: .mac, seq: seq.next()) else { return }
        out(.frame(f))
    }
    private func control(_ o: [String: String]) {
        guard let d = try? JSONSerialization.data(withJSONObject: o, options: .sortedKeys) else { return }
        out(.text(String(decoding: d, as: UTF8.self)))
    }
    private func setOnline(_ v: Bool) { if phoneOnline != v { phoneOnline = v; onChange?() } }
}
