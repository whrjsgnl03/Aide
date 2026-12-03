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

        session = SessionController(makeBackend: { BackendFactory.make(AideSettings.provider) },
                                    speaker: speaker, speakAnswers: { AideSettings.speakAnswers })
        bubble = BubblePanel(rootView: BubbleView(session: session))
        menu = MenuBarController(session: session)

        session.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in DispatchQueue.main.async { self?.refreshBubble() } }
            .store(in: &bag)

        speech.onPartial = { [weak self] text in self?.session.partialTranscript(text) }
        hotkey.onHoldBegan = { [weak self] in self?.holdBegan() }
        hotkey.onHoldEnded = { [weak self] in self?.holdEnded() }
        hotkey.onEscape = { [weak self] in self?.session.escapePressed() }
        hotkey.start()

        session.warmUp()
        debugAskIfRequested()
    }

    /// 개발용: AIDE_ASK="질문" 으로 실행하면 말한 것처럼 흘려보내고, 상태를 로그로 남긴다
    private func debugAskIfRequested() {
        guard let q = ProcessInfo.processInfo.environment["AIDE_ASK"] else { return }
        session.$phase.sink { [weak self] p in NSLog("AIDE phase=\(p) answer=\(self?.session.answerText ?? "")") }.store(in: &bag)
        let env = ProcessInfo.processInfo.environment
        let delay = Double(env["AIDE_DELAY"] ?? "1") ?? 1
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            self.session.listeningStarted(); self.bubble.show()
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

    private func holdBegan() {
        NSSound(named: "Tink")?.play()
        session.listeningStarted()
        do { try speech.start() } catch { NSLog("Aide speech start failed: \(error)") }
        if let notice = Permissions.missingNotice { NSLog("Aide: \(notice)") }
        bubble.show()
    }

    private func holdEnded() {
        let (app, title) = Self.frontWindow()
        speech.finish { [weak self] text in
            self?.session.finalTranscript(text, frontApp: app, windowTitle: title)
        }
    }

    private func refreshBubble() {
        menu.refresh()
        switch session.phase {
        case .hidden: bubble.hide(after: nil)
        case .listening, .thinking, .looking, .working: bubble.show()
        case .answered: bubble.show(); bubble.hide(after: 6)
        case .error: bubble.show(); bubble.hide(after: 5)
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
