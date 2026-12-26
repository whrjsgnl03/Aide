import AppKit
import ObjCCatch
import Combine
import SwiftUI
import AideCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let hotkey = HotkeyMonitor()
    private let speech = SpeechInput()
    private let wake = WakeWordListener()
    private let speaker = SystemSpeaker()
    private var session: SessionController!
    private(set) var remote: RemoteBridge!
    private var bubble: BubblePanel!
    private var menu: MenuBarController!
    private var bag = Set<AnyCancellable>()
    private var sigterm: DispatchSourceSignal?
    private let connections = Connections()
    private let drawing = DrawingController()
    private let conversations = Conversations()
    private let orb = OrbModel()
    private let grab = ScreenGrab()
    private var holdTarget = FrontTarget()
    private var ackCount = 0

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
        orbPinned = false
        typingContext = (Self.frontTarget(), NSWorkspace.shared.frontmostApplication)
        session.openTextMode()
        bubble.beginTyping()
    }

    /// 메인 창 (메뉴 › Aide 열기, Dock·Finder 에서 다시 열기)
    func openMain(_ section: MainSection? = nil) {
        var a = MainActions()
        a.submit = { [weak self] t in
            guard let self else { return }
            // 메인 창에서 물은 것은 창 스냅샷 없이 (맨 앞이 Aide 자신이라). 화면이 필요하면 AI 가 aide-mac 으로 본다.
            self.session.submitTyped(t, frontApp: nil, windowTitle: nil)
        }
        a.stop = { [weak self] in self?.session.escapePressed() }
        a.selectRoom = { [weak self] id in self?.selectRoom(id) }
        a.newRoom = { [weak self] in self?.session.newConversation() }
        a.deleteRoom = { [weak self] id in self?.deleteRoom(id) }
        a.switchProvider = { [weak self] p in self?.switchProvider(p) }
        a.wakeToggled = { [weak self] on in
            guard let self else { return }
            if on { if !self.wake.isRunning { self.wake.start() } } else { self.wake.stop() }
        }
        a.menuBarIconToggled = { [weak self] on in self?.setMenuBarIcon(on) }
        a.voiceChanged = { [weak self] in self?.speaker.warmUpIfLocal(); self?.speaker.warmAcks() }
        a.runRoutine = { [weak self] r in self?.runFromMenu(Routines.prompt(for: r), shownAs: r.name) }
        a.undo = { [weak self] rec in
            self?.runFromMenu(ActionLog.undoPrompt(rec), shownAs: L("되돌리기: \(rec.request)", "Undo: \(rec.request)"))
        }
        a.notify = { [weak self] in self?.notify($0) }
        a.setupGuide = { [weak self] in self?.showSetupGuide() }
        a.setHotkeyRecorder = { [weak self] r in self?.hotkey.recorder = r }
        MainWindow.show(session: session, conversations: conversations, orb: orb, connections: connections, actions: a, section: section)
    }

    /// 메뉴바 아이콘 켜고 끄기. 끄면 Dock 에 보인다(그래야 다시 열 수 있다).
    func setMenuBarIcon(_ on: Bool) {
        AideSettings.showMenuBarIcon = on
        menu.applyIconVisibility()
        NSApp.setActivationPolicy(on && !MainWindow.isVisible ? .accessory : .regular)
        AideLog.write("menu: 메뉴바 아이콘 \(on ? "켬" : "끔")")
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openMain()
        return true
    }

    /// 처음 설정 도우미 (처음 켤 때, 또는 메뉴 › 설정 도우미)
    func showSetupGuide() {
        Onboarding.show(connections: connections,
                        onUseProvider: { [weak self] p in self?.switchProvider(p) },
                        onWakeToggled: { [weak self] on in
            guard let self else { return }
            if on { if !self.wake.isRunning { self.wake.start() } } else { self.wake.stop() }
        },
                        onFinish: { [weak self] in
            guard let self else { return }
            // 도우미에서 마이크·음성 인식을 허락했으면 호출어 듣기를 바로 켠다
            if AideSettings.wakeWordEnabled, !self.wake.isRunning, Permissions.microphone, Permissions.speech { self.wake.start() }
            self.menu?.refresh()
        })
    }

    /// 창에 안내 한 줄 (답 읽기 중이 아닐 때만)
    private func notify(_ text: String) {
        guard !Onboarding.isShowing else { return }   // 설정 도우미가 이미 보여 주고 있다
        guard !session.isBusy, !session.textMode, session.phase != .listening else { return }
        session.showMessage(text)
        bubble.show()
    }

    /// 처음 켤 때: 지금 AI 를 자동 연결 테스트 (한 번만)
    private func firstRunChecks() {
        let p = AideSettings.provider
        if Connections.path(p) == nil {
            // 지금 AI 가 없으면 설치된 다른 AI 로 바꾼다
            if let other = Provider.allCases.first(where: { Connections.path($0) != nil }) {
                AideSettings.provider = other
                session.replaceBackendFactory { BackendFactory.make(other) }
                notify(L("\(p.title)를 찾을 수 없어서 \(other.title)로 연결했어요.", "Couldn't find \(p.title), so connected \(other.title) instead."))
            } else {
                notify(L("Claude, Codex, AGY 중 하나가 필요해요. 메뉴 › AI 연결을 확인해 주세요.", "Claude, Codex or AGY is needed. Check menu › AI Connection."))
            }
            return
        }
        if !UserDefaults.standard.bool(forKey: "connectionTested") {
            UserDefaults.standard.set(true, forKey: "connectionTested")
            connections.test(p)
        }
    }

    func applicationWillTerminate(_ note: Notification) {
        AideLog.write("app: 종료")
        wake.stop()
        session?.shutdown()
    }

    /// pkill 등 SIGTERM 으로 끝날 때도 자식 CLI 를 정리한다
    private func handleSigterm() {
        signal(SIGTERM, SIG_IGN)
        let src = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        src.setEventHandler { NSApp.terminate(nil) }
        src.resume()
        sigterm = src
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        // 삼켜진 ObjC 예외도 남긴다 (예외가 SwiftUI 갱신 중에 빠져나가면 잠금이 풀리지 않아 앱이 멈춘다 — 12-13 ⌥ 멈춤)
        AideLogThrownExceptions(AideLog.url.deletingLastPathComponent().appendingPathComponent(AideLog.url.lastPathComponent.replacingOccurrences(of: "aide", with: "exceptions")).path)
        AideLog.write("app: 시작")
        handleSigterm()
        EditKeys.installMainMenu()
        TextAnchor.warmUp()   // 그림 "find" 용 글자 인식 미리 불러 두기   // ⌘C/⌘V/⌘X/⌘A/⌘Z 가 입력칸에서 되게
        AideSettings.migrateWakeWordDefault(existingUser: UserDefaults.standard.bool(forKey: "connectionTested")
                                            || UserDefaults.standard.bool(forKey: Onboarding.doneKey))
        let env0 = ProcessInfo.processInfo.environment
        let automated0 = env0["AIDE_ASK"] != nil || env0["AIDE_TEXTVIEW"] != nil || env0["AIDE_TYPE"] != nil
            || env0["AIDE_NOWAKE"] != nil || env0["AIDE_WAKE_AUDIO"] != nil || env0["AIDE_SHOW_ORB"] != nil
        // 처음이면 설정 도우미가 권한을 하나씩 안내한다 (시스템 창을 한꺼번에 띄우지 않는다)
        let onboarding = !automated0 && Onboarding.shouldShowAtLaunch()
        if !onboarding { Permissions.requestAll() }
        // Chrome 확장 통로: 열고, 이미 깐 확장은 새 파일로 갱신 (확장이 버전을 보고 스스로 다시 불러온다)
        ChromeHub.shared.start()
        ChromeHub.shared.onChange = { [weak self] in self?.menu?.refresh() }
        if ChromeExtensionInstaller.isInstalled { ChromeExtensionInstaller.writeFiles() }
        AgyMCPConfig.ensure()

        prepareRoom()
        session = SessionController(makeBackend: { BackendFactory.make(AideSettings.provider) },
                                    speaker: speaker, speakAnswers: { AideSettings.speakAnswers },
                                    saveSession: { [weak self] id in
                                        AideSettings.setSession(id, for: AideSettings.provider)
                                        self?.conversations.update { $0.setSession(id) }
                                    })
        session.routines = { Routines.load() }
        session.onActions = { req, acts, ans in ActionLog.append(ActionRecord(request: req, actions: acts, answer: ans)) }
        session.onUserTurn = { [weak self] t in self?.conversations.update { $0.append(role: .user, text: t) } }
        session.onAnswer = { [weak self] t in self?.conversations.update { $0.append(role: .assistant, text: t) } }
        session.onVoiceAnswer = { [weak self] a in self?.listenForReplyIfAsked(a) }
        session.onNewConversation = { [weak self] in
            self?.conversations.update { $0.newRoom(provider: AideSettings.provider) }
        }
        // 폰에서 쓰기: 짝지어 둔 폰이 있으면 중계 서버에 붙는다
        remote = RemoteBridge(session: session, conversations: { [weak self] in self?.conversations.store ?? ConversationStore() })
        ChromeHub.shared.onSendToPhone = { [weak self] path, caption in
            self?.remote.sendFile(path: path, caption: caption) ?? "폰 연결 기능이 꺼져 있어요."
        }
        if ProcessInfo.processInfo.environment["AIDE_REMOTE_PAIR"] != nil, remote.pairing == nil {
            let p = remote.repair()   // 개발용: 화면 없이 짝짓기 → QR 글을 로그에
            AideLog.write("remote: 개발용 짝짓기 (QR 은 stdout 에만)")
            print("AIDE_REMOTE_QR \(p.qr)"); fflush(stdout)
        }
        remote.start()
        RemoteBridgeBox.shared.bridge = remote
        AwakeKeeper.shared.applySaved()
        orb.isSpeaking = { [weak self] in self?.speaker.isSpeaking ?? false }
        orb.outputLevel = { [weak self] in self?.speaker.outputLevel ?? 0 }
        orb.pointer = { [weak self] in
            // 창이 만들어지기 전(첫 그리기)에도 불릴 수 있다
            guard let self, let bubble = self.bubble as BubblePanel?, let session = self.session as SessionController?,
                  bubble.isVisible, !session.textMode else { return nil }
            let f = bubble.frame, m = NSEvent.mouseLocation
            // 물방울은 창 위쪽 정사각형(로고 자리) 가운데에 있다
            let center = CGPoint(x: f.midX, y: f.maxY - 56)   // 여백 8 + 물방울 96 의 절반
            return CGVector(dx: m.x - center.x, dy: m.y - center.y)
        }
        var lastDrag: (CGSize, Date)?
        orb.onDragChanged = { [weak self] tr in
            guard let self else { return }
            if let (prev, at) = lastDrag {
                let dt = max(0.001, Date().timeIntervalSince(at))
                self.orb.dragVelocity = CGVector(dx: (tr.width - prev.width) / dt, dy: -(tr.height - prev.height) / dt)
            }
            lastDrag = (tr, Date())
            self.bubble.dragChanged(translation: tr)
        }
        orb.onDragEnded = { [weak self] in
            lastDrag = nil
            self?.bubble.dragEnded()
            // 놓으면 속도가 서서히 줄며 출렁이다 멈춘다
            func settle() {
                guard let self else { return }
                let v = self.orb.dragVelocity
                self.orb.dragVelocity = CGVector(dx: v.dx * 0.8, dy: v.dy * 0.8)
                if abs(v.dx) + abs(v.dy) > 20 { DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 / 60, execute: settle) }
                else { self.orb.dragVelocity = .zero }
            }
            settle()
        }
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
            relayout: { [weak self] in DispatchQueue.main.async { self?.bubble.layout() } },
            muteChanged: { [weak self] muted in
                AideSettings.speakAnswers = !muted
                if muted { self?.speaker.stop() }   // 읽던 것도 바로 멈춤
                AideLog.write("chat: 음소거 \(muted ? "켬" : "끔")")
            },
            minimize: { [weak self] in self?.minimizeTextMode() },
            resizeBegan: { [weak self] in self?.bubble.pinTopLeft() })
        bubble = BubblePanel(rootView: BubbleView(session: session, conversations: conversations, orb: orb, actions: actions))
        bubble.shouldStay = { [weak self] in self?.speaker.isSpeaking ?? false }
        bubble.onHidden = { [weak self] in
            AideLog.write("window: 창 숨김 (상태 \(String(describing: self?.session.phase)), 텍스트 창 \(self?.session.textMode ?? false))")
        }
        bubble.onLayout = { [weak self] in self?.drawing.repositionBoard() }
        drawing.bubbleFrame = { [weak self] in self?.bubble.isVisible == true ? self?.bubble.frame : nil }
        session.onDraw = { [weak self] cmd in
            AideLog.write("draw: \(cmd.target.rawValue) 도형 \(cmd.shapes.count)개\(cmd.clear ? " (지우고)" : "")")
            self?.drawing.apply(cmd)
            self?.bubble.show()   // 말풍선을 그림 위로
        }
        session.onClearDrawings = { [weak self] in self?.drawing.clearAll() }
        session.onTurnEnded = { AgentCursor.shared.hide() }
        connections.onFinished = { [weak self] p, s in
            switch s {
            case .ok(let sec): self?.notify(String(format: L("%@ 연결됨 (%.1f초)", "%@ connected (%.1fs)"), p.title, sec))
            case .failed(let m): self?.notify(L("\(p.title) 연결 실패: \(m)", "\(p.title) connection failed: \(m)"))
            default: break
            }
        }
        menu = MenuBarController(session: session, connections: connections, notify: { [weak self] in self?.notify($0) })
        menu.notifyVoiceChanged = { [weak self] in self?.speaker.warmUpIfLocal(); self?.speaker.warmAcks() }
        menu.onProviderPicked = { [weak self] p in self?.switchProvider(p) }
        menu.onSetupGuide = { [weak self] in self?.showSetupGuide() }
        menu.onOpenMain = { [weak self] s in self?.openMain(s) }
        menu.onHideIcon = { [weak self] in
            self?.setMenuBarIcon(false)
            self?.openMain(.settings)   // 다시 켜는 곳을 바로 보여 준다
        }
        menu.onRunRoutine = { [weak self] r in self?.runFromMenu(Routines.prompt(for: r), shownAs: r.name) }
        menu.onUndo = { [weak self] rec in
            self?.runFromMenu(ActionLog.undoPrompt(rec), shownAs: L("되돌리기: \(rec.request)", "Undo: \(rec.request)"))
        }
        startScheduleTimer()
        menu.onWakeWordToggled = { [weak self] on in
            if on { self?.wake.start() } else { self?.wake.stop() }
        }

        wake.onTriggered = { [weak self] initial in self?.wakeTriggered(initial: initial) }
        wake.onPartialQuestion = { [weak self] q in self?.session.partialTranscript(q) }
        wake.onSubmit = { [weak self] q in self?.wakeSubmitted(q) }
        wake.onCancelled = { [weak self] in self?.wakeCancelled() }
        wake.onLevel = { [weak self] l in self?.orb.setLevel(l) }
        wake.shouldMute = { [weak self] in
            guard let self else { return true }
            return self.speaker.isSpeaking || self.session.isBusy
        }

        session.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in
                Updater.shared.noteActivity()   // 쓰는 중에는 업데이트로 다시 켜지 않는다
                DispatchQueue.main.async { self?.refreshBubble() }
            }
            .store(in: &bag)

        speech.onPartial = { [weak self] text in self?.session.partialTranscript(text) }
        hotkey.onHoldBegan = { [weak self] in self?.holdBegan() }
        hotkey.onHoldEnded = { [weak self] in self?.holdEnded() }
        hotkey.onLatched = { [weak self] in self?.holdBegan(latched: true) }
        hotkey.onHoldCancelled = { [weak self] in
            self?.speech.cancel()
            self?.session.cancelListening()
            self?.wake.resume()
        }
        hotkey.onEscape = { [weak self] in self?.escape() }
        // ⌥⌘: 누르는 순간 창을 띄우고, 떼면 키보드를 주고, 다른 키와 섞이면(다른 앱 단축키) 바로 닫는다
        hotkey.onComboPressed = { [weak self] in self?.comboPressed() }
        hotkey.onComboReleased = { [weak self] in
            guard let self, !self.comboClosedWindow, self.session.textMode else { self?.comboClosedWindow = false; return }
            self.bubble.beginTyping()
        }
        hotkey.onComboCancelled = { [weak self] in self?.comboCancelled() }
        hotkey.start()

        let env = ProcessInfo.processInfo.environment
        let automatedTest = env["AIDE_ASK"] != nil || env["AIDE_TEXTVIEW"] != nil
            || env["AIDE_TYPE"] != nil || env["AIDE_NOWAKE"] != nil || env["AIDE_WAKE_AUDIO"] != nil
        if AideSettings.wakeWordEnabled && !automatedTest {
            wake.start()
            // 처음 실행 시 권한 허용 창에 답한 뒤 자동으로 켜지도록 재시도
            for delay in [3.0, 8.0] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                    guard let self, AideSettings.wakeWordEnabled, !self.wake.isRunning else { return }
                    self.wake.start()
                }
            }
        }

        session.warmUp()
        speaker.warmUpIfLocal()
        speaker.warmAcks()
        if onboarding {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.showSetupGuide() }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.firstRunChecks() }
        }
        if !onboarding, Permissions.missingNotice != nil {
            // 권한 요청 창에 답할 시간을 준 뒤에도 빠져 있으면 알린다
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
                guard let self, let n = Permissions.missingNotice else { return }
                self.session.showError(n); self.bubble.show()
            }
        }
        if !automated0 || Updater.testMode {
            let up = Updater.shared
            up.notify = { [weak self] in self?.notify($0) }
            up.onChange = { [weak self] in self?.menu?.refresh() }
            up.canRestartNow = { [weak self] in
                guard let self else { return false }
                return !self.session.isBusy && !self.speaker.isSpeaking && !self.bubble.isVisible
                    && !self.session.textMode && !Onboarding.isShowing && self.session.phase != .listening
            }
            up.start()
        }
        debugAskIfRequested()
    }

    /// 개발용: AIDE_ASK="질문" 으로 실행하면 말한 것처럼 흘려보내고, 상태를 로그로 남긴다
    private func debugAskIfRequested() {
        // 개발용: 대기 상태 물방울만 띄워서 CPU·겉모습 확인 (포커스 안 가져감)
        if ProcessInfo.processInfo.environment["AIDE_SHOW_ORB"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self else { return }
                self.orbPinned = true
                self.bubble.windowShadow = false
                self.bubble.show()
            }
        }
        // 개발용: 메인 창을 포커스 없이 화면 밖에 연다 (AIDE_OPEN_MAIN=settings 등)
        if let sec = ProcessInfo.processInfo.environment["AIDE_OPEN_MAIN"] {
            MainWindow.quiet = true
            openMain(MainSection(rawValue: sec) ?? .settings)
        }
        if let d = ProcessInfo.processInfo.environment["AIDE_CLOSE_MAIN"].flatMap(Double.init) {
            DispatchQueue.main.asyncAfter(deadline: .now() + d) { MainWindow.closeForDebug(); AideLog.write("debug: 메인 창 닫음") }
        }
        // 개발용: ⌥ 를 누른 것처럼 말풍선 띄우기 (AIDE_HOLD=초 뒤, 1초 뒤 떼기)
        if let d = ProcessInfo.processInfo.environment["AIDE_HOLD"].flatMap(Double.init) {
          let reps = Int(ProcessInfo.processInfo.environment["AIDE_HOLD_REPEAT"] ?? "1") ?? 1
          for k in 0..<reps {
            DispatchQueue.main.asyncAfter(deadline: .now() + d + Double(k) * 3.2) { [weak self] in
                AideLog.write("debug: AIDE_HOLD 말풍선 띄우기")
                self?.holdBegan()
                AideLog.write("debug: AIDE_HOLD 말풍선 뜸")
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self?.holdEnded(); AideLog.write("debug: AIDE_HOLD 뗌") }
            }
          }
        }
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
        if let audioPath = ProcessInfo.processInfo.environment["AIDE_WAKE_AUDIO"] {
            let dryRun = ProcessInfo.processInfo.environment["AIDE_WAKE_DRYRUN"] != nil
            wake.logTranscripts = true
            let origTriggered = wake.onTriggered
            let origSubmitted = wake.onSubmit
            let origCancelled = wake.onCancelled
            wake.onTriggered = { initial in
                NSLog("AIDE wake-triggered initial=%@", initial)
                if !dryRun { origTriggered?(initial) }
            }
            wake.onSubmit = { q in
                NSLog("AIDE wake-submitted question=%@", q)
                if !dryRun { origSubmitted?(q) }
            }
            wake.onCancelled = {
                NSLog("AIDE wake-cancelled")
                if !dryRun { origCancelled?() }
            }
            let delay = Double(ProcessInfo.processInfo.environment["AIDE_DELAY"] ?? "0.5") ?? 0.5
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.wake.testWithAudioFile(URL(fileURLWithPath: audioPath))
            }
            return
        }
        guard let q = ProcessInfo.processInfo.environment["AIDE_ASK"] else { return }
        session.$phase.sink { [weak self] p in NSLog("AIDE phase=\(p) answer=\(self?.session.answerText ?? "")") }.store(in: &bag)
        session.$answerText.map { !$0.isEmpty }.removeDuplicates().filter { $0 }.sink { _ in NSLog("AIDE first-text") }.store(in: &bag)
        let env = ProcessInfo.processInfo.environment
        let delay = Double(env["AIDE_DELAY"] ?? "1") ?? 1
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            self.session.listeningStarted(); self.bubble.show(); self.speaker.prepare()
            let tg = Self.frontTarget()
            let (app, title) = (tg.app, tg.title)
            NSLog("AIDE target pid=\(tg.pid ?? -1) window=\(tg.windowId ?? -1)")
            let useSnap = env["AIDE_NOSHOT"] == nil
            if useSnap { self.grab.start(pid: tg.pid, windowId: tg.windowId) }
            self.grab.take(wait: useSnap ? 0.5 : 0) { snap, sel in
                NSLog("AIDE sent snap=\(snap != nil) selection=\(sel?.lines.joined(separator: " | ") ?? "-")")
                self.session.finalTranscript(q, frontApp: app, windowTitle: title, pid: tg.pid, windowId: tg.windowId, windowSnapshot: snap,
                                             selection: sel)
                if self.session.isBusy, AideSettings.speakAnswers { self.speaker.acknowledge(Ack.phrase(0)) }
            }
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

    // MARK: 예약 (aide_schedule 이 schedules.json 에 쓴 것)

    private var scheduleTimer: Timer?

    private func startScheduleTimer() {
        let t = Timer(timeInterval: 10, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkSchedules() }
        }
        RunLoop.main.add(t, forMode: .common)
        scheduleTimer = t
    }

    /// 때가 된 예약: 알림은 띄우고 읽어 주고, 작업은 AI 에 보낸다. 사용자가 뭔가 하는 중이면 다음 확인으로 미룬다.
    private func checkSchedules() {
        let list = Schedules.load()
        guard list.contains(where: { $0.at <= Date() }) else { return }
        let busy = session.isBusy || session.phase == .listening || speaker.isSpeaking || Onboarding.isShowing
            || (session.textMode && bubble.isKeyWindow)
        if busy { return }
        let due = Schedules.due(list, now: Date())
        guard due.changed else { return }
        try? Schedules.save(due.remaining)
        MainWindow.refresh()
        guard let first = due.fire.first else { return }
        let late = due.late.contains(first.id)
        AideLog.write("schedule: \(first.kind.rawValue) [\(first.id)] \(first.text)\(late ? " (늦음)" : "")")
        // 한 번에 하나만 (나머지 알림은 함께 보여 준다)
        let rest = due.fire.dropFirst()
        NSSound(named: "Glass")?.play()
        switch first.kind {
        case .remind:
            var msg = "⏰ " + first.text + (late ? L(" (늦은 알림)", " (late)") : "")
            for r in rest where r.kind == .remind { msg += "\n⏰ " + r.text }
            session.showMessage(msg)
            bubble.show()
            if AideSettings.speakAnswers { speaker.prepare(); speaker.speak(first.text) }
        case .task:
            let tg = Self.frontTarget()
            session.runInstruction(L("[예약된 작업 — 지금 할 시간] ", "[Scheduled job — it's time] ") + first.text,
                                   shownAs: "⏰ " + first.text, frontApp: tg.app, windowTitle: tg.title, pid: tg.pid, windowId: tg.windowId)
            speaker.prepare()
            bubble.show()
        }
        // 같이 때가 된 작업은 다음 확인 때 하도록 되돌려 둔다
        let laterTasks = rest.filter { $0.kind == .task || first.kind == .task }
        if !laterTasks.isEmpty {
            var l = Schedules.load()
            for var t in laterTasks { t.at = Date(); t.repeats = .none; t.id = Schedules.newId(); l.append(t) }
            try? Schedules.save(l.sorted { $0.at < $1.at })
        }
    }

    /// 메뉴에서 루틴 실행·되돌리기
    private func runFromMenu(_ prompt: String, shownAs: String) {
        let tg = Self.frontTarget()
        speaker.prepare()
        session.runInstruction(prompt, shownAs: shownAs, frontApp: tg.app, windowTitle: tg.title, pid: tg.pid, windowId: tg.windowId)
        bubble.show()
    }

    // MARK: 텍스트 모드 (⌥⌘)
    private var typingContext: (target: FrontTarget, previous: NSRunningApplication?) = (FrontTarget(), nil)

    /// 이번 ⌥⌘ 로 창을 새로 열었는지 (섞였을 때 되돌릴지)
    private var comboOpenedWindow = false

    /// 이번 ⌥⌘ 가 열린 창을 닫은 경우 (손을 떼도 키보드를 주지 않는다)
    private var comboClosedWindow = false

    private func comboPressed() {
        if session.textMode {
            // 열려 있으면 한 번 더 눌러 닫는다
            AideLog.write("window: ⌥⌘ 로 텍스트 창 닫기")
            comboClosedWindow = true
            comboOpenedWindow = false
            closeTextMode()
            return
        }
        comboClosedWindow = false
        comboOpenedWindow = true
        startTyping(takeFocus: false)   // 키보드는 손을 뗄 때 준다 — 그 전에 다른 단축키 키가 Aide 로 오지 않게
    }

    private func comboCancelled() {
        guard comboOpenedWindow else { return }
        comboOpenedWindow = false
        AideLog.write("window: ⌥⌘ 에 다른 키가 섞여 창 닫음 (다른 앱 단축키)")
        session.closeTextMode()
        finishTypingFocus()
        bubble.resetPosition()
    }

    private func startTyping(takeFocus: Bool = true) {
        holdToken += 1
        wake.cancelCapture()
        speech.cancel()
        typingContext = (Self.frontTarget(), NSWorkspace.shared.frontmostApplication)
        grab.start(pid: typingContext.target.pid, windowId: typingContext.target.windowId)
        NSSound(named: "Tink")?.play()
        speaker.prepare()
        session.startTyping()
        if takeFocus { bubble.beginTyping() } else { bubble.show() }
    }

    private func submitTyped(_ text: String) {
        // 텍스트 모드 창은 열어 둔 채로 이어서 입력할 수 있게 포커스를 유지한다
        let t = typingContext.target
        grab.take { [weak self] snap, sel in
            self?.session.submitTyped(text, frontApp: t.app, windowTitle: t.title, pid: t.pid, windowId: t.windowId, windowSnapshot: snap,
                                      selection: sel)
            // 이어서 묻는 질문은 그때 창 스냅샷을 다시 읽어 둔다
            self?.grab.start(pid: t.pid, windowId: t.windowId)
        }
    }

    private func finishTypingFocus() {
        guard bubble.isTyping else { return }
        bubble.endTyping()
        typingContext.previous?.activate()   // 원래 쓰던 앱으로 키보드를 돌려준다
    }

    /// 텍스트 창 → 물방울(음성 모드)로 줄이기. 물방울은 누를 때까지 떠 있고, 누르면 대화 창이 다시 열린다. Esc 로 치움.
    private var orbPinned = false
    private func minimizeTextMode() {
        AideLog.write("window: 텍스트 창 → 물방울로 줄임")
        orbPinned = true
        session.minimizeTextMode()
        finishTypingFocus()
        refreshBubble()
    }

    private func closeTextMode() {
        orbPinned = false
        AideLog.write("window: 텍스트 창 닫기 (✕ 또는 Esc)")
        session.closeTextMode()
        finishTypingFocus()
        bubble.resetPosition()   // 다음엔 기본 자리(아래 가운데)로
    }

    private func escape() {
        replyToken += 1   // 읽는 중 Esc → 되물음에 바로 듣기도 취소
        AgentCursor.shared.hide()
        if hotkey.isLatched {
            grab.cancel()
            session.cancelListening()
            releaseLatchIfStopped()
            return
        }
        if wake.isCapturing {
            wake.cancelCapture()
            session.cancelListening()
            return
        }
        if session.isBusy { session.escapePressed(); return }
        if orbPinned, !session.textMode { orbPinned = false; bubble.hide(after: nil); return }
        // 텍스트 모드 창은 그 창에 키보드가 있을 때만 Esc 로 닫는다 (다른 앱에서 누른 Esc 로 닫히지 않게)
        if session.textMode, bubble.isKeyWindow { closeTextMode(); return }
        if drawing.hasDrawings { drawing.clearAll(); return }
        session.escapePressed()
    }

    // MARK: 음성 호출어 ("하이 에이드")

    private func wakeTriggered(initial: String) {
        holdTarget = Self.frontTarget()
        grab.start(pid: holdTarget.pid, windowId: holdTarget.windowId)
        AideLog.write("wake: 호출어 감지 (초기 질문 \"\(initial)\")")
        holdToken += 1
        if !session.textMode { finishTypingFocus() }
        NSSound(named: "Tink")?.play()
        session.listeningStarted()
        if !initial.isEmpty { session.partialTranscript(initial) }
        speaker.prepare()
        bubble.show()
    }

    private func wakeSubmitted(_ text: String) {
        let target = holdTarget
        wake.setMuted(true)
        AideLog.write("wake: 질문 전송 \"\(text)\"")
        grab.take { [weak self] snap, sel in
            guard let self else { return }
            self.session.finalTranscript(text, frontApp: target.app, windowTitle: target.title,
                                         pid: target.pid, windowId: target.windowId, windowSnapshot: snap, selection: sel)
            if self.session.isBusy, AideSettings.speakAnswers {
                self.speaker.acknowledge(Ack.phrase(self.ackCount)); self.ackCount += 1
            }
        }
    }

    private func wakeCancelled() {
        AideLog.write("wake: 말 없음 → 조용히 닫기")
        session.cancelListening()
    }

    // MARK: 되물음 → ⌥ 없이 바로 대답 듣기

    private var replyToken = 0

    /// 말로 물은 답이 물음표로 끝나면, 다 읽은 뒤 마이크를 바로 연다 (말 끝나고 1.4초 뒤 전송, 6초 동안 말 없으면 닫힘)
    private func listenForReplyIfAsked(_ answer: String) {
        guard FollowUp.asksBack(answer) else { return }
        replyToken += 1
        let token = replyToken, hold = holdToken, started = Date()
        func stillValid() -> Bool {
            token == replyToken && hold == holdToken && session.phase == .answered && !session.textMode && !session.isBusy
        }
        func check() {
            guard stillValid() else { return }
            if speaker.isSpeaking {   // 다 읽을 때까지 기다린다 (자기 목소리를 듣지 않게)
                if Date().timeIntervalSince(started) < 180 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { check() }
                }
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                guard let self, stillValid() else { return }
                self.startReplyListening()
            }
        }
        check()
    }

    private func startReplyListening() {
        guard Permissions.microphone, Permissions.speech else { return }
        let target = Self.frontTarget()
        guard wake.listenForReply() else { return }
        holdTarget = target
        grab.start(pid: target.pid, windowId: target.windowId)
        holdToken += 1
        AideLog.write("reply: 되물음 → ⌥ 없이 대답 듣기")
        NSSound(named: "Tink")?.play()
        session.listeningStarted()
        speaker.prepare()
        bubble.show()
    }

    // MARK: 음성 (⌥ 길게)
    /// 떼고 나서 말끝이 잘리지 않게 조금 더 듣는다
    private static let releaseTail: TimeInterval = Ack.releaseTail
    private var holdToken = 0

    /// 짧게 눌러 듣기 시작했는데 이만큼 말이 없으면 실수로 보고 닫는다 (마이크가 계속 켜져 있지 않게)
    private static let latchSilence: TimeInterval = 15
    private var latchedListening = false

    private func holdBegan(latched: Bool = false) {
        latchedListening = latched
        holdTarget = Self.frontTarget()
        grab.start(pid: holdTarget.pid, windowId: holdTarget.windowId)   // 말하는 동안 화면을 미리 찍는다
        AideLog.write("hotkey: \(AideSettings.holdKey.label) \(latched ? "짧게 누름 → 계속 듣기" : "길게 누름") (마이크 권한 \(Permissions.microphone), 음성 인식 권한 \(Permissions.speech))")
        holdToken += 1
        wake.suspend()
        if !session.textMode { finishTypingFocus() }
        NSSound(named: "Tink")?.play()
        if !Permissions.microphone || !Permissions.speech, let notice = Permissions.missingNotice {
            session.showError(notice); bubble.show(); wake.resume(); return
        }
        session.listeningStarted(handsFree: latched)
        if latched {
            let token = holdToken
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.latchSilence) { [weak self] in
                guard let self, token == self.holdToken, self.hotkey.isLatched, self.session.userText.isEmpty else { return }
                AideLog.write("hotkey: 계속 듣기 — 말이 없어 닫음")
                self.grab.cancel()
                self.session.cancelListening()
            }
        }
        speaker.prepare()
        do { try speech.start() } catch {
            session.showError(error.localizedDescription)
            wake.resume()
        }
        bubble.show()
    }

    /// 계속 듣는 중에 다른 일(Esc·대화 창·폰 질문·오류)로 듣기가 끝났으면 마이크도 놓는다
    private func releaseLatchIfStopped() {
        guard hotkey.isLatched, session.phase != .listening else { return }
        AideLog.write("hotkey: 계속 듣기 멈춤")
        hotkey.unlatch()
        speech.cancel()
        wake.resume()
    }

    private func holdEnded() {
        // 오래 들었으면 그사이 창이 바뀌었을 수 있다 → 지금 화면으로 다시 읽는다 (말끝을 기다리는 동안 끝난다)
        if latchedListening, session.phase == .listening {
            holdTarget = Self.frontTarget()
            grab.start(pid: holdTarget.pid, windowId: holdTarget.windowId)
        }
        guard session.phase == .listening else { wake.resume(); return }   // 권한 오류 등으로 안 듣고 있었으면 그대로 둔다
        let target = holdTarget
        let token = holdToken
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.releaseTail) { [weak self] in
            guard let self, token == self.holdToken, self.session.phase == .listening else { self?.wake.resume(); return }
            self.speech.finish { [weak self] text in
                guard let self else { return }
                self.wake.resume()
                if AccidentalHold.isAccidental(transcript: text, peak: self.speech.lastPeak, buffers: self.speech.lastBuffers) {
                    AideLog.write("hotkey: 말 없이 뗌 → 실수로 본 것, 조용히 닫기")
                    self.grab.cancel()
                    self.session.cancelListening()
                    return
                }
                self.grab.take { snap, sel in
                    self.session.finalTranscript(text, frontApp: target.app, windowTitle: target.title,
                                                 pid: target.pid, windowId: target.windowId, windowSnapshot: snap, selection: sel)
                    // 보냈으면 바로 짧게 대답 (미리 만들어 둔 음성)
                    if self.session.isBusy, AideSettings.speakAnswers {
                        self.speaker.acknowledge(Ack.phrase(self.ackCount)); self.ackCount += 1
                    }
                }
            }
        }
    }

    private func refreshBubble() {
        releaseLatchIfStopped()
        menu.refresh()
        // 폰에서 온 턴은 맥에 말풍선·물방울을 띄우지 않는다 (에이전트 커서는 그대로)
        if session.silentTurn, !session.textMode {
            if bubble.isVisible { bubble.hide(after: nil) }
            return
        }
        // 메인 창에서 글로 묻는 중이면 아래 말풍선은 띄우지 않는다 (같은 답이 두 군데 보이지 않게)
        if MainWindow.isKey, !session.textMode, !session.isNotice, session.phase != .listening {
            if bubble.isVisible { bubble.hide(after: nil) }
            return
        }
        if bubble.windowShadow != session.textMode { bubble.windowShadow = session.textMode }
        if !session.textMode { finishTypingFocus() }
        // 음성으로 대화가 잘 끝났으면 물방울을 계속 띄워 둔다 (끄려면 물방울 눌러 대화 창 → ✕). 알림(⏰)은 예전처럼 잠시 뒤 사라짐.
        if session.phase == .answered, !session.textMode, !session.isNotice, !session.answerText.isEmpty, !orbPinned {
            orbPinned = true
            AideLog.write("window: 음성 대화 끝 → 물방울 계속 띄움")
        }
        // 물방울로 줄여 둔 동안은 계속 떠 있다 (누르면 대화 창, Esc 로 치움)
        if orbPinned, !session.textMode {
            switch session.phase {
            case .hidden, .answered, .error: bubble.show(); return
            default: break
            }
        }
        switch session.phase {
        case .hidden:
            if session.textMode { bubble.show() } else { bubble.hide(after: nil) }   // 텍스트 창은 ✕ 로만 닫힌다
        case .listening, .typing, .thinking, .looking, .working: bubble.show()
        case .answered: bubble.show(); if !session.textMode { bubble.hide(after: ReadingTime.seconds(for: session.answerText)) }   // 텍스트 모드는 ✕ 로만 닫힘
        case .error: bubble.show(); if !session.textMode { bubble.hide(after: 5) }
        }
    }

    /// 맨 앞 앱 이름과 창 제목 (AX, 실패하면 nil)
    /// 질문할 때의 맨 앞 앱·창 (AI 가 작업 내내 이 창만 쓰게 넘긴다)
    struct FrontTarget {
        var app: String?, title: String?, pid: Int32?, windowId: Int?
    }

    static func frontTarget() -> FrontTarget {
        let (app, title) = frontWindow()
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return FrontTarget(app: app, title: title) }
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let mine = list.filter {
            ($0[kCGWindowOwnerPID as String] as? Int32) == pid && ($0[kCGWindowLayer as String] as? Int) == 0
        }
        func bounds(_ w: [String: Any]) -> CGRect {
            CGRect(dictionaryRepresentation: (w[kCGWindowBounds as String] as! CFDictionary)) ?? .zero
        }
        // 1) 키보드 초점이 있는 창(AX)과 위치·크기가 같은 창  2) 없으면 가장 큰 창 (숨은 작은 창 제외)
        var chosen: [String: Any]?
        if let f = focusedWindowFrame(pid) {
            chosen = mine.first { let b = bounds($0); return abs(b.minX - f.minX) < 3 && abs(b.minY - f.minY) < 3 && abs(b.width - f.width) < 3 && abs(b.height - f.height) < 3 }
        }
        if chosen == nil {
            chosen = mine.filter { bounds($0).height > 100 && bounds($0).width > 100 }
                .max { bounds($0).width * bounds($0).height < bounds($1).width * bounds($1).height }
        }
        return FrontTarget(app: app, title: title, pid: pid, windowId: chosen?[kCGWindowNumber as String] as? Int)
    }

    /// 앱의 키보드 초점 창 위치·크기 (화면 왼쪽 위 기준, CGWindow 와 같은 좌표)
    static func focusedWindowFrame(_ pid: Int32) -> CGRect? {
        let ax = AXUIElementCreateApplication(pid)
        var win: CFTypeRef?
        guard AXUIElementCopyAttributeValue(ax, kAXFocusedWindowAttribute as CFString, &win) == .success, let win else { return nil }
        var posV: CFTypeRef?, sizeV: CFTypeRef?
        guard AXUIElementCopyAttributeValue(win as! AXUIElement, kAXPositionAttribute as CFString, &posV) == .success,
              AXUIElementCopyAttributeValue(win as! AXUIElement, kAXSizeAttribute as CFString, &sizeV) == .success else { return nil }
        var pos = CGPoint.zero, size = CGSize.zero
        AXValueGetValue(posV as! AXValue, .cgPoint, &pos)
        AXValueGetValue(sizeV as! AXValue, .cgSize, &size)
        return CGRect(origin: pos, size: size)
    }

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
