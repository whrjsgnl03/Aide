import AppKit
import AideCore

@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let session: SessionController

    private let preview = SystemSpeaker()
    private let connections: Connections
    private let notify: (String) -> Void
    var notifyVoiceChanged: (() -> Void)?
    var onWakeWordToggled: ((Bool) -> Void)?
    var onRunRoutine: ((Routine) -> Void)?
    var onOpenMain: ((MainSection?) -> Void)?
    var onHideIcon: (() -> Void)?

    /// 메뉴바 아이콘 보이기/숨기기 (설정 따라)
    func applyIconVisibility() { item.isVisible = AideSettings.showMenuBarIcon }
    var onUndo: ((ActionRecord) -> Void)?

    init(session: SessionController, connections: Connections, notify: @escaping (String) -> Void) {
        self.session = session
        self.connections = connections
        self.notify = notify
        super.init()
        let menu = NSMenu()
        menu.autoenablesItems = false   // 연결 안 된 AI 를 회색으로
        menu.delegate = self
        item.menu = menu
        refresh()
        applyIconVisibility()
    }

    /// 메뉴바 아이콘 (A + 음파, 흑백 템플릿 — 다크/라이트 모드에 맞춰 색이 바뀐다)
    private static let menuIcon: NSImage? = {
        guard let img = Bundle.main.image(forResource: "MenuIcon") else { return nil }
        img.isTemplate = true
        img.size = NSSize(width: 18, height: 18)
        return img
    }()

    func refresh() {
        let failing: Bool = { if case .error = session.phase { return true }; return false }()
        if failing {
            item.button?.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: L("Aide 오류", "Aide error"))
        } else if let icon = Self.menuIcon {
            item.button?.image = icon
        } else {
            item.button?.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "Aide")
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let current = AideSettings.provider
        let open = add(menu, L("Aide 열기…", "Open Aide…"), #selector(openMain))
        open.keyEquivalent = "o"
        add(menu, L("설정…", "Settings…"), #selector(openSettings)).keyEquivalent = ","
        menu.addItem(.separator())

        menu.addItem(header("AI"))
        for p in Provider.allCases {
            let found = Connections.path(p) != nil
            let i = add(menu, p.title + (found ? statusSuffix(p) : L("  (설치 안 됨)", "  (not installed)")), #selector(pickProvider(_:)))
            i.representedObject = p.rawValue
            i.state = p == current ? .on : .off
            i.isEnabled = found
        }
        menu.addItem(.separator())
        let currentModel = AideSettings.model(for: current)
        if !current.models.isEmpty {
            menu.addItem(header(L("모델", "Model")))
            for m in current.models {
                let i = add(menu, Provider.modelLabel(m), #selector(pickModel(_:)))
                i.representedObject = m
                i.state = currentModel == m ? .on : .off
            }
        }
        menu.addItem(header(L("생각 수준 (effort)", "Thinking level (effort)")))
        let currentEffort = AideSettings.effort(for: current)
        for e in current.efforts(for: currentModel) {
            let label = e == "low" ? L("low (빠름)", "low (fast)") : e
            let i = add(menu, label, #selector(pickEffort(_:)))
            i.representedObject = e
            i.state = currentEffort == e ? .on : .off
        }
        menu.addItem(header(L("도구", "Tools")))
        let full = add(menu, L("전부 쓰기 (스킬·브라우저·웹 검색·셸·화면)", "Everything (skills, browser, web search, shell, screen)"), #selector(pickToolMode(_:)))
        full.representedObject = true
        full.state = AideSettings.fullTools ? .on : .off
        let fast = add(menu, L("빠르게 (화면 조작만)", "Fast (screen control only)"), #selector(pickToolMode(_:)))
        fast.representedObject = false
        fast.state = AideSettings.fullTools ? .off : .on
        menu.addItem(.separator())
        let wake = add(menu, L("\"하이 에이드\" 자동 호출", "\"Hey Aide\" wake word"), #selector(toggleWakeWord))
        wake.state = AideSettings.wakeWordEnabled ? .on : .off
        let speak = add(menu, L("답 읽어 주기", "Read answers aloud"), #selector(toggleSpeak))
        speak.state = AideSettings.speakAnswers ? .on : .off
        let voiceItem = NSMenuItem(title: L("목소리", "Voice"), action: nil, keyEquivalent: "")
        let voices = NSMenu()
        voices.autoenablesItems = false   // 키 없을 때 OpenAI 항목을 끄기 위해
        let installed = SystemSpeaker.installed
        let saved = SystemSpeaker.savedChoice
        let usingRemote: Bool = { if case .apple? = saved { return false }; return saved != nil }()
        voices.addItem(header(L("맥 목소리 (무료·즉시)", "Mac voices (free, instant)")))
        let currentApple = SystemSpeaker.appleVoice?.identifier
        for v in VoicePicker.choices(installed) {
            let i = add(voices, v.label, #selector(pickVoice(_:)))
            i.representedObject = v.identifier
            i.state = !usingRemote && v.identifier == currentApple ? .on : .off
        }
        voices.addItem(.separator())
        let hasKey = SystemSpeaker.openAIConfig != nil
        // MonoRouter(~/.monorouter.env)는 그 설정이 있는 맥에서만 이름을 보인다
        let viaRouter = Keychain.read(.openAI) == nil && MonoRouterEnv.load() != nil
        voices.addItem(header(L("OpenAI 음성 · \(viaRouter ? "MonoRouter" : "내 키") (API 요금·약 2~3초)", "OpenAI voices · \(viaRouter ? "MonoRouter" : "my key") (API cost, ~2–3s)")))
        for name in OpenAITTS.voices {
            let choice = VoiceChoice.openAI(voice: name)
            let i = add(voices, "OpenAI · \(name)", #selector(pickVoice(_:)))
            i.representedObject = choice.id
            i.state = saved == choice ? .on : .off
            i.isEnabled = hasKey
        }
        if !hasKey { voices.addItem(header(L("OpenAI 키가 없어요 — 아래 음성 API 키에서 넣어 주세요", "No OpenAI key — add one under Voice API Keys below"))) }
        voices.addItem(.separator())
        let hasGemini = Keychain.geminiKey != nil
        voices.addItem(header(L("Gemini 음성 · 내 키 (API 요금·약 0.6초)", "Gemini voices · my key (API cost, ~0.6s)")))
        for name in GeminiTTS.voices {
            let choice = VoiceChoice.gemini(voice: name)
            let i = add(voices, "Gemini · \(name)", #selector(pickVoice(_:)))
            i.representedObject = choice.id
            i.state = saved == choice ? .on : .off
            i.isEnabled = hasGemini
        }
        if !hasGemini { voices.addItem(header(L("Gemini 키가 없어요 — 아래 음성 API 키에서 넣어 주세요", "No Gemini key — add one under Voice API Keys below"))) }
        let gm = NSMenuItem(title: L("Gemini 음성 모델", "Gemini voice model"), action: nil, keyEquivalent: "")
        let gmMenu = NSMenu()
        for m in GeminiTTS.models {
            let i = add(gmMenu, Provider.modelLabel(m), #selector(pickGeminiTTSModel(_:)))
            i.representedObject = m
            i.state = GeminiTTS.model == m ? .on : .off
        }
        gm.submenu = gmMenu
        gm.isEnabled = hasGemini
        voices.addItem(gm)
        voices.addItem(.separator())
        voices.addItem(header(L("로컬 음성 · Supertonic 3 (앱에 내장·무료·오프라인)", "Local voices · Supertonic 3 (built in, free, offline)")))
        if LocalTTS.isInstalled {
            for name in LocalTTS.voices {
                let choice = VoiceChoice.local(voice: name)
                let label = L("로컬 · ", "Local · ") + (name.hasPrefix("F") ? L("여성 ", "Female ") : L("남성 ", "Male ")) + name.dropFirst()
                let i = add(voices, label, #selector(pickVoice(_:)))
                i.representedObject = choice.id
                i.state = saved == choice ? .on : .off
            }
        } else {
            voices.addItem(header(L("이 빌드에는 로컬 음성이 없어요 (scripts/fetch-supertonic.sh)", "This build has no local voices (scripts/fetch-supertonic.sh)")))
        }
        voices.addItem(.separator())
        let keys = NSMenuItem(title: L("음성 API 키", "Voice API Keys"), action: nil, keyEquivalent: "")
        let keysMenu = NSMenu()
        for kind in VoiceKeys.Kind.allCases {
            let has = Keychain.read(kind) != nil
            let i = add(keysMenu, L("\(kind.title) 키 \(has ? "바꾸기… ✓ 저장됨" : "넣기…")", "\(kind.title) key \(has ? "change… ✓ saved" : "add…")"), #selector(enterKey(_:)))
            i.representedObject = kind.rawValue
        }
        keys.submenu = keysMenu
        voices.addItem(keys)
        add(voices, (VoicePicker.needsDownload(installed) ? "⚠︎ " : "") + L("더 좋은 목소리 받기…", "Get better voices…"), #selector(downloadVoices))
        voiceItem.submenu = voices
        menu.addItem(voiceItem)
        let langItem = NSMenuItem(title: "언어 · Language: " + AppLanguage.current.title, action: nil, keyEquivalent: "")
        let langs = NSMenu()
        let sys = add(langs, L("맥 설정 따르기", "Same as Mac") + " (\(AppLanguage.system().title))", #selector(pickLanguage(_:)))
        sys.representedObject = ""
        sys.state = AppLanguage.chosen == nil ? .on : .off
        for l in AppLanguage.allCases {
            let i = add(langs, l.title, #selector(pickLanguage(_:)))
            i.representedObject = l.rawValue
            i.state = AppLanguage.chosen == l ? .on : .off
        }
        langItem.submenu = langs
        menu.addItem(langItem)
        add(menu, L("새 대화", "New Conversation"), #selector(newConversation))
        addRoutineMenus(menu)

        menu.addItem(.separator())
        let conn = NSMenuItem(title: L("AI 연결", "AI Connection") + (Connections.cuaDriverPath == nil ? L("  ⚠︎ cua-driver 필요", "  ⚠︎ cua-driver needed") : ""), action: nil, keyEquivalent: "")
        conn.submenu = connectionMenu()
        menu.addItem(conn)
        let chromeOn = ChromeHub.shared.extensionConnected
        let chrome = NSMenuItem(title: L("Chrome 확장", "Chrome Extension") + (chromeOn ? L("  ✓ 연결됨", "  ✓ connected") : ChromeExtensionInstaller.isInstalled ? L("  · 연결 안 됨", "  · not connected") : L("  · 설치 안 됨", "  · not installed")),
                                action: nil, keyEquivalent: "")
        let cm = NSMenu()
        let note = NSMenuItem(title: chromeOn ? L("AI 가 Chrome 페이지를 마우스 없이 바로 읽고 눌러요", "The AI reads and clicks Chrome pages directly, without the mouse")
                                              : L("설치하면 AI 가 Chrome 페이지를 훨씬 빨리 다뤄요", "Install it so the AI handles Chrome pages much faster"), action: nil, keyEquivalent: "")
        note.isEnabled = false
        cm.addItem(note)
        add(cm, ChromeExtensionInstaller.isInstalled ? L("다시 설치하기…", "Reinstall…") : L("설치하기…", "Install…"), #selector(installChrome))
        add(cm, L("확장 폴더 보기", "Show Extension Folder"), #selector(showChromeFolder))
        chrome.submenu = cm
        menu.addItem(chrome)
        menu.addItem(header(L("권한", "Permissions")))
        permission(menu, L("손쉬운 사용", "Accessibility"), Permissions.accessibility, "Privacy_Accessibility")
        permission(menu, L("마이크", "Microphone"), Permissions.microphone, "Privacy_Microphone")
        permission(menu, L("음성 인식", "Speech Recognition"), Permissions.speech, "Privacy_SpeechRecognition")
        let cua = add(menu, L("cua-driver 권한 확인…", "Check cua-driver permissions…"), #selector(cuaPermissions))
        cua.toolTip = "cua-driver permissions grant"

        menu.addItem(.separator())
        let up = Updater.shared
        switch up.state {
        case .available(let r), .ready(let r):
            add(menu, L("⬆︎ 새 버전 \(r.version) 설치하기", "⬆︎ Install Aide \(r.version)"), #selector(installUpdate))
        case .downloading(let r):
            menu.addItem(header(L("새 버전 \(r.version) 받는 중…", "Downloading Aide \(r.version)…")))
        case .checking:
            menu.addItem(header(L("업데이트 확인 중…", "Checking for updates…")))
        default:
            add(menu, L("업데이트 확인…", "Check for Updates…"), #selector(checkUpdates))
        }
        let auto = add(menu, L("자동으로 업데이트", "Update Automatically"), #selector(toggleAutoUpdate))
        auto.state = AideSettings.autoUpdate ? .on : .off
        menu.addItem(header("Aide \(up.currentVersion)"))
        add(menu, L("설정 도우미…", "Setup Guide…"), #selector(setupGuide))
        add(menu, L("메뉴바에서 숨기기 (Dock 에서 열기)", "Hide from Menu Bar (open from Dock)"), #selector(hideIcon))
        add(menu, L("Aide 종료", "Quit Aide"), #selector(quit))
    }

    // MARK: 루틴 · 예약 · 최근 한 일

    private func addRoutineMenus(_ menu: NSMenu) {
        menu.addItem(.separator())
        let routines = Routines.load()
        let ri = NSMenuItem(title: L("루틴", "Routines") + (routines.isEmpty ? "" : " (\(routines.count))"), action: nil, keyEquivalent: "")
        let rm = NSMenu(); rm.autoenablesItems = false
        if routines.isEmpty {
            rm.addItem(header(L("아직 없어요 — 일을 시킨 뒤 \"방금 거 ○○ 루틴으로 저장해\"", "None yet — after a task, say \"save that as the ○○ routine\"")))
        }
        for (n, r) in routines.enumerated() {
            let it = NSMenuItem(title: r.name, action: nil, keyEquivalent: "")
            let sub = NSMenu(); sub.autoenablesItems = false
            sub.addItem(header(String(r.request.prefix(120))))
            let run = add(sub, L("지금 실행", "Run Now"), #selector(runRoutine(_:))); run.tag = n
            let del = add(sub, L("지우기", "Delete"), #selector(deleteRoutine(_:))); del.tag = n
            it.submenu = sub
            rm.addItem(it)
        }
        ri.submenu = rm
        menu.addItem(ri)

        let sched = Schedules.load()
        let si = NSMenuItem(title: L("예약", "Scheduled") + (sched.isEmpty ? "" : " (\(sched.count))"), action: nil, keyEquivalent: "")
        let sm = NSMenu(); sm.autoenablesItems = false
        if sched.isEmpty { sm.addItem(header(L("없어요 — \"30분 뒤에 알려 줘\"처럼 말해 보세요", "None — try \"remind me in 30 minutes\""))) }
        for t in sched {
            let icon = t.kind == .remind ? "⏰ " : "▶︎ "
            let it = NSMenuItem(title: icon + Schedules.describe(t) + "  " + String(t.text.prefix(40)), action: nil, keyEquivalent: "")
            let sub = NSMenu(); sub.autoenablesItems = false
            sub.addItem(header(String(t.text.prefix(120))))
            let c = add(sub, L("예약 취소", "Cancel"), #selector(cancelSchedule(_:))); c.representedObject = t.id
            it.submenu = sub
            sm.addItem(it)
        }
        si.submenu = sm
        menu.addItem(si)

        let log = ActionLog.load().prefix(12)
        let li = NSMenuItem(title: L("최근 한 일", "Recent Actions"), action: nil, keyEquivalent: "")
        let lm = NSMenu(); lm.autoenablesItems = false
        if log.isEmpty { lm.addItem(header(L("아직 없어요 — Aide 가 화면·파일을 바꾸면 여기 남아요", "Nothing yet — changes Aide makes to apps or files show up here"))) }
        let f = DateFormatter(); f.dateFormat = "M/d HH:mm"
        for rec in log {
            let it = NSMenuItem(title: f.string(from: rec.date) + "  " + String(rec.request.prefix(40)), action: nil, keyEquivalent: "")
            let sub = NSMenu(); sub.autoenablesItems = false
            for a in rec.actions.prefix(15) { sub.addItem(header("• " + a)) }
            if rec.actions.count > 15 { sub.addItem(header(L("…외 \(rec.actions.count - 15)개", "…and \(rec.actions.count - 15) more"))) }
            sub.addItem(.separator())
            let u = add(sub, L("되돌리기 (AI 에게 부탁)", "Undo (ask the AI)"), #selector(undoRecord(_:))); u.representedObject = rec.id.uuidString
            it.submenu = sub
            lm.addItem(it)
        }
        li.submenu = lm
        menu.addItem(li)
    }

    @objc private func openMain() { onOpenMain?(nil) }
    @objc private func hideIcon() { onHideIcon?() }
    @objc private func openSettings() { onOpenMain?(.settings) }
    @objc private func runRoutine(_ s: NSMenuItem) {
        let list = Routines.load()
        guard list.indices.contains(s.tag) else { return }
        onRunRoutine?(list[s.tag])
    }
    @objc private func deleteRoutine(_ s: NSMenuItem) {
        var list = Routines.load()
        guard list.indices.contains(s.tag) else { return }
        list.remove(at: s.tag)
        try? Routines.save(list)
    }
    @objc private func cancelSchedule(_ s: NSMenuItem) {
        guard let id = s.representedObject as? String else { return }
        var list = Schedules.load()
        list.removeAll { $0.id == id }
        try? Schedules.save(list)
    }
    @objc private func undoRecord(_ s: NSMenuItem) {
        guard let id = s.representedObject as? String, let rec = ActionLog.load().first(where: { $0.id.uuidString == id }) else { return }
        onUndo?(rec)
    }

    // MARK: AI 연결

    private func statusSuffix(_ p: Provider) -> String {
        switch connections.status[p] ?? .unknown {
        case .ok: return "  ✓"
        case .failed: return "  ✗"
        case .testing: return "  …"
        case .unknown: return ""
        }
    }

    private func connectionMenu() -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        m.addItem(header(L("cua-driver (필수: 화면 보기·조작)", "cua-driver (required: see & control the screen)")))
        if let cua = Connections.cuaDriverPath {
            m.addItem(header(L("✓ 설치됨  ", "✓ installed  ") + cua))
        } else {
            add(m, L("✗ 설치 안 됨 — 설치하기…", "✗ not installed — Install…"), #selector(installCua))
        }
        for p in Provider.allCases {
            m.addItem(.separator())
            m.addItem(header(p.title))
            let path = Connections.path(p)
            let custom = AideSettings.customPath(for: p) != nil
            m.addItem(header(path.map { (custom ? L("경로(직접 지정): ", "Path (custom): ") : L("경로(자동): ", "Path (auto): ")) + $0 } ?? L("✗ \(p.executable) 를 찾을 수 없어요", "✗ can't find \(p.executable)")))
            let s: String
            switch connections.status[p] ?? .unknown {
            case .unknown: s = L("상태: 확인 안 함", "Status: not checked")
            case .testing: s = L("상태: 확인 중…", "Status: checking…")
            case .ok(let sec): s = String(format: L("상태: ✓ 연결됨 (%.1f초)", "Status: ✓ connected (%.1fs)"), sec)
            case .failed(let msg): s = L("상태: ✗ ", "Status: ✗ ") + String(msg.prefix(60))
            }
            m.addItem(header(s))
            let t = add(m, L("연결 테스트", "Test Connection"), #selector(testConnection(_:)))
            t.representedObject = p.rawValue
            t.isEnabled = path != nil && connections.status[p] != .testing
            let pick = add(m, L("경로 직접 지정…", "Choose Path…"), #selector(pickPath(_:)))
            pick.representedObject = p.rawValue
            if custom {
                let auto = add(m, L("자동으로 찾기로 되돌리기", "Reset to Automatic"), #selector(resetPath(_:)))
                auto.representedObject = p.rawValue
            }
        }
        m.addItem(.separator())
        add(m, L("모두 연결 테스트", "Test All Connections"), #selector(testAll))
        return m
    }

    @objc private func installChrome() { ChromeExtensionInstaller.install() }
    @objc private func showChromeFolder() {
        ChromeExtensionInstaller.writeFiles()
        NSWorkspace.shared.activateFileViewerSelecting([ChromeExtensionInstaller.installedDir])
    }
    @objc private func installCua() { Connections.installCuaDriver() }
    @objc private func testConnection(_ s: NSMenuItem) {
        guard let raw = s.representedObject as? String, let p = Provider(rawValue: raw) else { return }
        notify(L("\(p.title) 연결을 확인하는 중…", "Checking the \(p.title) connection…"))
        connections.test(p)
    }
    @objc private func testAll() {
        for p in Provider.allCases where Connections.path(p) != nil { connections.test(p) }
        notify(L("세 AI 연결을 확인하는 중…", "Checking all three AI connections…"))
    }
    @objc private func pickPath(_ s: NSMenuItem) {
        guard let raw = s.representedObject as? String, let p = Provider(rawValue: raw) else { return }
        let panel = NSOpenPanel()
        panel.title = L("\(p.title) 실행 파일 고르기 (\(p.executable))", "Choose the \(p.title) executable (\(p.executable))")
        panel.canChooseDirectories = false
        panel.showsHiddenFiles = true
        panel.directoryURL = URL(fileURLWithPath: FileManager.default.homeDirectoryForCurrentUser.path + "/.local/bin")
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        AideSettings.setCustomPath(url.path, for: p)
        if p == AideSettings.provider { session.replaceBackendFactory { BackendFactory.make(p) } }
        connections.test(p)
    }
    @objc private func resetPath(_ s: NSMenuItem) {
        guard let raw = s.representedObject as? String, let p = Provider(rawValue: raw) else { return }
        AideSettings.setCustomPath(nil, for: p)
        if p == AideSettings.provider { session.replaceBackendFactory { BackendFactory.make(p) } }
    }

    // MARK: actions
    /// AI 를 바꾸면 그 AI 의 대화방으로 (AppDelegate 가 처리)
    var onProviderPicked: ((Provider) -> Void)?

    @objc private func pickProvider(_ s: NSMenuItem) {
        guard let raw = s.representedObject as? String, let p = Provider(rawValue: raw) else { return }
        onProviderPicked?(p)
    }
    @objc private func pickModel(_ s: NSMenuItem) {
        let p = AideSettings.provider
        AideSettings.setModel(s.representedObject as? String, for: p)
        session.replaceBackendFactory { BackendFactory.make(p) }
    }
    @objc private func pickToolMode(_ s: NSMenuItem) {
        guard let full = s.representedObject as? Bool, full != AideSettings.fullTools else { return }
        AideSettings.fullTools = full
        let p = AideSettings.provider
        session.replaceBackendFactory { BackendFactory.make(p) }   // 대화는 이어진다
    }
    @objc private func pickEffort(_ s: NSMenuItem) {
        guard let e = s.representedObject as? String else { return }
        let p = AideSettings.provider
        AideSettings.setEffort(e, for: p)
        session.replaceBackendFactory { BackendFactory.make(p) }
    }
    @objc private func enterKey(_ s: NSMenuItem) {
        guard let raw = s.representedObject as? String, let kind = VoiceKeys.Kind(rawValue: raw) else { return }
        let r = KeyEntry.ask(kind)
        if r.deleted { notify(L("\(kind.title) 키를 지웠어요.", "Deleted the \(kind.title) key.")) }
        guard r.saved, let key = Keychain.read(kind) else { return }
        notify(L("\(kind.title) 키를 저장했어요. 확인하는 중…", "Saved the \(kind.title) key. Checking…"))
        Keychain.check(kind, key: key) { [weak self] _, message in self?.notify(message) }
    }
    @objc private func pickGeminiTTSModel(_ s: NSMenuItem) {
        UserDefaults.standard.set(s.representedObject as? String, forKey: "geminiTTSModel")
        preview.stop(); preview.speak(L("이 모델로 읽어 드릴게요.", "I'll read with this model."))
    }
    @objc private func toggleWakeWord() {
        AideSettings.wakeWordEnabled.toggle()
        onWakeWordToggled?(AideSettings.wakeWordEnabled)
    }
    /// 언어 바꾸기: 메뉴·화면 글자는 바로, AI 지시문은 연결을 새로 띄워서, 음성 인식은 다음 듣기부터
    @objc private func pickLanguage(_ s: NSMenuItem) {
        let before = AppLanguage.current
        AppLanguage.chosen = (s.representedObject as? String).flatMap(AppLanguage.init(rawValue:))
        guard AppLanguage.current != before else { return }
        let p = AideSettings.provider
        session.replaceBackendFactory { BackendFactory.make(p) }   // 대화는 이어진다
        notifyVoiceChanged?()   // 짧은 대답 소리를 새 언어로 다시 만든다
        refresh()
        notify(L("한국어로 바꿨어요.", "Switched to English."))
    }
    @objc private func toggleSpeak() { AideSettings.speakAnswers.toggle() }
    @objc private func pickVoice(_ s: NSMenuItem) {
        UserDefaults.standard.set(s.representedObject as? String, forKey: "voice")
        notifyVoiceChanged?()
        preview.stop(); preview.speak(L("이 목소리로 읽어 드릴게요.", "I'll read with this voice."))
    }
    /// 시스템 설정 › 손쉬운 사용 › 읽기 및 말하기 (여기서 한국어 프리미엄 목소리를 받을 수 있다)
    @objc private func downloadVoices() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?SpokenContent") {
            NSWorkspace.shared.open(url)
        }
    }
    @objc private func newConversation() { session.newConversation() }
    @objc private func openPane(_ s: NSMenuItem) {
        guard let pane = s.representedObject as? String,
              let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") else { return }
        NSWorkspace.shared.open(url)
    }
    @objc private func cuaPermissions() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        guard let cua = ExecutableLocator.find("cua-driver", env: ProcessInfo.processInfo.environment, home: home) else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: cua)
        p.arguments = ["permissions", "grant"]
        try? p.run()
    }
    @objc private func checkUpdates() { Updater.shared.check(userInitiated: true) }
    @objc private func installUpdate() { Updater.shared.installFromMenu() }
    @objc private func toggleAutoUpdate() {
        AideSettings.autoUpdate.toggle()
        if AideSettings.autoUpdate, case .available = Updater.shared.state { Updater.shared.check(userInitiated: false) }
    }
    var onSetupGuide: (() -> Void)?
    @objc private func setupGuide() { onSetupGuide?() }
    @objc private func quit() { NSApp.terminate(nil) }

    // MARK: helpers
    private func header(_ t: String) -> NSMenuItem {
        let i = NSMenuItem(title: t, action: nil, keyEquivalent: "")
        i.isEnabled = false
        return i
    }
    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ sel: Selector) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: sel, keyEquivalent: "")
        i.target = self
        menu.addItem(i)
        return i
    }
    private func permission(_ menu: NSMenu, _ name: String, _ ok: Bool, _ pane: String) {
        let i = add(menu, (ok ? "✓ " : "✗ ") + name, #selector(openPane(_:)))
        i.representedObject = pane
    }
}
