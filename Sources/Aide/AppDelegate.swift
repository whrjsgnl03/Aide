import AppKit
import Combine
import SwiftUI
import AideCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let hotkey = HotkeyMonitor()
    private let speech = SpeechInput()
    private let speaker = SystemSpeaker()
    private var session: SessionController!
    private var bubble: BubblePanel!
    private var menu: MenuBarController!
    private var bag = Set<AnyCancellable>()
    private var sigterm: DispatchSourceSignal?
    private let connections = Connections()
    private let drawing = DrawingController()
    private let conversations = Conversations()
    private let orb = OrbModel()

    // MARK: 대화방

    /// 시작할 때: 지금 AI 의 방을 고르고, 그 방의 대화 ID 로 이어 붙이게 한다
    private func prepareRoom() {
        let p = AideSettings.provider
        let legacy = AideSettings.session(for: p)   // 대화방 기능 이전에 이어 오던 대화
        conversations.update { s in
            if let cur = s.current, cur.provider == p { return }
            if let r = s.latestRoom(for: p) { s.select(r.id); return }
            s.newRoom(provider: p)
            s.setSession(legacy)
        }
        AideSettings.setSession(conversations.store.current?.sessionId, for: p)
    }

    /// 목록에서 방을 고르면 그 방의 AI·대화로 바꾼다
    private func selectRoom(_ id: UUID) {
        guard id != conversations.store.currentId, let room = conversations.store.room(id) else { return }
        session.escapePressed()   // 하던 답은 원래 방에 기록되게 먼저 멈춘다
        conversations.update { $0.select(id) }
        AideSettings.provider = room.provider
        AideSettings.setSession(room.sessionId, for: room.provider)
        session.replaceBackendFactory { BackendFactory.make(room.provider) }
    }

    private func deleteRoom(_ id: UUID) {
        let wasCurrent = id == conversations.store.currentId
        conversations.update { $0.delete(id) }
        guard wasCurrent else { return }
        if let next = conversations.store.current {
            AideSettings.provider = next.provider
            AideSettings.setSession(next.sessionId, for: next.provider)
            session.replaceBackendFactory { BackendFactory.make(next.provider) }
        } else {
            session.newConversation()
        }
    }

    /// 메뉴에서 AI 를 바꾸면 그 AI 의 최근 방으로 (없으면 새 방)
    func switchProvider(_ p: Provider) {
        session.escapePressed()
        AideSettings.provider = p
        conversations.update { s in
            if let r = s.latestRoom(for: p) { s.select(r.id) } else { s.newRoom(provider: p) }
        }
        AideSettings.setSession(conversations.store.current?.sessionId, for: p)
        session.replaceBackendFactory { BackendFactory.make(p) }
    }

    /// 로고를 누르면 대화 창
    private func openChat() {
        let (app, title) = Self.frontWindow()
        typingContext = (app, title, NSWorkspace.shared.frontmostApplication)
        session.openTextMode()
        bubble.beginTyping()
    }

    /// 창에 안내 한 줄 (답 읽기 중이 아닐 때만)
    private func notify(_ text: String) {
        guard !session.isBusy, !session.textMode, session.phase != .listening else { return }
        session.showMessage(text)
        bubble.show()
    }

    /// 처음 켤 때: cua-driver 확인, 지금 AI 를 자동 연결 테스트 (한 번만)
    private func firstRunChecks() {
        if Connections.cuaDriverPath == nil {
            notify("cua-driver가 필요해요. 메뉴 › AI 연결 › 설치하기를 눌러 주세요.")
            return
        }
        let p = AideSettings.provider
        if Connections.path(p) == nil {
            // 지금 AI 가 없으면 설치된 다른 AI 로 바꾼다
            if let other = Provider.allCases.first(where: { Connections.path($0) != nil }) {
                AideSettings.provider = other
                session.replaceBackendFactory { BackendFactory.make(other) }
                notify("\(p.title)를 찾을 수 없어서 \(other.title)로 연결했어요.")
            } else {
                notify("Claude, Codex, AGY 중 하나가 필요해요. 메뉴 › AI 연결을 확인해 주세요.")
            }
            return
        }
        if !UserDefaults.standard.bool(forKey: "connectionTested") {
            UserDefaults.standard.set(true, forKey: "connectionTested")
            connections.test(p)
        }
    }

    func applicationWillTerminate(_ note: Notification) { session?.shutdown() }

    /// pkill 등 SIGTERM 으로 끝날 때도 자식 CLI 를 정리한다
    private func handleSigterm() {
        signal(SIGTERM, SIG_IGN)
        let src = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        src.setEventHandler { NSApp.terminate(nil) }
        src.resume()
        sigterm = src
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        handleSigterm()
        Permissions.requestAll()

        prepareRoom()
        session = SessionController(makeBackend: { BackendFactory.make(AideSettings.provider) },
                                    speaker: speaker, speakAnswers: { AideSettings.speakAnswers },
                                    saveSession: { [weak self] id in
                                        AideSettings.setSession(id, for: AideSettings.provider)
                                        self?.conversations.update { $0.setSession(id) }
                                    })
        session.onUserTurn = { [weak self] t in self?.conversations.update { $0.append(role: .user, text: t) } }
        session.onAnswer = { [weak self] t in self?.conversations.update { $0.append(role: .assistant, text: t) } }
        session.onNewConversation = { [weak self] in
            self?.conversations.update { $0.newRoom(provider: AideSettings.provider) }
        }
        orb.isSpeaking = { [weak self] in self?.speaker.isSpeaking ?? false }
        speech.onLevel = { [weak self] l in self?.orb.setLevel(l) }
        let actions = BubbleActions(
            submit: { [weak self] t in self?.submitTyped(t) },
            close: { [weak self] in self?.closeTextMode() },
            dragChanged: { [weak self] t in self?.bubble.dragChanged(translation: t) },
            dragEnded: { [weak self] in self?.bubble.dragEnded() },
            selectRoom: { [weak self] id in self?.selectRoom(id) },
            newRoom: { [weak self] in self?.session.newConversation() },
            deleteRoom: { [weak self] id in self?.deleteRoom(id) },
            openChat: { [weak self] in self?.openChat() },
            relayout: { [weak self] in DispatchQueue.main.async { self?.bubble.layout() } })
        bubble = BubblePanel(rootView: BubbleView(session: session, conversations: conversations, orb: orb, actions: actions))
        bubble.shouldStay = { [weak self] in self?.speaker.isSpeaking ?? false }
        bubble.onHidden = { [weak self] in self?.drawing.clearScreen() }
        bubble.onLayout = { [weak self] in self?.drawing.repositionBoard() }
        drawing.bubbleFrame = { [weak self] in self?.bubble.isVisible == true ? self?.bubble.frame : nil }
        session.onDraw = { [weak self] cmd in
            self?.drawing.apply(cmd)
            self?.bubble.show()   // 말풍선을 그림 위로
        }
        session.onClearDrawings = { [weak self] in self?.drawing.clearAll() }
        connections.onFinished = { [weak self] p, s in
            switch s {
            case .ok(let sec): self?.notify(String(format: "%@ 연결됨 (%.1f초)", p.title, sec))
            case .failed(let m): self?.notify("\(p.title) 연결 실패: \(m)")
            default: break
            }
        }
        menu = MenuBarController(session: session, connections: connections, notify: { [weak self] in self?.notify($0) })
        menu.notifyVoiceChanged = { [weak self] in self?.speaker.warmUpIfLocal() }
        menu.onProviderPicked = { [weak self] p in self?.switchProvider(p) }

        session.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in DispatchQueue.main.async { self?.refreshBubble() } }
            .store(in: &bag)

        speech.onPartial = { [weak self] text in self?.session.partialTranscript(text) }
        hotkey.onHoldBegan = { [weak self] in self?.holdBegan() }
        hotkey.onHoldEnded = { [weak self] in self?.holdEnded() }
        hotkey.onHoldCancelled = { [weak self] in self?.speech.cancel(); self?.session.cancelListening() }
        hotkey.onEscape = { [weak self] in self?.escape() }
        hotkey.onComboTap = { [weak self] in self?.startTyping() }
        hotkey.start()

        session.warmUp()
        speaker.warmUpIfLocal()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.firstRunChecks() }
        if Permissions.missingNotice != nil {
            // 권한 요청 창에 답할 시간을 준 뒤에도 빠져 있으면 알린다
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
                guard let self, let n = Permissions.missingNotice else { return }
                self.session.showError(n); self.bubble.show()
            }
        }
        debugAskIfRequested()
    }

    /// 개발용: AIDE_ASK="질문" 으로 실행하면 말한 것처럼 흘려보내고, 상태를 로그로 남긴다
    private func debugAskIfRequested() {
        // 개발용: 키보드 포커스를 가져가지 않고 텍스트 모드 화면만 띄운다 (스크린샷 확인용)
        if let q = ProcessInfo.processInfo.environment["AIDE_TEXTVIEW"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
                guard let self else { return }
                self.session.startTyping(); self.bubble.show()
                self.session.submitTyped(q, frontApp: nil, windowTitle: nil)
            }
        }
        if ProcessInfo.processInfo.environment["AIDE_TYPE"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.startTyping() }
        }
        guard let q = ProcessInfo.processInfo.environment["AIDE_ASK"] else { return }
        session.$phase.sink { [weak self] p in NSLog("AIDE phase=\(p) answer=\(self?.session.answerText ?? "")") }.store(in: &bag)
        session.$answerText.map { !$0.isEmpty }.removeDuplicates().filter { $0 }.sink { _ in NSLog("AIDE first-text") }.store(in: &bag)
        let env = ProcessInfo.processInfo.environment
        let delay = Double(env["AIDE_DELAY"] ?? "1") ?? 1
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            self.session.listeningStarted(); self.bubble.show(); self.speaker.prepare()
            let (app, title) = Self.frontWindow()
            self.session.finalTranscript(q, frontApp: app, windowTitle: title)
            if let esc = env["AIDE_ESC"].flatMap(Double.init) {
                DispatchQueue.main.asyncAfter(deadline: .now() + esc) {
                    NSLog("AIDE esc"); self.session.escapePressed()
                    if let q2 = env["AIDE_ASK2"] {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                            self.session.listeningStarted()
                            self.session.finalTranscript(q2, frontApp: app, windowTitle: title)
                        }
                    }
                }
            }
        }
    }

    // MARK: 텍스트 모드 (⌥⌘)
    private var typingContext: (app: String?, title: String?, previous: NSRunningApplication?) = (nil, nil, nil)

    private func startTyping() {
        holdToken += 1
        speech.cancel()
        let (app, title) = Self.frontWindow()
        typingContext = (app, title, NSWorkspace.shared.frontmostApplication)
        NSSound(named: "Tink")?.play()
        speaker.prepare()
        session.startTyping()
        bubble.beginTyping()
    }

    private func submitTyped(_ text: String) {
        // 텍스트 모드 창은 열어 둔 채로 이어서 입력할 수 있게 포커스를 유지한다
        session.submitTyped(text, frontApp: typingContext.app, windowTitle: typingContext.title)
    }

    private func finishTypingFocus() {
        guard bubble.isTyping else { return }
        bubble.endTyping()
        typingContext.previous?.activate()   // 원래 쓰던 앱으로 키보드를 돌려준다
    }

    private func closeTextMode() {
        session.closeTextMode()
        finishTypingFocus()
        bubble.resetPosition()   // 다음엔 기본 자리(아래 가운데)로
    }

    private func escape() {
        if session.isBusy { session.escapePressed(); return }
        // 텍스트 모드 창은 그 창에 키보드가 있을 때만 Esc 로 닫는다 (다른 앱에서 누른 Esc 로 닫히지 않게)
        if session.textMode, bubble.isKeyWindow { closeTextMode(); return }
        session.escapePressed()
    }

    // MARK: 음성 (⌥ 길게)
    /// 떼고 나서 말끝이 잘리지 않게 조금 더 듣는다
    private static let releaseTail: TimeInterval = 0.6
    private var holdToken = 0

    private func holdBegan() {
        AideLog.write("hotkey: Option 길게 누름 (마이크 권한 \(Permissions.microphone), 음성 인식 권한 \(Permissions.speech))")
        holdToken += 1
        if !session.textMode { finishTypingFocus() }
        NSSound(named: "Tink")?.play()
        if !Permissions.microphone || !Permissions.speech, let notice = Permissions.missingNotice {
            session.showError(notice); bubble.show(); return
        }
        session.listeningStarted()
        speaker.prepare()
        do { try speech.start() } catch {
            session.showError(error.localizedDescription)
        }
        bubble.show()
    }

    private func holdEnded() {
        guard session.phase == .listening else { return }   // 권한 오류 등으로 안 듣고 있었으면 그대로 둔다
        let (app, title) = Self.frontWindow()
        let token = holdToken
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.releaseTail) { [weak self] in
            guard let self, token == self.holdToken, self.session.phase == .listening else { return }
            self.speech.finish { [weak self] text in
                self?.session.finalTranscript(text, frontApp: app, windowTitle: title)
            }
        }
    }

    private func refreshBubble() {
        menu.refresh()
        if !session.textMode { finishTypingFocus() }
        switch session.phase {
        case .hidden: bubble.hide(after: nil)
        case .listening, .typing, .thinking, .looking, .working: bubble.show()
        case .answered: bubble.show(); if !session.textMode { bubble.hide(after: 6) }   // 텍스트 모드는 ✕ 로만 닫힘
        case .error: bubble.show(); if !session.textMode { bubble.hide(after: 5) }
        }
    }

    /// 맨 앞 앱 이름과 창 제목 (AX, 실패하면 nil)
    static func frontWindow() -> (String?, String?) {
        guard let app = NSWorkspace.shared.frontmostApplication else { return (nil, nil) }
        let ax = AXUIElementCreateApplication(app.processIdentifier)
        var win: CFTypeRef?
        var title: String?
        if AXUIElementCopyAttributeValue(ax, kAXFocusedWindowAttribute as CFString, &win) == .success, let win {
            var t: CFTypeRef?
            if AXUIElementCopyAttributeValue(win as! AXUIElement, kAXTitleAttribute as CFString, &t) == .success {
                title = t as? String
            }
        }
        return (app.localizedName, title)
    }
}
