import AppKit
import AideCore

@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let session: SessionController

    private let preview = SystemSpeaker()

    init(session: SessionController) {
        self.session = session
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        refresh()
    }

    func refresh() {
        let failing: Bool = { if case .error = session.phase { return true }; return false }()
        let name = failing ? "waveform.badge.exclamationmark" : "waveform"
        item.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: "Aide")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let current = AideSettings.provider

        menu.addItem(header("AI"))
        for p in Provider.allCases {
            let i = add(menu, p.title, #selector(pickProvider(_:)))
            i.representedObject = p.rawValue
            i.state = p == current ? .on : .off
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
        menu.addItem(.separator())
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
        let hasKey = MonoRouterEnv.load() != nil
        voices.addItem(header("OpenAI 음성 · MonoRouter (API 요금·약 2~3초)"))
        for name in OpenAITTS.voices {
            let choice = VoiceChoice.openAI(voice: name)
            let i = add(voices, "OpenAI · \(name)", #selector(pickVoice(_:)))
            i.representedObject = choice.id
            i.state = saved == choice ? .on : .off
            i.isEnabled = hasKey
        }
        if !hasKey { voices.addItem(header("~/.monorouter.env 키가 없어요")) }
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
        if !hasGemini { voices.addItem(header("키체인에 aide-gemini-key 가 없어요")) }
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
        add(voices, (VoicePicker.needsDownload(installed) ? "⚠︎ " : "") + "더 좋은 목소리 받기…", #selector(downloadVoices))
        voiceItem.submenu = voices
        menu.addItem(voiceItem)
        add(menu, "새 대화", #selector(newConversation))

        menu.addItem(.separator())
        menu.addItem(header("권한"))
        permission(menu, "손쉬운 사용", Permissions.accessibility, "Privacy_Accessibility")
        permission(menu, "마이크", Permissions.microphone, "Privacy_Microphone")
        permission(menu, "음성 인식", Permissions.speech, "Privacy_SpeechRecognition")
        let cua = add(menu, "cua-driver 권한 확인…", #selector(cuaPermissions))
        cua.toolTip = "cua-driver permissions grant"

        menu.addItem(.separator())
        add(menu, "Aide 종료", #selector(quit))
    }

    // MARK: actions
    @objc private func pickProvider(_ s: NSMenuItem) {
        guard let raw = s.representedObject as? String, let p = Provider(rawValue: raw) else { return }
        AideSettings.provider = p
        session.replaceBackendFactory { BackendFactory.make(p) }
    }
    @objc private func pickModel(_ s: NSMenuItem) {
        let p = AideSettings.provider
        AideSettings.setModel(s.representedObject as? String, for: p)
        session.replaceBackendFactory { BackendFactory.make(p) }
    }
    @objc private func pickEffort(_ s: NSMenuItem) {
        guard let e = s.representedObject as? String else { return }
        let p = AideSettings.provider
        AideSettings.setEffort(e, for: p)
        session.replaceBackendFactory { BackendFactory.make(p) }
    }
    @objc private func pickGeminiTTSModel(_ s: NSMenuItem) {
        UserDefaults.standard.set(s.representedObject as? String, forKey: "geminiTTSModel")
        preview.stop(); preview.speak("이 모델로 읽어 드릴게요.")
    }
    @objc private func toggleSpeak() { AideSettings.speakAnswers.toggle() }
    @objc private func pickVoice(_ s: NSMenuItem) {
        UserDefaults.standard.set(s.representedObject as? String, forKey: "voice")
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
