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
            item.button?.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: "Aide 오류")
        } else if let icon = Self.menuIcon {
            item.button?.image = icon
        } else {
            item.button?.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "Aide")
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let current = AideSettings.provider

        menu.addItem(header("AI"))
        for p in Provider.allCases {
            let found = Connections.path(p) != nil
            let i = add(menu, p.title + (found ? statusSuffix(p) : "  (설치 안 됨)"), #selector(pickProvider(_:)))
            i.representedObject = p.rawValue
            i.state = p == current ? .on : .off
            i.isEnabled = found
        }
        menu.addItem(.separator())
        let currentModel = AideSettings.model(for: current)
        if !current.models.isEmpty {
            menu.addItem(header("모델"))
            for m in current.models {
                let i = add(menu, Provider.modelLabel(m), #selector(pickModel(_:)))
                i.representedObject = m
                i.state = currentModel == m ? .on : .off
            }
        }
        menu.addItem(header("생각 수준 (effort)"))
        let currentEffort = AideSettings.effort(for: current)
        for e in current.efforts(for: currentModel) {
            let label = e == "low" ? "low (빠름)" : e
            let i = add(menu, label, #selector(pickEffort(_:)))
            i.representedObject = e
            i.state = currentEffort == e ? .on : .off
        }
        menu.addItem(header("도구"))
        let full = add(menu, "전부 쓰기 (스킬·브라우저·웹 검색·셸·화면)", #selector(pickToolMode(_:)))
        full.representedObject = true
        full.state = AideSettings.fullTools ? .on : .off
        let fast = add(menu, "빠르게 (화면 조작만)", #selector(pickToolMode(_:)))
        fast.representedObject = false
        fast.state = AideSettings.fullTools ? .off : .on
        menu.addItem(.separator())
        let wake = add(menu, "\"하이 에이드\" 자동 호출", #selector(toggleWakeWord))
        wake.state = AideSettings.wakeWordEnabled ? .on : .off
        let speak = add(menu, "답 읽어 주기", #selector(toggleSpeak))
        speak.state = AideSettings.speakAnswers ? .on : .off
        let voiceItem = NSMenuItem(title: "목소리", action: nil, keyEquivalent: "")
        let voices = NSMenu()
        voices.autoenablesItems = false   // 키 없을 때 OpenAI 항목을 끄기 위해
        let installed = SystemSpeaker.installed
        let saved = SystemSpeaker.savedChoice
        let usingRemote: Bool = { if case .apple? = saved { return false }; return saved != nil }()
        voices.addItem(header("맥 목소리 (무료·즉시)"))
        let currentApple = SystemSpeaker.appleVoice?.identifier
        for v in VoicePicker.choices(installed) {
            let i = add(voices, v.label, #selector(pickVoice(_:)))
            i.representedObject = v.identifier
            i.state = !usingRemote && v.identifier == currentApple ? .on : .off
        }
        voices.addItem(.separator())
        let hasKey = SystemSpeaker.openAIConfig != nil
        let viaOwnKey = Keychain.read(.openAI) != nil
        voices.addItem(header("OpenAI 음성 · \(viaOwnKey ? "내 키" : "MonoRouter") (API 요금·약 2~3초)"))
        for name in OpenAITTS.voices {
            let choice = VoiceChoice.openAI(voice: name)
            let i = add(voices, "OpenAI · \(name)", #selector(pickVoice(_:)))
            i.representedObject = choice.id
            i.state = saved == choice ? .on : .off
            i.isEnabled = hasKey
        }
        if !hasKey { voices.addItem(header("OpenAI 키가 없어요 — 아래 음성 API 키에서 넣어 주세요")) }
        voices.addItem(.separator())
        let hasGemini = Keychain.geminiKey != nil
        voices.addItem(header("Gemini 음성 · 내 키 (API 요금·약 0.6초)"))
        for name in GeminiTTS.voices {
            let choice = VoiceChoice.gemini(voice: name)
            let i = add(voices, "Gemini · \(name)", #selector(pickVoice(_:)))
            i.representedObject = choice.id
            i.state = saved == choice ? .on : .off
            i.isEnabled = hasGemini
        }
        if !hasGemini { voices.addItem(header("Gemini 키가 없어요 — 아래 음성 API 키에서 넣어 주세요")) }
        let gm = NSMenuItem(title: "Gemini 음성 모델", action: nil, keyEquivalent: "")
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
        voices.addItem(header("로컬 음성 · Supertonic 3 (무료·오프라인·약 0.5초)"))
        if LocalTTS.isInstalled {
            for name in LocalTTS.voices {
                let choice = VoiceChoice.local(voice: name)
                let label = "로컬 · " + (name.hasPrefix("F") ? "여성 " : "남성 ") + name.dropFirst()
                let i = add(voices, label, #selector(pickVoice(_:)))
                i.representedObject = choice.id
                i.state = saved == choice ? .on : .off
            }
        } else if LocalTTSInstaller.running {
            voices.addItem(header("설치 중… (몇 분 걸려요)"))
        } else {
            add(voices, "로컬 음성 설치하기… (한 번만, 몇 분)", #selector(installLocalTTS))
        }
        voices.addItem(.separator())
        let keys = NSMenuItem(title: "음성 API 키", action: nil, keyEquivalent: "")
        let keysMenu = NSMenu()
        for kind in VoiceKeys.Kind.allCases {
            let has = Keychain.read(kind) != nil
            let i = add(keysMenu, "\(kind.title) 키 \(has ? "바꾸기… ✓ 저장됨" : "넣기…")", #selector(enterKey(_:)))
            i.representedObject = kind.rawValue
        }
        keys.submenu = keysMenu
        voices.addItem(keys)
        add(voices, (VoicePicker.needsDownload(installed) ? "⚠︎ " : "") + "더 좋은 목소리 받기…", #selector(downloadVoices))
        voiceItem.submenu = voices
        menu.addItem(voiceItem)
        add(menu, "새 대화", #selector(newConversation))

        menu.addItem(.separator())
        let conn = NSMenuItem(title: "AI 연결" + (Connections.cuaDriverPath == nil ? "  ⚠︎ cua-driver 필요" : ""), action: nil, keyEquivalent: "")
        conn.submenu = connectionMenu()
        menu.addItem(conn)
        let chromeOn = ChromeHub.shared.extensionConnected
        let chrome = NSMenuItem(title: "Chrome 확장" + (chromeOn ? "  ✓ 연결됨" : ChromeExtensionInstaller.isInstalled ? "  · 연결 안 됨" : "  · 설치 안 됨"),
                                action: nil, keyEquivalent: "")
        let cm = NSMenu()
        let note = NSMenuItem(title: chromeOn ? "AI 가 Chrome 페이지를 마우스 없이 바로 읽고 눌러요"
                                              : "설치하면 AI 가 Chrome 페이지를 훨씬 빨리 다뤄요", action: nil, keyEquivalent: "")
        note.isEnabled = false
        cm.addItem(note)
        add(cm, ChromeExtensionInstaller.isInstalled ? "다시 설치하기…" : "설치하기…", #selector(installChrome))
        add(cm, "확장 폴더 보기", #selector(showChromeFolder))
        chrome.submenu = cm
        menu.addItem(chrome)
        menu.addItem(header("권한"))
        permission(menu, "손쉬운 사용", Permissions.accessibility, "Privacy_Accessibility")
        permission(menu, "마이크", Permissions.microphone, "Privacy_Microphone")
        permission(menu, "음성 인식", Permissions.speech, "Privacy_SpeechRecognition")
        let cua = add(menu, "cua-driver 권한 확인…", #selector(cuaPermissions))
        cua.toolTip = "cua-driver permissions grant"

        menu.addItem(.separator())
        add(menu, "Aide 종료", #selector(quit))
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
        m.addItem(header("cua-driver (필수: 화면 보기·조작)"))
        if let cua = Connections.cuaDriverPath {
            m.addItem(header("✓ 설치됨  " + cua))
        } else {
            add(m, "✗ 설치 안 됨 — 설치하기…", #selector(installCua))
        }
        for p in Provider.allCases {
            m.addItem(.separator())
            m.addItem(header(p.title))
            let path = Connections.path(p)
            let custom = AideSettings.customPath(for: p) != nil
            m.addItem(header(path.map { (custom ? "경로(직접 지정): " : "경로(자동): ") + $0 } ?? "✗ \(p.executable) 를 찾을 수 없어요"))
            let s: String
            switch connections.status[p] ?? .unknown {
            case .unknown: s = "상태: 확인 안 함"
            case .testing: s = "상태: 확인 중…"
            case .ok(let sec): s = String(format: "상태: ✓ 연결됨 (%.1f초)", sec)
            case .failed(let msg): s = "상태: ✗ " + String(msg.prefix(60))
            }
            m.addItem(header(s))
            let t = add(m, "연결 테스트", #selector(testConnection(_:)))
            t.representedObject = p.rawValue
            t.isEnabled = path != nil && connections.status[p] != .testing
            let pick = add(m, "경로 직접 지정…", #selector(pickPath(_:)))
            pick.representedObject = p.rawValue
            if custom {
                let auto = add(m, "자동으로 찾기로 되돌리기", #selector(resetPath(_:)))
                auto.representedObject = p.rawValue
            }
        }
        m.addItem(.separator())
        add(m, "모두 연결 테스트", #selector(testAll))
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
        notify("\(p.title) 연결을 확인하는 중…")
        connections.test(p)
    }
    @objc private func testAll() {
        for p in Provider.allCases where Connections.path(p) != nil { connections.test(p) }
        notify("세 AI 연결을 확인하는 중…")
    }
    @objc private func pickPath(_ s: NSMenuItem) {
        guard let raw = s.representedObject as? String, let p = Provider(rawValue: raw) else { return }
        let panel = NSOpenPanel()
        panel.title = "\(p.title) 실행 파일 고르기 (\(p.executable))"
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
    @objc private func installLocalTTS() {
        notify("로컬 음성을 설치하는 중… (몇 분 걸려요, 다른 일 하셔도 돼요)")
        LocalTTSInstaller.install { [weak self] _, message in self?.notify(message) }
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
        if r.deleted { notify("\(kind.title) 키를 지웠어요.") }
        guard r.saved, let key = Keychain.read(kind) else { return }
        notify("\(kind.title) 키를 저장했어요. 확인하는 중…")
        Keychain.check(kind, key: key) { [weak self] _, message in self?.notify(message) }
    }
    @objc private func pickGeminiTTSModel(_ s: NSMenuItem) {
        UserDefaults.standard.set(s.representedObject as? String, forKey: "geminiTTSModel")
        preview.stop(); preview.speak("이 모델로 읽어 드릴게요.")
    }
    @objc private func toggleWakeWord() {
        AideSettings.wakeWordEnabled.toggle()
        onWakeWordToggled?(AideSettings.wakeWordEnabled)
    }
    @objc private func toggleSpeak() { AideSettings.speakAnswers.toggle() }
    @objc private func pickVoice(_ s: NSMenuItem) {
        UserDefaults.standard.set(s.representedObject as? String, forKey: "voice")
        notifyVoiceChanged?()
        preview.stop(); preview.speak("이 목소리로 읽어 드릴게요.")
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
