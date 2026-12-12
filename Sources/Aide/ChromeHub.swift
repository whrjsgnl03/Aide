import AppKit
import Network
import AideCore

/// 내 컴퓨터 안(127.0.0.1)에서만 열리는 WebSocket 통로.
/// - Chrome 확장이 "ext" 로 붙어 명령을 기다리고
/// - AI 가 띄운 MCP 도우미(Aide --chrome-mcp)가 "tool" 로 붙어 명령을 보낸다.
/// 둘 다 처음에 토큰을 보내야 하고, 틀리면 바로 끊는다.
final class ChromeHub {
    static let shared = ChromeHub()

    private var listener: NWListener?
    /// 동시에 연결된 브라우저 확장들(Chrome · Aside 등). clientId 로 구분해 서로 끊지 않는다.
    private var exts: [String: NWConnection] = [:]
    private var extOrder: [String] = []
    private var activeExtId: String?
    /// 탭 ID → 해당 탭을 가진 브라우저 clientId (다중 브라우저 동시 사용 시 자동 라우팅)
    private var tabOwners: [Int: String] = [:]
    private var pending: [String: (tool: NWConnection, orig: Any, extId: String)] = [:]
    private var internalPending: [String: (extId: String, cb: (Bool, String) -> Void)] = [:]
    private let queue = DispatchQueue(label: "aide.chromehub")
    private(set) var token = ""
    /// 확장이 하나 이상 연결돼 있는지 (메뉴 표시용)
    var extensionConnected: Bool { queue.sync { !exts.isEmpty } }
    var onChange: (() -> Void)?
    /// aide_send_to_phone — 확장이 아니라 RemoteBridge 가 처리한다 (메인 스레드에서 불림)
    var onSendToPhone: ((String, String?) -> String)?

    func start() {
        let dev = ChromeBridgeConfig.isDev
        do { token = try ChromeBridgeConfig.loadOrCreateToken(at: ChromeBridgeConfig.tokenURL(dev: dev)) }
        catch { AideLog.write("chrome: 토큰 만들기 실패 \(error)"); return }
        let ws = NWProtocolWebSocket.Options()
        ws.autoReplyPing = true
        ws.maximumMessageSize = 8 << 20
        let params = NWParameters.tcp
        params.defaultProtocolStack.applicationProtocols.insert(ws, at: 0)
        params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: ChromeBridgeConfig.port(dev: dev))!)
        params.allowLocalEndpointReuse = true
        do {
            let l = try NWListener(using: params)
            l.newConnectionHandler = { [weak self] c in self?.accept(c) }
            l.stateUpdateHandler = { s in
                if case .failed(let e) = s { AideLog.write("chrome: 통로 열기 실패 \(e)") }
                if case .ready = s { AideLog.write("chrome: 통로 열림 127.0.0.1:\(ChromeBridgeConfig.port(dev: dev))") }
            }
            l.start(queue: queue)
            listener = l
        } catch { AideLog.write("chrome: 통로 열기 실패 \(error)") }
    }

    // MARK: - 연결

    private func accept(_ c: NWConnection) {
        c.start(queue: queue)
        var authed: String?   // "ext" | "tool" | "mac-tool"
        var extClientId: String?
        func loop() {
            c.receiveMessage { [weak self] data, _, _, error in
                guard let self else { return }
                if error != nil || data == nil { self.drop(c); return }
                guard let d = data, let msg = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { loop(); return }
                if authed == nil {
                    guard msg["type"] as? String == "hello", let t = msg["token"] as? String, self.same(t, self.token),
                          let role = msg["role"] as? String, role == "ext" || role == "tool" || role == "mac-tool" else {
                        AideLog.write("chrome: 토큰이 틀린 연결 → 끊음"); c.cancel(); return
                    }
                    authed = role
                    if role == "ext" {
                        let cid = (msg["clientId"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? ("legacy-" + UUID().uuidString)
                        extClientId = cid
                        if let old = self.exts[cid], old !== c { old.cancel() }
                        self.exts[cid] = c
                        self.extOrder.removeAll { $0 == cid }
                        self.extOrder.append(cid)
                        if (msg["focused"] as? Bool == true) || self.activeExtId == nil {
                            self.activeExtId = cid
                        }
                        AideLog.write("chrome: 확장 연결됨 (총 \(self.exts.count)개)")
                        DispatchQueue.main.async { self.onChange?() }
                    }
                    var ok: [String: Any] = ["type": "hello_ok"]
                    if role == "ext", let v = ChromeExtensionInstaller.bundledBuild { ok["build"] = v }
                    self.send(c, ok)
                    loop(); return
                }
                if authed == "ext" {
                    if let cid = extClientId { self.fromExtension(cid, msg) }
                } else if authed == "mac-tool" {
                    self.fromMacTool(c, msg)
                } else {
                    self.fromTool(c, msg)
                }
                loop()
            }
        }
        loop()
    }

    private func drop(_ c: NWConnection) {
        c.cancel()
        if let cid = exts.first(where: { $0.value === c })?.key {
            exts.removeValue(forKey: cid)
            extOrder.removeAll { $0 == cid }
            if activeExtId == cid { activeExtId = extOrder.last }
            tabOwners = tabOwners.filter { $0.value != cid }
            AideLog.write("chrome: 확장 연결 끊김 (남은 \(exts.count)개)")
            // 끊긴 확장에 대기 중이던 요청만 실패 처리 (다른 브라우저 연결은 유지)
            for (id, entry) in pending where entry.extId == cid {
                pending.removeValue(forKey: id)
                send(entry.tool, ["type": "result", "id": entry.orig, "ok": false, "text": "Chrome 확장 연결이 끊겼어요."])
            }
            for (id, entry) in internalPending where entry.extId == cid {
                internalPending.removeValue(forKey: id)
                entry.cb(false, "")
            }
            DispatchQueue.main.async { self.onChange?() }
        }
        pending = pending.filter { $0.value.tool !== c }
    }

    private func pickExtension(for args: [String: Any]) -> (String, NWConnection)? {
        if let tabNum = (args["tab"] as? Int) ?? (args["tab"] as? Double).map(Int.init) ?? (args["tab"] as? String).flatMap(Int.init),
           let owner = tabOwners[tabNum], let conn = exts[owner] {
            return (owner, conn)
        }
        if let active = activeExtId, let conn = exts[active] {
            return (active, conn)
        }
        if let last = extOrder.last, let conn = exts[last] {
            return (last, conn)
        }
        return nil
    }

    private func fromTool(_ c: NWConnection, _ msg: [String: Any]) {
        guard msg["type"] as? String == "call", let orig = msg["id"] else { return }
        if msg["tool"] as? String == AideTools.sendToPhoneName {
            let args = msg["args"] as? [String: Any] ?? [:]
            let path = args["path"] as? String ?? "", caption = args["caption"] as? String
            DispatchQueue.main.async { [weak self] in
                let text = self?.onSendToPhone?(path, caption) ?? "폰 연결 기능이 꺼져 있어요."
                self?.queue.async { self?.send(c, ["type": "result", "id": orig, "ok": true, "text": text]) }
            }
            return
        }
        guard !exts.isEmpty else {
            send(c, ["type": "result", "id": orig, "ok": false,
                     "text": "Aide Chrome 확장이 연결돼 있지 않아요. Chrome 이 켜져 있는지, Aide 메뉴 › Chrome 확장 설치를 했는지 확인하세요. 그동안은 aide-mac 도구로 하세요."])
            return
        }
        let toolName = msg["tool"] as? String ?? ""
        let args = msg["args"] as? [String: Any] ?? [:]

        // 브라우저 확장이 2개 이상(예: Chrome + Aside) 연결돼 있으면 chrome_tabs 는 모두 합쳐서 돌려준다
        if toolName == "chrome_tabs", exts.count > 1 {
            fanOutTabs(toolConn: c, origId: orig)
            return
        }

        guard let (extId, extConn) = pickExtension(for: args) else { return }
        let id = UUID().uuidString
        pending[id] = (c, orig, extId)
        var fwd = msg; fwd["id"] = id
        send(extConn, fwd)
    }

    private func fanOutTabs(toolConn: NWConnection, origId: Any) {
        let targets = extOrder.compactMap { cid in exts[cid].map { (cid, $0) } }
        guard !targets.isEmpty else { return }
        var remaining = targets.count
        var collected: [String: [String]] = [:]
        var replied = false

        func finish() {
            guard !replied else { return }
            replied = true
            var lines: [String] = []
            for (cid, _) in targets {
                if let ls = collected[cid] { lines.append(contentsOf: ls) }
            }
            let text = (lines.isEmpty ? "열린 탭이 없어요." : lines.joined(separator: "\n")) + "\n(▶ = 지금 보고 있는 탭)"
            send(toolConn, ["type": "result", "id": origId, "ok": true, "text": text])
        }

        var reqIds: [String] = []
        for (cid, conn) in targets {
            let id = "tabs-" + UUID().uuidString
            reqIds.append(id)
            internalPending[id] = (cid, { [weak self] ok, text in
                guard let self else { return }
                if ok {
                    self.recordTabs(from: text, owner: cid)
                    let tabLines = text.components(separatedBy: "\n").filter { $0.contains("[탭 ") }
                    collected[cid] = tabLines
                }
                remaining -= 1
                if remaining <= 0 { finish() }
            })
            send(conn, ["type": "call", "id": id, "tool": "chrome_tabs", "args": [:]])
        }
        queue.asyncAfter(deadline: .now() + 3.0) { [weak self] in
            guard let self, !replied else { return }
            for id in reqIds { self.internalPending.removeValue(forKey: id) }
            finish()
        }
    }

    private func fromMacTool(_ c: NWConnection, _ msg: [String: Any]) {
        guard msg["type"] as? String == "call", let orig = msg["id"],
              let tool = msg["tool"] as? String else { return }
        let args = msg["args"] as? [String: Any] ?? [:]
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let r = MacAutomationEngine.shared.call(name: tool, args: args)
            var back: [String: Any] = ["type": "result", "id": orig, "ok": !r.isError, "text": r.text]
            if let b64 = r.imageBase64 { back["imageBase64"] = b64 }
            if let mime = r.imageMimeType { back["imageMimeType"] = mime }
            self?.queue.async { self?.send(c, back) }
        }
    }

    private func fromExtension(_ cid: String, _ msg: [String: Any]) {
        let type = msg["type"] as? String
        if type == "focus" {
            activeExtId = cid
            extOrder.removeAll { $0 == cid }
            extOrder.append(cid)
            return
        }
        guard type == "result", let id = msg["id"] as? String else { return }
        let text = msg["text"] as? String ?? ""
        if msg["ok"] as? Bool == true { recordTabs(from: text, owner: cid) }
        if let entry = pending.removeValue(forKey: id) {
            var back = msg; back["id"] = entry.orig
            send(entry.tool, back)
            return
        }
        if let entry = internalPending.removeValue(forKey: id) {
            entry.cb(msg["ok"] as? Bool ?? false, text)
        }
    }

    /// 응답 텍스트에서 탭 ID(`[탭 123]`, `탭 123`, `tab=123`, `tab: 123`)를 추출해 소유 브라우저를 기억한다
    private func recordTabs(from text: String, owner: String) {
        guard !text.isEmpty else { return }
        let pattern = #"(?:탭\s+|tab[=:]\s*)(\d+)"#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return }
        let ns = text as NSString
        for m in re.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            if let num = Int(ns.substring(with: m.range(at: 1))) {
                tabOwners[num] = owner
            }
        }
    }

    /// 질문 시점 활성 브라우저 탭의 초압축 DOM 프리-스냅샷 (≤0.35초, 미연결·오류·시간초과 시 nil).
    /// 메인 스레드에서 부르지 말 것(백그라운드 스레드에서 세마포어 대기).
    func captureActiveTabSnapshot(budget: TimeInterval = 0.35) -> String? {
        final class Box: @unchecked Sendable { var text: String? }
        let box = Box()
        let sem = DispatchSemaphore(value: 0)
        let id = "snap-" + UUID().uuidString
        var sent = false
        queue.sync {
            guard let (extId, extConn) = pickExtension(for: [:]) else { return }
            internalPending[id] = (extId, { ok, text in
                if ok, !text.isEmpty { box.text = text }
                sem.signal()
            })
            send(extConn, [
                "type": "call",
                "id": id,
                "tool": "chrome_read",
                "args": ["compact": true, "max_chars": 1200, "max_elements": 75]
            ])
            sent = true
        }
        guard sent else { return nil }
        if sem.wait(timeout: .now() + budget) != .success {
            queue.async { [weak self] in self?.internalPending.removeValue(forKey: id) }
            return nil
        }
        return box.text
    }

    private func send(_ c: NWConnection, _ o: [String: Any]) {
        guard let d = try? JSONSerialization.data(withJSONObject: o) else { return }
        let meta = NWProtocolWebSocket.Metadata(opcode: .text)
        let ctx = NWConnection.ContentContext(identifier: "msg", metadata: [meta])
        c.send(content: d, contentContext: ctx, isComplete: true, completion: .contentProcessed { _ in })
    }

    /// 시간이 일정한 비교 (토큰 맞히기 방지)
    private func same(_ a: String, _ b: String) -> Bool {
        let x = Array(a.utf8), y = Array(b.utf8)
        guard x.count == y.count, !y.isEmpty else { return false }
        var diff: UInt8 = 0
        for i in x.indices { diff |= x[i] ^ y[i] }
        return diff == 0
    }
}

/// AI CLI 가 띄우는 MCP 도우미: `Aide --chrome-mcp`.
/// 메인 Aide.app 의 로컬 WebSocket 허브에 영속 연결을 유지해 매 호출 핸드셰이크 오버헤드를 제거한다.
final class ChromeMCPRunner {
    private enum ReceiveOutcome {
        case message([String: Any])
        case timedOut
        case disconnected
    }

    private let dev: Bool
    private let url: URL
    private var token: String
    private var task: URLSessionWebSocketTask?
    private var nextId = 1

    private init(dev: Bool) {
        self.dev = dev
        self.url = URL(string: "ws://127.0.0.1:\(ChromeBridgeConfig.port(dev: dev))")!
        self.token = Self.loadToken(dev: dev)
    }

    private static func loadToken(dev: Bool) -> String {
        (try? String(contentsOf: ChromeBridgeConfig.tokenURL(dev: dev), encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    static func run(dev: Bool) -> Never {
        let runner = ChromeMCPRunner(dev: dev)
        while let line = readLine(strippingNewline: true) {
            if line.isEmpty { continue }
            let reply = ChromeMCP.handle(line: line) { name, args in runner.call(name: name, args: args) }
            if let r = reply { print(r); fflush(stdout) }
        }
        runner.disconnect()
        exit(0)
    }

    private func ensureConnected() -> URLSessionWebSocketTask? {
        if let t = task, t.state == .running { return t }
        disconnect()
        if token.isEmpty { token = Self.loadToken(dev: dev) }
        guard !token.isEmpty else { return nil }
        for refreshAttempt in 0..<2 {
            let t = URLSession.shared.webSocketTask(with: url)
            t.maximumMessageSize = 8 << 20
            t.resume()
            if sendSync(t, ["type": "hello", "role": "tool", "token": token]),
               case .message(let hello) = receiveSync(t, timeout: 5),
               hello["type"] as? String == "hello_ok" {
                task = t
                return t
            }
            t.cancel(with: .normalClosure, reason: nil)
            if refreshAttempt == 0 {
                token = Self.loadToken(dev: dev)
                if token.isEmpty { return nil }
            }
        }
        return nil
    }

    private func disconnect() {
        task?.cancel(with: .normalClosure, reason: nil)
        task = nil
    }

    private func call(name: String, args: [String: Any]) -> ChromeMCP.CallResult {
        let timeout: Double = (name == "chrome_batch") ? 75 : 40
        for attempt in 0..<2 {
            guard let t = ensureConnected() else {
                return .init(text: "Aide 에 연결하지 못했어요. Aide 가 켜져 있는지 확인하세요. 그동안은 aide-mac 도구로 하세요.", isError: true)
            }
            let callId = nextId; nextId += 1
            guard sendSync(t, ["type": "call", "id": callId, "tool": name, "args": args]) else {
                disconnect()
                if attempt == 0 { continue }
                return .init(text: "명령을 보내지 못했어요.", isError: true)
            }
            switch receiveSync(t, timeout: timeout) {
            case .message(let r):
                return .init(text: r["text"] as? String ?? "", isError: !(r["ok"] as? Bool ?? false))
            case .timedOut:
                disconnect()
                return .init(text: "Chrome 이 \(Int(timeout))초 안에 답하지 않았어요.", isError: true)
            case .disconnected:
                disconnect()
                if attempt == 0 { continue }
                return .init(text: "Aide 연결이 끊겼어요.", isError: true)
            }
        }
        return .init(text: "Aide 에 연결하지 못했어요. 그동안은 aide-mac 도구로 하세요.", isError: true)
    }

    private func sendSync(_ t: URLSessionWebSocketTask, _ o: [String: Any]) -> Bool {
        let s = DispatchSemaphore(value: 0); var ok = false
        let text = String(data: (try? JSONSerialization.data(withJSONObject: o)) ?? Data(), encoding: .utf8) ?? "{}"
        t.send(.string(text)) { e in ok = e == nil; s.signal() }
        return s.wait(timeout: .now() + 5) == .success && ok
    }

    private func receiveSync(_ t: URLSessionWebSocketTask, timeout: Double) -> ReceiveOutcome {
        final class Box: @unchecked Sendable { var outcome: ReceiveOutcome = .disconnected }
        let box = Box()
        let s = DispatchSemaphore(value: 0)
        t.receive { r in
            if case .success(let m) = r {
                var d: Data?
                switch m { case .string(let txt): d = txt.data(using: .utf8); case .data(let x): d = x; @unknown default: break }
                if let obj = d.flatMap({ try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }) {
                    box.outcome = .message(obj)
                }
            }
            s.signal()
        }
        guard s.wait(timeout: .now() + timeout) == .success else { return .timedOut }
        return box.outcome
    }
}

/// AI CLI 가 띄우는 내장 macOS 자동화 MCP 도우미: `Aide --mac-mcp`.
/// 메인 Aide.app 의 로컬 WebSocket 허브에 영속 연결을 유지해 호출당 지연을 최소화(~1ms)하고,
/// 모든 AX·ScreenCaptureKit·CGEvent 를 메인 앱 권한(TCC)으로 실행한다.
final class MacMCPRunner {
    private enum ReceiveOutcome {
        case message([String: Any])
        case timedOut
        case disconnected
    }

    private let dev: Bool
    private let url: URL
    private var token: String
    private var task: URLSessionWebSocketTask?
    private var nextId = 1

    private init(dev: Bool) {
        self.dev = dev
        self.url = URL(string: "ws://127.0.0.1:\(ChromeBridgeConfig.port(dev: dev))")!
        self.token = Self.loadToken(dev: dev)
    }

    private static func loadToken(dev: Bool) -> String {
        (try? String(contentsOf: ChromeBridgeConfig.tokenURL(dev: dev), encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    static func run(dev: Bool) -> Never {
        let runner = MacMCPRunner(dev: dev)
        while let line = readLine(strippingNewline: true) {
            if line.isEmpty { continue }
            let reply = MacMCP.handle(line: line) { name, args in runner.call(name: name, args: args) }
            if let r = reply { print(r); fflush(stdout) }
        }
        runner.disconnect()
        exit(0)
    }

    private func ensureConnected() -> URLSessionWebSocketTask? {
        if let t = task, t.state == .running { return t }
        disconnect()
        if token.isEmpty { token = Self.loadToken(dev: dev) }
        guard !token.isEmpty else { return nil }
        for refreshAttempt in 0..<2 {
            let t = URLSession.shared.webSocketTask(with: url)
            t.maximumMessageSize = 16 << 20
            t.resume()
            if sendSync(t, ["type": "hello", "role": "mac-tool", "token": token]),
               case .message(let hello) = receiveSync(t, timeout: 5),
               hello["type"] as? String == "hello_ok" {
                task = t
                return t
            }
            t.cancel(with: .normalClosure, reason: nil)
            if refreshAttempt == 0 {
                token = Self.loadToken(dev: dev)
                if token.isEmpty { return nil }
            }
        }
        return nil
    }

    private func disconnect() {
        task?.cancel(with: .normalClosure, reason: nil)
        task = nil
    }

    private func call(name: String, args: [String: Any]) -> MacCallResult {
        let timeout: Double = (name == "mac_batch") ? 75 : 30
        for attempt in 0..<2 {
            guard let t = ensureConnected() else {
                return MacCallResult(text: "Aide 본체에 연결하지 못했어요. Aide 가 켜져 있는지 확인해 주세요.", isError: true)
            }
            let callId = nextId; nextId += 1
            guard sendSync(t, ["type": "call", "id": callId, "tool": name, "args": args]) else {
                // 전송 자체가 실패했을 때만 재연결 후 1회 재시도
                disconnect()
                if attempt == 0 { continue }
                return MacCallResult(text: "Aide 에 명령을 보내지 못했어요.", isError: true)
            }
            switch receiveSync(t, timeout: timeout) {
            case .message(let r):
                return MacCallResult(
                    text: r["text"] as? String ?? "",
                    isError: !(r["ok"] as? Bool ?? false),
                    imageBase64: r["imageBase64"] as? String,
                    imageMimeType: r["imageMimeType"] as? String
                )
            case .timedOut:
                // 이미 전송되어 실행 중일 수 있으므로 비멱등 도구를 중복 재시도하지 않는다
                disconnect()
                return MacCallResult(text: "Aide 응답 시간이 초과됐어요(\(Int(timeout))초).", isError: true)
            case .disconnected:
                disconnect()
                if attempt == 0 { continue }
                return MacCallResult(text: "Aide 연결이 끊겼어요.", isError: true)
            }
        }
        return MacCallResult(text: "Aide 에 연결하지 못했어요.", isError: true)
    }

    private func sendSync(_ t: URLSessionWebSocketTask, _ o: [String: Any]) -> Bool {
        let s = DispatchSemaphore(value: 0); var ok = false
        let text = String(data: (try? JSONSerialization.data(withJSONObject: o)) ?? Data(), encoding: .utf8) ?? "{}"
        t.send(.string(text)) { e in ok = e == nil; s.signal() }
        return s.wait(timeout: .now() + 5) == .success && ok
    }

    private func receiveSync(_ t: URLSessionWebSocketTask, timeout: Double) -> ReceiveOutcome {
        final class Box: @unchecked Sendable { var outcome: ReceiveOutcome = .disconnected }
        let box = Box()
        let s = DispatchSemaphore(value: 0)
        t.receive { r in
            if case .success(let m) = r {
                var d: Data?
                switch m { case .string(let txt): d = txt.data(using: .utf8); case .data(let x): d = x; @unknown default: break }
                if let obj = d.flatMap({ try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }) {
                    box.outcome = .message(obj)
                }
            }
            s.signal()
        }
        guard s.wait(timeout: .now() + timeout) == .success else { return .timedOut }
        return box.outcome
    }
}

/// Chrome 확장 파일을 Application Support 에 깔고(연결 정보 포함), 설치 안내를 띄운다
enum ChromeExtensionInstaller {
    static var bundled: URL? { Bundle.main.resourceURL?.appendingPathComponent("ChromeExtension") }

    /// 앱에 든 확장 파일의 지문
    static let bundledBuild: String? = {
        guard let b = bundled, let names = try? FileManager.default.contentsOfDirectory(atPath: b.path) else { return nil }
        return ChromeBridgeConfig.buildId(of: names.sorted().compactMap { try? Data(contentsOf: b.appendingPathComponent($0)) })
    }()

    static var installedDir: URL { ChromeBridgeConfig.extensionDir(dev: ChromeBridgeConfig.isDev) }
    static var isInstalled: Bool { FileManager.default.fileExists(atPath: installedDir.appendingPathComponent("manifest.json").path) }

    /// 파일을 (다시) 깐다. 이미 Chrome 에 올렸다면 확장이 다음 연결 때 버전을 보고 스스로 다시 불러온다.
    @discardableResult
    static func writeFiles() -> Bool {
        guard let src = bundled else { AideLog.write("chrome: 앱 안에 확장 파일이 없음"); return false }
        let fm = FileManager.default, dst = installedDir
        do {
            try fm.createDirectory(at: dst, withIntermediateDirectories: true)
            for f in try fm.contentsOfDirectory(atPath: src.path) {
                let to = dst.appendingPathComponent(f)
                try? fm.removeItem(at: to)
                try fm.copyItem(at: src.appendingPathComponent(f), to: to)
            }
            let dev = ChromeBridgeConfig.isDev
            let js = ChromeBridgeConfig.extensionConfigJS(port: ChromeBridgeConfig.port(dev: dev), token: ChromeHub.shared.token,
                                                              build: bundledBuild ?? "")
            try js.write(to: dst.appendingPathComponent("config.js"), atomically: true, encoding: .utf8)
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: dst.appendingPathComponent("config.js").path)
            return true
        } catch { AideLog.write("chrome: 확장 파일 깔기 실패 \(error)"); return false }
    }

    /// 메뉴 › Chrome 확장 설치: 파일 깔기 → 폴더 경로 복사 → Chrome 확장 페이지 열기 → 안내
    @MainActor static func install() {
        guard writeFiles() else {
            let a = NSAlert(); a.messageText = L("확장 파일을 만들지 못했어요", "Couldn't create the extension files"); a.runModal(); return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(installedDir.path, forType: .string)
        let open = Process()
        open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        open.arguments = ["-a", "Google Chrome", "chrome://extensions/"]
        try? open.run()
        NSWorkspace.shared.activateFileViewerSelecting([installedDir])
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = L("Chrome 에 Aide 확장 올리기 (한 번만)", "Add the Aide extension to Chrome (one time)")
        a.informativeText = AppLanguage.current == .en ? """
        On the Chrome Extensions page that just opened:
        1. Turn on 'Developer mode' at the top right.
        2. Click 'Load unpacked'.
        3. In the folder picker press ⌘⇧G → ⌘V (the path is copied) → Enter → 'Select'.

        Folder: \(installedDir.path)

        When done, 'Chrome Extension' in the Aide menu changes to 'connected'.
        """ : """
        방금 열린 Chrome 확장 프로그램 페이지에서:
        1. 오른쪽 위 '개발자 모드'를 켜요.
        2. '압축해제된 확장 프로그램 로드'를 눌러요.
        3. 폴더 고르는 창에서 ⌘⇧G → ⌘V (경로를 복사해 뒀어요) → Enter → '선택'.

        폴더: \(installedDir.path)

        다 되면 Aide 메뉴의 'Chrome 확장'이 '연결됨'으로 바뀌어요.
        """
        a.runModal()
    }
}

/// AGY 는 실행 인자로 MCP 를 넘길 수 없어 전역 설정에 aide-chrome 과 aide-mac 을 넣어 둔다 (설치된 Aide 만).
/// 기존에 있던 다른 서버(cua-computer-use 등)는 건드리지 않고, 파일이 없으면 새로 만든다.
enum AgyMCPConfig {
    static func ensure() {
        guard !ChromeBridgeConfig.isDev, let exe = Bundle.main.executablePath, exe.contains(".app/") else { return }
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".gemini/config/mcp_config.json")
        let existing = try? Data(contentsOf: url)
        if let existing,
           let o = try? JSONSerialization.jsonObject(with: existing) as? [String: Any],
           let servers = o["mcpServers"] as? [String: Any],
           (servers["aide-chrome"] as? [String: Any])?["command"] as? String == exe,
           (servers["aide-mac"] as? [String: Any])?["command"] as? String == exe {
            return
        }
        guard let out = try? AgyMCPConfigMerger.merge(existingJSON: existing, aideExecutable: exe) else { return }
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let tmp = url.appendingPathExtension("aide-tmp")
        do {
            try out.write(to: tmp)
            if FileManager.default.fileExists(atPath: url.path) {
                _ = try FileManager.default.replaceItemAt(url, withItemAt: tmp)
            } else {
                try FileManager.default.moveItem(at: tmp, to: url)
            }
            AideLog.write("mcp: AGY 설정에 aide-chrome·aide-mac 등록")
        } catch {
            AideLog.write("mcp: AGY 설정 쓰기 실패 \(error)")
        }
    }
}
