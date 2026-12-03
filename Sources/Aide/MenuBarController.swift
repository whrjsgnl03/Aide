import AppKit
import AideCore

@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let session: SessionController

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
        if current.modelChoices.count > 1 {
            menu.addItem(.separator())
            menu.addItem(header("모델"))
            for m in current.modelChoices {
                let i = add(menu, m ?? "기본", #selector(pickModel(_:)))
                i.representedObject = m
                i.state = AideSettings.model(for: current) == m ? .on : .off
            }
        }
        menu.addItem(.separator())
        let speak = add(menu, "답 읽어 주기", #selector(toggleSpeak))
        speak.state = AideSettings.speakAnswers ? .on : .off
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
    @objc private func toggleSpeak() { AideSettings.speakAnswers.toggle() }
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
