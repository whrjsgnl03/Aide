import Foundation

/// 윈도우·리눅스판의 두뇌 쪽 입구: 껍데기(Tauri 등)가 표준 입력으로 JSON 한 줄씩 보내면
/// SessionController 로 돌리고, 답은 표준 출력에 JSON 한 줄씩 낸다. 메시지 모양은 폰 원격(`RemoteMessage`)과 같다.
///   들어옴: {"t":"hello"} · {"t":"ask","id","text"} · {"t":"stop"} · {"t":"new"}
///   나감:   history · status · delta · done · error · busy
@MainActor
public final class CoreServer {
    public let session: SessionController
    public private(set) var store: ConversationStore
    private let save: (ConversationStore) -> Void
    private let output: (String) -> Void
    private let provider: () -> Provider

    public init(makeBackend: @escaping () -> AgentBackend, store: ConversationStore,
                provider: @escaping () -> Provider = { AideSettings.provider },
                save: @escaping (ConversationStore) -> Void,
                saveSession: @escaping (String?) -> Void = { AideSettings.setSession($0, for: AideSettings.provider) },
                output: @escaping (String) -> Void) {
        self.store = store
        self.save = save
        self.output = output
        self.provider = provider
        weak var box: CoreServer?
        session = SessionController(makeBackend: makeBackend, speaker: SilentSpeaker(), speakAnswers: { false },
                                    saveSession: { id in saveSession(id); box?.change { $0.setSession(id) } })
        session.onRemoteEvent = { [weak self] m in self?.emit(m) }
        session.onUserTurn = { [weak self] t in self?.change { $0.append(role: .user, text: t) } }
        session.onAnswer = { [weak self] t in self?.change { $0.append(role: .assistant, text: t) } }
        session.onNewConversation = { [weak self] in
            guard let self else { return }
            let p = self.provider()
            self.change { $0.newRoom(provider: p) }
        }
        box = self
        if self.store.current == nil { let p = provider(); self.store.newRoom(provider: p) }
    }

    public func handle(line: String) {
        let raw = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }
        guard let obj = (try? JSONSerialization.jsonObject(with: Data(raw.utf8))) as? [String: Any],
              let t = obj["t"] as? String else {
            emit(.error(id: "", message: "bad line")); return
        }
        switch t {
        case "hello":
            emit(.history(messages: history()))
        case "ask":
            let id = obj["id"] as? String ?? UUID().uuidString
            let text = obj["text"] as? String ?? ""
            // 단축키를 누를 때 맨 앞이던 창 (창 쪽이 aide-win --foreground 로 알아 온다)
            let target = obj["target"] as? [String: Any] ?? [:]
            let pid = (target["pid"] as? NSNumber).map { Int32(truncating: $0) }
            let hwnd = (target["hwnd"] as? NSNumber)?.intValue
            if !session.submitRemote(id: id, text: text, spoken: false, fromPhone: false,
                                     frontApp: target["app"] as? String, windowTitle: target["title"] as? String,
                                     pid: pid, windowId: hwnd) { emit(.busy(id: id)) }
        case "stop":
            session.escapePressed()
        case "new":
            session.newConversation()
        default:
            emit(.error(id: obj["id"] as? String ?? "", message: "unknown: \(t)"))
        }
    }

    public func shutdown() { session.shutdown() }

    private func history() -> [RemoteMessage.HistoryItem] {
        (store.current?.messages.suffix(50) ?? []).map {
            .init(id: $0.id.uuidString, role: $0.role.rawValue, text: $0.text, date: Int64($0.date.timeIntervalSince1970 * 1000))
        }
    }

    private func change(_ f: (inout ConversationStore) -> Void) { f(&store); save(store) }

    private func emit(_ m: RemoteMessage) {
        guard let d = try? m.encoded(), let s = String(data: d, encoding: .utf8) else { return }
        output(s)
    }
}

/// 소리 없는 껍데기용 (윈도우판 1단계는 글로만)
final class SilentSpeaker: Speaker {
    func speak(_ text: String) {}
    func stop() {}
}
