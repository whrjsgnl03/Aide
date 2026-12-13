import AppKit
import AideCore
import CryptoKit
import Network
import ScreenCaptureKit

/// 맥 ↔ 중계 서버 ↔ 폰. 내용은 전부 암호화해서 보내고, 서버는 그대로 넘기기만 한다.
@MainActor
final class RemoteBridge: ObservableObject {
    struct State: Equatable { var connected = false; var phoneOnline = false }
    @Published private(set) var state = State()
    @Published private(set) var pairing: RemotePairing?

    /// 배포한 중계 서버 (개발 중엔 AIDE_RELAY=ws://127.0.0.1:8787 로 바꿀 수 있다)
    static let defaultRelay = "wss://aide-relay.aide-remote.workers.dev"
    static var relayURL: URL {
        URL(string: ProcessInfo.processInfo.environment["AIDE_RELAY"]
            ?? UserDefaults.standard.string(forKey: "remoteRelay") ?? defaultRelay)!
    }
    private static var dev: Bool { Bundle.main.bundleIdentifier?.hasSuffix(".dev") ?? false }
    private static var keychainService: String { dev ? "aide-remote-dev" : "aide-remote" }

    private let session: SessionController
    private let conversations: () -> ConversationStore
    private var task: URLSessionWebSocketTask?
    private var seq = RemoteSeq()
    private var replay = RemoteReplayGuard()
    private var outbox = RemoteOutbox()
    private var backoff: Double = 1
    private var running = false
    private var pingTimer: Timer?
    private var reconnectWork: DispatchWorkItem?
    private let pathMonitor = NWPathMonitor()
    private var wakeObserver: NSObjectProtocol?
    private var screenObserver: NSObjectProtocol?

    init(session: SessionController, conversations: @escaping () -> ConversationStore) {
        self.session = session
        self.conversations = conversations
        if let qr = Keychain.readItem(service: Self.keychainService, account: "pairing") { pairing = RemotePairing(qr: qr) }
        session.onRemoteEvent = { [weak self] m in self?.fromSession(m) }
    }

    // MARK: - 켜고 끄기

    func start() {
        guard pairing != nil, !running else { return }
        running = true
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reconnectNow() }
        }
        pathMonitor.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            DispatchQueue.main.async { self?.reconnectNow() }
        }
        pathMonitor.start(queue: .main)
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.sendMacState() }
        }
        connect()
    }

    func stop() {
        running = false
        pathMonitor.cancel()
        if let o = wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(o) }
        if let o = screenObserver { NotificationCenter.default.removeObserver(o) }
        wakeObserver = nil; screenObserver = nil
        disconnect()
    }

    /// 새 비밀로 다시 짝짓기 (예전 폰은 더는 못 들어온다). 새 QR 을 보여 줄 pairing 을 돌려준다.
    @discardableResult
    func repair() -> RemotePairing {
        let old = pairing
        let p = RemotePairing.generate(relay: Self.relayURL)
        // 예전 방에 폰 자리 비우기 (같은 방이 아니면 그냥 새 방)
        if let old { postReset(old) }
        pairing = p
        Keychain.saveItem(service: Self.keychainService, account: "pairing", value: p.qr)
        outbox = RemoteOutbox()
        disconnect()
        if running { connect() } else { start() }
        return p
    }

    func unpair() {
        if let old = pairing { postReset(old) }
        stop()
        pairing = nil
        Keychain.deleteItem(service: Self.keychainService, account: "pairing")
    }

    private func postReset(_ p: RemotePairing) {
        var req = URLRequest(url: Self.httpURL(p, path: "/reset"))
        req.httpMethod = "POST"
        req.setValue("Bearer \(p.macToken)", forHTTPHeaderField: "Authorization")
        URLSession.shared.dataTask(with: req).resume()
    }

    private static func httpURL(_ p: RemotePairing, path: String = "") -> URL {
        var c = URLComponents(url: p.relay, resolvingAgainstBaseURL: false)!
        c.scheme = p.relay.scheme == "ws" ? "http" : "https"
        c.path = "/v1/room/\(p.roomId)\(path)"
        return c.url!
    }

    // MARK: - 연결

    private func connect() {
        guard running, let p = pairing, task == nil else { return }
        var c = URLComponents(url: p.relay, resolvingAgainstBaseURL: false)!
        c.path = "/v1/room/\(p.roomId)"
        c.queryItems = [.init(name: "role", value: "mac")]
        var req = URLRequest(url: c.url!)
        req.setValue("Bearer \(p.macToken)", forHTTPHeaderField: "Authorization")
        let t = URLSession.shared.webSocketTask(with: req)
        t.maximumMessageSize = RemoteChunker.maxFrame + 1024
        task = t
        t.resume()
        receive(t)
        sendControl(["relay": "presence"])
        pingTimer?.invalidate()
        pingTimer = Timer.scheduledTimer(withTimeInterval: 25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.task?.send(.string("ping")) { _ in } }
        }
    }

    private func disconnect() {
        pingTimer?.invalidate(); pingTimer = nil
        reconnectWork?.cancel(); reconnectWork = nil
        task?.cancel(with: .normalClosure, reason: nil)
        task = nil
        state = State()
    }

    private func reconnectNow() {
        guard running else { return }
        backoff = 1
        if task == nil || task?.state != .running { disconnect(); connect() }
    }

    private func scheduleReconnect() {
        guard running else { return }
        disconnect()
        let delay = backoff
        backoff = min(backoff * 2, 30)
        let w = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.connect() } }
        reconnectWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: w)
    }

    private func receive(_ t: URLSessionWebSocketTask) {
        t.receive { [weak self] result in
            DispatchQueue.main.async {
                guard let self, self.task === t else { return }
                switch result {
                case .failure(let e):
                    AideLog.write("remote: 연결 끊김 — \(e.localizedDescription)")
                    self.scheduleReconnect()
                case .success(let msg):
                    if !self.state.connected { self.state.connected = true; self.backoff = 1; AideLog.write("remote: 중계 서버 연결됨") }
                    switch msg {
                    case .data(let d): self.fromPhone(frame: d)
                    case .string(let s): self.fromRelay(s)
                    @unknown default: break
                    }
                    self.receive(t)
                }
            }
        }
    }

    private func fromRelay(_ s: String) {
        guard s != "pong", let d = s.data(using: .utf8),
              let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return }
        switch o["relay"] as? String {
        case "presence": state.phoneOnline = o["phone"] as? Bool ?? false
        case "peer-offline": state.phoneOnline = false
        default: break
        }
    }

    // MARK: - 폰에서

    private func fromPhone(frame: Data) {
        guard let p = pairing, let o = try? RemoteCrypto.open(frame, key: p.key), o.sender == .phone,
              replay.accept(o.seq), let m = try? RemoteMessage.decode(o.plain) else {
            AideLog.write("remote: 못 여는 프레임 버림 (\(frame.count)B)")
            return
        }
        state.phoneOnline = true
        switch m {
        case .hello:
            send(.history(messages: history()))
            sendMacState()
            for item in outbox.drain() {
                switch item {
                case .message(let msg): send(msg)
                case .file(let start, let path): streamFile(start: start, path: path)
                }
            }
        case .ack(let id):
            outbox.ack(id)
        case .ask(let id, let text, let spoken):
            if !session.submitRemote(id: id, text: text, spoken: spoken) {
                let busy = RemoteMessage.busy(id: id)
                outbox.enqueue(busy)
                send(busy)
            }
        case .screenshotRequest(let id):
            sendScreenshot(requestId: id)
        default:
            break
        }
    }

    private func history() -> [RemoteMessage.HistoryItem] {
        let msgs = conversations().current?.messages.suffix(50) ?? []
        return msgs.map { .init(id: $0.id.uuidString, role: $0.role.rawValue, text: $0.text,
                                date: Int64($0.date.timeIntervalSince1970 * 1000)) }
    }

    // MARK: - 폰으로

    private func fromSession(_ m: RemoteMessage) {
        outbox.enqueue(m)   // done·error 만 쌓인다
        send(m)
        switch m {
        case .done, .error: sendControl(["relay": "notify"])   // 폰이 앱 밖이면 푸시
        default: break
        }
    }

    private func send(_ m: RemoteMessage, completion: ((Bool) -> Void)? = nil) {
        guard let p = pairing, let t = task, let plain = try? m.encoded(),
              let frame = try? RemoteCrypto.seal(plain, key: p.key, sender: .mac, seq: seq.next()) else {
            completion?(false); return
        }
        t.send(.data(frame)) { err in DispatchQueue.main.async { completion?(err == nil) } }
    }

    private func sendControl(_ o: [String: String]) {
        guard let t = task, let d = try? JSONSerialization.data(withJSONObject: o), let s = String(data: d, encoding: .utf8) else { return }
        t.send(.string(s)) { _ in }
    }

    /// AI 도구 aide_send_to_phone. 검사는 도우미가 이미 했지만 한 번 더.
    func sendFile(path: String, caption: String?) -> String {
        guard pairing != nil else { return "폰이 연결돼 있지 않아요. Aide 설정 › 폰에서 쓰기 에서 먼저 연결해야 해요." }
        if path == "screenshot" {
            if let reason = screenAvailableReason() { return reason }
            return sendScreenshot(requestId: nil, caption: caption) ? "맥 화면 사진을 폰으로 보냈어요." : "화면을 찍지 못했어요."
        }
        if let e = AideTools.validateSendToPhone(path: path) { return e }
        let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
        let start = RemoteMessage.fileStart(id: "f-" + UUID().uuidString.prefix(8).lowercased(), name: url.lastPathComponent,
                                            size: size, mime: Self.mime(url), caption: caption)
        outbox.enqueueFile(start: start, path: url)
        streamFile(start: start, path: url)
        return state.phoneOnline ? "폰으로 보내는 중이에요: \(url.lastPathComponent)"
                                 : "폰이 지금 꺼져 있어서, 폰이 Aide 를 열면 받아요: \(url.lastPathComponent)"
    }

    @discardableResult
    private func sendScreenshot(requestId: String?, caption: String? = nil) -> Bool {
        if let reason = screenAvailableReason() {
            if let id = requestId { send(.error(id: id, message: reason)) }
            return false
        }
        guard let img = NativeScreenCapture.captureDisplay(maxDimension: 2000),
              let saved = NativeScreenCapture.saveJPEG(img, quality: 0.7) else {
            if let id = requestId { send(.error(id: id, message: L("화면을 찍지 못했어요.", "Couldn't capture the screen."))) }
            return false
        }
        let f = DateFormatter(); f.dateFormat = "HHmm"
        let id = requestId ?? "s-" + UUID().uuidString.prefix(8).lowercased()
        let start = RemoteMessage.fileStart(id: id, name: "screen-\(f.string(from: Date())).jpg", size: saved.data.count,
                                            mime: "image/jpeg", caption: caption)
        outbox.enqueueFile(start: start, path: saved.url)
        streamFile(start: start, path: saved.url)
        return true
    }

    /// 화면이 생기거나 없어질 때(뚜껑 닫기 등) 폰에 알린다
    private func sendMacState() {
        guard state.phoneOnline else { return }
        send(.macState(awake: true, screen: screenAvailableReason() == nil))
    }

    private func screenAvailableReason() -> String? {
        RemoteScreen.unavailableReason(hasDisplay: !NSScreen.screens.isEmpty, hasPermission: CGPreflightScreenCaptureAccess())
    }

    /// fileStart → 조각들 → fileEnd. 하나 보내고 끝나면 다음 (자연스러운 흐름 조절).
    private func streamFile(start: RemoteMessage, path: URL) {
        guard task != nil, case .fileStart(let id, _, _, _, _) = start,
              let data = try? Data(contentsOf: path, options: .mappedIfSafe) else { return }
        let chunks = RemoteChunker.chunks(of: data)
        let sha = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        var queue: [RemoteMessage] = [start] + chunks.enumerated().map { .fileChunk(id: id, index: $0.offset, data: $0.element) }
        queue.append(.fileEnd(id: id, chunks: chunks.count, sha256: sha))
        func pump() {
            guard !queue.isEmpty else { return }
            let m = queue.removeFirst()
            send(m) { ok in if ok { pump() } }   // 끊기면 멈춤 → 다시 연결해 hello 오면 outbox 가 처음부터
        }
        pump()
    }

    private static func mime(_ u: URL) -> String {
        switch u.pathExtension.lowercased() {
        case "jpg", "jpeg": return "image/jpeg"
        case "png": return "image/png"
        case "heic": return "image/heic"
        case "pdf": return "application/pdf"
        case "txt", "md": return "text/plain"
        case "zip": return "application/zip"
        case "mp4", "mov": return "video/mp4"
        case "mp3", "m4a": return "audio/mpeg"
        default: return "application/octet-stream"
        }
    }
}
