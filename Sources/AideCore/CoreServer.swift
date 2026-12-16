import Foundation

/// 윈도우·리눅스판의 두뇌 쪽 입구: 껍데기(Tauri 등)가 표준 입력으로 JSON 한 줄씩 보내면
/// SessionController 로 돌리고, 답은 표준 출력에 JSON 한 줄씩 낸다. 메시지 모양은 폰 원격(`RemoteMessage`)과 같다.
///   들어옴: {"t":"hello"} · {"t":"ask","id","text","target"?} · {"t":"run","id","prompt","shown"} · {"t":"stop"} · {"t":"new"}
///   나감:   history · status · delta · done · error · busy (폰과 같음)
///           + {"t":"turn","id","text"} (껍데기가 묻지 않은 턴: 예약된 일·되돌리기) · {"t":"remind","text","late"} (예약 알림)
/// 루틴·예약·한 일은 맥과 같은 JSON 파일(AidePaths.support)을 쓴다.
@MainActor
public final class CoreServer {
    public struct Files {
        public var routines: URL, schedules: URL, actions: URL
        public init(routines: URL = Routines.defaultURL, schedules: URL = Schedules.defaultURL, actions: URL = ActionLog.defaultURL) {
            self.routines = routines; self.schedules = schedules; self.actions = actions
        }
    }

    public let session: SessionController
    /// 내장 목소리: (글, 목소리, 언어, 끝나면) → wav 파일 경로. 없으면 tts 요청에 오류로 답한다
    public var localVoice: ((String, String, String, @escaping (Result<String, Error>) -> Void) -> Void)?
    private let files: Files
    public private(set) var store: ConversationStore
    private let save: (ConversationStore) -> Void
    private let output: (String) -> Void
    private let provider: () -> Provider
    private let makeFor: (Provider) -> AgentBackend
    private let setProvider: (Provider) -> Void
    private let restoreSession: (String?, Provider) -> Void
    private let readScreen: ((@escaping ([ScreenTextLine]?) -> Void) -> Void)?

    public init(makeBackend: @escaping () -> AgentBackend, store: ConversationStore,
                provider: @escaping () -> Provider = { AideSettings.provider },
                save: @escaping (ConversationStore) -> Void,
                saveSession: @escaping (String?) -> Void = { AideSettings.setSession($0, for: AideSettings.provider) },
                output: @escaping (String) -> Void, files: Files = Files(),
                makeBackendFor: ((Provider) -> AgentBackend)? = nil,
                setProvider: @escaping (Provider) -> Void = { AideSettings.provider = $0 },
                restoreSession: @escaping (String?, Provider) -> Void = { AideSettings.setSession($0, for: $1) },
                readScreen: ((@escaping ([ScreenTextLine]?) -> Void) -> Void)? = WindowsTools.screenReader) {
        self.readScreen = readScreen
        self.store = store
        self.files = files
        self.makeFor = makeBackendFor ?? { _ in makeBackend() }
        self.setProvider = setProvider
        self.restoreSession = restoreSession
        self.save = save
        self.output = output
        self.provider = provider
        weak var box: CoreServer?
        session = SessionController(makeBackend: makeBackend, speaker: SilentSpeaker(), speakAnswers: { false },
                                    saveSession: { id in saveSession(id); box?.change { $0.setSession(id) } })
        session.onRemoteEvent = { [weak self] m in
            guard let self else { return }
            self.emit(m)
            if let id = m.id, self.phoneTurns.contains(id) {
                self.remote?.fromSession(m)   // 폰 턴: 폰으로, PC 에선 소리 없음 (맥과 같음)
                if case .done = m { self.phoneTurns.remove(id) } else if case .error = m { self.phoneTurns.remove(id) }
            } else { self.speakFrom(m) }
        }
        session.onUserTurn = { [weak self] t in self?.change { $0.append(role: .user, text: t) } }
        session.onAnswer = { [weak self] t in self?.change { $0.append(role: .assistant, text: t) } }
        session.routines = { Routines.load(files.routines) }
        session.onActions = { req, acts, ans in ActionLog.append(ActionRecord(request: req, actions: acts, answer: ans), to: files.actions) }
        session.onDraw = { [weak self] c in self?.draw(c) }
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
        case "tts":
            let id = obj["id"] as? String ?? ""
            guard let voice = localVoice else {
                emitRaw(["t": "tts", "id": id, "error": L("내장 목소리가 아직 없어요.", "The built-in voice isn't installed.")]); return
            }
            voice(obj["text"] as? String ?? "", obj["voice"] as? String ?? "F1", obj["lang"] as? String ?? AppLanguage.current.ttsLang) { [weak self] r in
                switch r {
                case .success(let f): self?.emitRaw(["t": "tts", "id": id, "file": f])
                case .failure(let e): self?.emitRaw(["t": "tts", "id": id, "error": "\(e)"])
                }
            }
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
                                     pid: pid, windowId: hwnd) { emit(.busy(id: id)); break }
            // 말로 물었으면 맥처럼 바로 짧은 대답 ("네, 볼게요")
            if obj["voice"] as? Bool == true, !text.trimmingCharacters(in: .whitespaces).isEmpty {
                emitRaw(["t": "speak", "id": id, "text": Ack.phrase(ackCount), "ack": true]); ackCount += 1
            }
        case "remote":
            // 창이 안전한 곳(윈도우 DPAPI)에 둔 짝 정보를 넘겨줌. null 이면 연결 끊기
            setRemote((obj["qr"] as? String).flatMap(RemotePairing.init(qr:)))
        case "pairNew":
            // 새 비밀로 다시 짝짓기 — 창은 QR 을 보여 주고 저장한다
            let relay = (obj["relay"] as? String).flatMap(URL.init(string:)) ?? URL(string: "wss://aide-relay.aide-remote.workers.dev")!
            let p = RemotePairing.generate(relay: relay)
            emitRaw(["t": "pairing", "qr": p.qr])
            setRemote(p)
        case "relayOpen":
            remote?.opened(); emitRemoteState()
        case "relayClosed":
            remote?.closed()
        case "relayIn":
            if let b = obj["b64"] as? String, let d = Data(base64Encoded: b) { remote?.received(frame: d) }
        case "relayText":
            if let t = obj["text"] as? String { remote?.received(text: t) }
        case "phoneFile":
            if let id = obj["id"] as? String, let b = obj["b64"] as? String, let d = Data(base64Encoded: b) {
                remote?.sendFile(id: id, name: obj["name"] as? String ?? "screen.jpg", mime: obj["mime"] as? String ?? "image/jpeg",
                                 data: d, caption: obj["caption"] as? String)
            }
        case "wake":
            // "하이 에이드": 창이 받아 적은 말 → 맥과 같은 규칙. none(그냥 말) / wakeup(불렀음, 질문 기다림) / ask(질문 보냄)
            let id = obj["id"] as? String ?? UUID().uuidString
            let text = obj["text"] as? String ?? ""
            var question: String?
            if obj["awaiting"] as? Bool == true {
                question = WakeWordMatcher.match(text)?.remainder ?? WakeWordMatcher.stripLooseWakePrefix(text) ?? text
            } else if let m = WakeWordMatcher.match(text) {
                question = m.remainder
            }
            let q = question?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let result = question == nil ? "none" : q.isEmpty ? "wakeup" : "ask"
            emitRaw(["t": "wake", "id": id, "result": result, "text": q])
            guard result == "ask" else { break }
            emitRaw(["t": "turn", "id": id, "text": q])
            var ask: [String: Any] = ["t": "ask", "id": id, "text": q, "voice": true]
            if let target = obj["target"] { ask["target"] = target }
            if let d = try? JSONSerialization.data(withJSONObject: ask) { handle(line: String(decoding: d, as: UTF8.self)) }
        case "lists":
            emitLists()
        case "tool":
            // 메인 창의 루틴·예약 폼·지우기 — AI 가 쓰는 도구와 같은 코드
            let name = obj["name"] as? String ?? ""
            let r = AideTools.names.contains(name)
                ? AideTools.call(name, obj["args"] as? [String: Any] ?? [:], routinesURL: files.routines, schedulesURL: files.schedules)
                : ChromeMCP.CallResult(text: "모르는 도구: \(name)", isError: true)
            emitRaw(["t": "toolResult", "text": r.text, "isError": r.isError])
            if !r.isError { emitLists() }
        case "run":
            // 루틴 실행·되돌리기 부탁·직접 지시: AI 에는 prompt, 화면·기록에는 shown
            let id = obj["id"] as? String ?? UUID().uuidString
            var prompt = obj["prompt"] as? String ?? ""
            var shown = obj["shown"] as? String ?? prompt
            if let name = obj["routine"] as? String {
                guard let rt = Routines.load(files.routines).first(where: { Routines.key($0.name) == Routines.key(name) }) else {
                    return emit(.error(id: id, message: L("그런 루틴이 없어요.", "No such routine.")))
                }
                prompt = Routines.prompt(for: rt); shown = rt.name
            }
            if let undo = (obj["undo"] as? String).flatMap(UUID.init(uuidString:)) {
                guard let rec = ActionLog.load(files.actions).first(where: { $0.id == undo }) else {
                    return emit(.error(id: id, message: L("그 기록이 없어요.", "That record is gone.")))
                }
                prompt = ActionLog.undoPrompt(rec); shown = L("↩ 되돌리기: ", "↩ Undo: ") + rec.request
            }
            if session.submitRemote(id: id, text: prompt, spoken: false, fromPhone: false, display: shown) {
                emitRaw(["t": "turn", "id": id, "text": shown])
            } else { emit(.busy(id: id)) }
        case "rooms":
            emitRooms()
        case "room":
            if let id = (obj["id"] as? String).flatMap(UUID.init(uuidString:)) { selectRoom(id) }
        case "delete":
            if let id = (obj["id"] as? String).flatMap(UUID.init(uuidString:)) { deleteRoom(id) }
        case "provider":
            if let p = (obj["provider"] as? String).flatMap(Provider.init(rawValue:)) { switchProvider(p) }
        case "config":
            emitConfig()
        case "set":
            let p = provider()
            let v = obj["value"]
            switch obj["key"] as? String {
            case "model": AideSettings.setModel(v as? String, for: p)
            case "effort": if let e = v as? String { AideSettings.setEffort(e, for: p) }
            case "path":
                let s = (v as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                AideSettings.setCustomPath(s.isEmpty ? nil : s, for: p)
            case "fullTools": if let b = v as? Bool { AideSettings.fullTools = b }
            default: return emit(.error(id: "", message: "unknown setting"))
            }
            session.escapePressed()
            let make = makeFor
            session.replaceBackendFactory { make(p) }   // 다음 질문부터 새 설정으로 (대화는 이어짐)
            emitConfig()
        case "stop":
            session.escapePressed()
        case "new":
            session.newConversation()
        default:
            emit(.error(id: obj["id"] as? String ?? "", message: "unknown: \(t)"))
        }
    }

    public func shutdown() { session.shutdown() }

    // MARK: 대화방 (맥 AppDelegate.selectRoom/deleteRoom/switchProvider 와 같음)

    private func use(_ p: Provider, session sid: String?) {
        setProvider(p)
        restoreSession(sid, p)
        let make = makeFor
        session.replaceBackendFactory { make(p) }
    }

    private func selectRoom(_ id: UUID) {
        guard id != store.currentId, let room = store.room(id) else { return emitRooms() }
        session.escapePressed()   // 하던 답은 원래 방에 기록되게 먼저 멈춘다
        change { $0.select(id) }
        use(room.provider, session: room.sessionId)
        emit(.history(messages: history())); emitRooms()
    }

    private func deleteRoom(_ id: UUID) {
        let wasCurrent = id == store.currentId
        if wasCurrent { session.escapePressed() }
        change { $0.delete(id) }
        if wasCurrent {
            if let next = store.current { use(next.provider, session: next.sessionId) }
            else { session.newConversation() }
            emit(.history(messages: history()))
        }
        emitRooms()
    }

    private func switchProvider(_ p: Provider) {
        session.escapePressed()
        change { s in if let r = s.latestRoom(for: p) { s.select(r.id) } else { s.newRoom(provider: p) } }
        use(p, session: store.current?.sessionId)
        emit(.history(messages: history())); emitRooms()
    }

    // MARK: 읽기 — 맥 SessionController.speakNew 와 같은 문장 나누기 (창이 OS 목소리로 읽음)
    private var spokenId = "", spokenCount = 0, ackCount = 0

    private func speakFrom(_ m: RemoteMessage) {
        let id: String, sentences: [String]
        switch m {
        case .delta(let i, let text): id = i; sentences = SpokenText.completeSentences(text)
        case .done(let i, let text): id = i; sentences = SpokenText.allSentences(text)
        default: return
        }
        if id != spokenId { spokenId = id; spokenCount = 0 }
        // 답이 새 메시지로 바뀌어 짧아지면 처음부터 (맥: messageStarted 때 spokenCount = 0)
        if sentences.count < spokenCount { spokenCount = 0 }
        while spokenCount < sentences.count {
            emitRaw(["t": "speak", "id": id, "text": sentences[spokenCount]]); spokenCount += 1
        }
    }

    // MARK: 그리기 — 좌표가 정해진 도형은 바로, find 도형은 화면 글자를 읽은 뒤 (맥 Drawing + TextAnchor)
    private var scan: (at: Date, lines: [ScreenTextLine]?)?
    private var scanning = false
    private var waitingAnchors: [(DrawTarget, [AnchoredShape])] = []

    private func draw(_ c: DrawCommand) {
        var anchors: [AnchoredShape] = []
        let plain = c.shapes.compactMap { s -> [String: Any]? in
            if case .anchored(let a) = s { anchors.append(a); return nil }
            return s.json
        }
        if !plain.isEmpty || c.clear || anchors.isEmpty { emitDraw(c.target, clear: c.clear, plain) }
        guard !anchors.isEmpty else { return }
        if c.target == .board || readScreen == nil { return emitDraw(c.target, clear: false, place(anchors, nil)) }
        if let s = scan, Date().timeIntervalSince(s.at) < 4 { return emitDraw(c.target, clear: false, place(anchors, s.lines)) }
        waitingAnchors.append((c.target, anchors))
        guard !scanning else { return }
        scanning = true
        readScreen? { [weak self] lines in
            let finish = { @MainActor in
                guard let self else { return }
                self.scanning = false
                self.scan = (Date(), lines)
                let w = self.waitingAnchors; self.waitingAnchors = []
                for (t, a) in w { self.emitDraw(t, clear: false, self.place(a, lines)) }
            }
            // 메인 스레드에서 바로 부르면 바로(시험), 뒤 스레드면 메인으로 넘김
            if Thread.isMainThread { MainActor.assumeIsolated { finish() } } else { DispatchQueue.main.async { finish() } }
        }
    }

    /// 글자를 찾으면 그 자리, 못 찾으면 AI 가 준 대략 위치(hint), 그것도 없으면 버림
    private func place(_ anchors: [AnchoredShape], _ lines: [ScreenTextLine]?) -> [[String: Any]] {
        anchors.compactMap { a in
            if let lines, let r = ScreenText.find(a.find, hint: a.hint, in: lines) { return a.resolve(r).json }
            return a.hint.flatMap { a.resolve(DRect($0.x - 40, $0.y - 10, 80, 20)).json }
        }
    }

    private func emitDraw(_ target: DrawTarget, clear: Bool, _ shapes: [[String: Any]]) {
        guard clear || !shapes.isEmpty else { return }
        emitRaw(["t": "draw", "target": target.rawValue, "clear": clear, "shapes": shapes])
    }

    // MARK: 폰 연결 (RemoteLink)
    private var remote: RemoteLink?
    private var phoneTurns: Set<String> = []

    private func setRemote(_ p: RemotePairing?) {
        if remote != nil { emitRaw(["t": "relayClose"]) }
        remote = nil
        guard let p else { emitRemoteState(); return }
        let link = RemoteLink(pairing: p, out: { [weak self] o in
            switch o {
            case .frame(let d): self?.emitRaw(["t": "relayOut", "b64": d.base64EncodedString()])
            case .text(let t): self?.emitRaw(["t": "relaySend", "text": t])
            }
        }, submit: { [weak self] id, text, spoken in
            guard let self, self.session.submitRemote(id: id, text: text, spoken: spoken) else { return false }
            self.phoneTurns.insert(id)
            self.emitRaw(["t": "turn", "id": id, "text": text, "phone": true])
            return true
        }, history: { [weak self] in
            (self?.store.current?.messages.suffix(50) ?? []).map {
                .init(id: $0.id.uuidString, role: $0.role.rawValue, text: $0.text, date: Int64($0.date.timeIntervalSince1970 * 1000))
            }
        }, screenshot: { [weak self] id in self?.emitRaw(["t": "phoneShot", "id": id]) })
        link.onChange = { [weak self] in self?.emitRemoteState() }
        remote = link
        emitRaw(["t": "relayConnect", "url": link.connectURL, "auth": link.authorization])
        emitRemoteState()
    }

    private func emitRemoteState() {
        emitRaw(["t": "remoteState", "paired": remote != nil, "phone": remote?.phoneOnline ?? false])
    }

    private func emitLists() {
        let iso = ISO8601DateFormatter()
        let routines: [[String: Any]] = Routines.load(files.routines).map { ["name": $0.name, "request": $0.request] }
        let schedules: [[String: Any]] = Schedules.load(files.schedules).map {
            ["id": $0.id, "kind": $0.kind.rawValue, "text": $0.text, "repeat": $0.repeats.rawValue,
             "at": iso.string(from: $0.at), "when": Schedules.describe($0)]
        }
        let actions: [[String: Any]] = ActionLog.load(files.actions).map {
            ["id": $0.id.uuidString, "date": Int64($0.date.timeIntervalSince1970 * 1000), "request": $0.request,
             "actions": $0.actions, "answer": $0.answer]
        }
        emitRaw(["t": "lists", "routines": routines, "schedules": schedules, "actions": actions])
    }

    private func emitConfig() {
        let p = provider()
        let model = AideSettings.model(for: p)
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var o: [String: Any] = [
            "t": "config", "provider": p.rawValue,
            "models": p.models.map { ["id": $0, "label": Provider.modelLabel($0)] },
            "effort": AideSettings.effort(for: p), "efforts": p.efforts(for: model),
            "fullTools": AideSettings.fullTools,
        ]
        if let model { o["model"] = model }
        if let c = AideSettings.customPath(for: p) { o["path"] = c }
        if let f = ExecutableLocator.find(p.executable, env: ProcessInfo.processInfo.environment, home: home, custom: AideSettings.customPath(for: p)) {
            o["found"] = f
        }
        // 설정 도우미용: 세 AI 프로그램이 이 컴퓨터에 있는지
        var clis: [String: String] = [:]
        for q in Provider.allCases {
            clis[q.rawValue] = ExecutableLocator.find(q.executable, env: ProcessInfo.processInfo.environment, home: home, custom: AideSettings.customPath(for: q)) ?? ""
        }
        o["clis"] = clis
        emitRaw(o)
    }

    private func emitRooms() {
        let rooms: [[String: Any]] = store.sortedRooms.map {
            ["id": $0.id.uuidString, "title": $0.title, "provider": $0.provider.rawValue,
             "updated": Int64($0.updatedAt.timeIntervalSince1970 * 1000), "count": $0.messages.count]
        }
        var o: [String: Any] = ["t": "rooms", "provider": provider().rawValue, "rooms": rooms]
        if let c = store.currentId { o["current"] = c.uuidString }
        emitRaw(o)
    }

    /// 몇 초마다: 때가 된 예약. 알림은 창에 보내고, 일은 질문처럼 AI 에 보낸다. 답하는 중이면 다음으로 미룬다. (맥 AppDelegate.checkSchedules 와 같은 규칙)
    public func tick(now: Date = Date()) {
        let list = Schedules.load(files.schedules)
        guard list.contains(where: { $0.at <= now }), !session.isBusy else { return }
        let due = Schedules.due(list, now: now)
        guard due.changed else { return }
        try? Schedules.save(due.remaining, to: files.schedules)
        guard let first = due.fire.first else { return }
        let late = due.late.contains(first.id)
        let rest = due.fire.dropFirst()
        switch first.kind {
        case .remind:
            var text = first.text
            for r in rest where r.kind == .remind { text += "\n⏰ " + r.text }
            emitRaw(["t": "remind", "text": text, "late": late])
        case .task:
            let id = "sched-" + first.id
            let shown = "⏰ " + first.text
            if session.submitRemote(id: id, text: L("[예약된 작업 — 지금 할 시간] ", "[Scheduled job — it's time] ") + first.text,
                                    spoken: false, fromPhone: false, display: shown) {
                emitRaw(["t": "turn", "id": id, "text": shown])
            }
        }
        // 같이 때가 된 일은 다음 확인 때
        let laterTasks = rest.filter { $0.kind == .task || first.kind == .task }
        if !laterTasks.isEmpty {
            var l = Schedules.load(files.schedules)
            for var t in laterTasks { t.at = now; t.repeats = .none; t.id = Schedules.newId(); l.append(t) }
            try? Schedules.save(l.sorted { $0.at < $1.at }, to: files.schedules)
        }
    }

    private func history() -> [RemoteMessage.HistoryItem] {
        (store.current?.messages.suffix(50) ?? []).map {
            .init(id: $0.id.uuidString, role: $0.role.rawValue, text: $0.text, date: Int64($0.date.timeIntervalSince1970 * 1000))
        }
    }

    private func change(_ f: (inout ConversationStore) -> Void) { f(&store); save(store) }

    private func emitRaw(_ o: [String: Any]) {
        guard let d = try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys]),
              let s = String(data: d, encoding: .utf8) else { return }
        output(s)
    }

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
