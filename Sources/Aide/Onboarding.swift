import AppKit
import AVFoundation
import Speech
import SwiftUI
import AideCore

// MARK: - 상태

/// 처음 설정 도우미의 상태. 1초마다 권한·설치 상태를 다시 읽어 바로 ✓ 로 바뀐다.
@MainActor
final class OnboardingModel: ObservableObject {
    @Published var mic = false
    @Published var speech = false
    @Published var accessibility = false
    @Published var paths: [Provider: String] = [:]
    @Published var status: [Provider: Connections.Status] = [:]
    @Published var cuaPath: String?
    @Published var cuaAccessibility = false
    @Published var cuaScreen = false
    @Published var chromeConnected = false
    @Published var chromeInstalled = false
    @Published var language = AppLanguage.current
    @Published var hasBrew = false

    let connections: Connections
    var onUseProvider: ((Provider) -> Void)?
    var onWakeToggled: ((Bool) -> Void)?
    @Published var wakeOn = AideSettings.wakeWordEnabled
    private var timer: Timer?
    private var cuaTick = 0
    private var cuaChecking = false

    init(connections: Connections) {
        self.connections = connections
        refresh()
        checkCua()
    }

    func startPolling() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }
    func stopPolling() { timer?.invalidate(); timer = nil }

    private func tick() {
        refresh()
        cuaTick += 1
        if cuaTick % 3 == 0 { checkCua() }
    }

    func refresh() {
        mic = Permissions.microphone
        speech = Permissions.speech
        accessibility = Permissions.accessibility
        var p: [Provider: String] = [:]
        for prov in Provider.allCases { if let path = Connections.path(prov) { p[prov] = path } }
        paths = p
        // 확인에 성공하면 기억해 둔다 (다시 열어도 ✓)
        for (prov, s) in connections.status {
            if case .ok = s { Onboarding.markVerified(prov) }
        }
        status = connections.status
        cuaPath = Connections.cuaDriverPath
        chromeConnected = ChromeHub.shared.extensionConnected
        chromeInstalled = ChromeExtensionInstaller.isInstalled
        hasBrew = FileManager.default.isExecutableFile(atPath: "/opt/homebrew/bin/brew")
        language = AppLanguage.current
    }

    /// cua-driver 권한은 cua-driver 에게 물어본다 (창을 띄우지 않는 읽기 전용 명령)
    func checkCua() {
        guard let cua = Connections.cuaDriverPath, !cuaChecking else {
            if Connections.cuaDriverPath == nil { cuaAccessibility = false; cuaScreen = false }
            return
        }
        cuaChecking = true
        DispatchQueue.global(qos: .utility).async {
            let r = Onboarding.cuaPermissionStatus(cua)
            DispatchQueue.main.async { [weak self] in
                self?.cuaChecking = false
                self?.cuaAccessibility = r.accessibility
                self?.cuaScreen = r.screen
            }
        }
    }

    // 단계별 완료
    var voiceDone: Bool { mic && speech }
    var aiDone: Bool { Provider.allCases.contains { isReady($0) } }
    var cuaDone: Bool { cuaPath != nil && cuaAccessibility && cuaScreen }
    var essentialsDone: Bool { voiceDone && accessibility && aiDone && cuaDone }
    var doneCount: Int { [voiceDone, accessibility, aiDone, cuaDone].filter { $0 }.count }

    func isReady(_ p: Provider) -> Bool {
        guard paths[p] != nil else { return false }
        if case .ok = status[p] { return true }
        return Onboarding.isVerified(p)
    }

    // MARK: 버튼 동작

    func allowVoice() {
        let micState = AVCaptureDevice.authorizationStatus(for: .audio)
        let speechState = SFSpeechRecognizer.authorizationStatus()
        if micState == .notDetermined { AVCaptureDevice.requestAccess(for: .audio) { _ in } }
        if speechState == .notDetermined { SFSpeechRecognizer.requestAuthorization { _ in } }
        // 예전에 거절했으면 시스템이 다시 묻지 않는다 → 설정을 연다
        if micState == .denied || micState == .restricted { Onboarding.openPrivacy("Privacy_Microphone") }
        else if speechState == .denied || speechState == .restricted { Onboarding.openPrivacy("Privacy_SpeechRecognition") }
    }

    func allowAccessibility() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        Onboarding.openPrivacy("Privacy_Accessibility")
    }

    func install(_ p: Provider) {
        switch p {
        case .claude:
            Onboarding.runInTerminal(L("Claude Code 설치", "Installing Claude Code"),
                                     "curl -fsSL https://claude.ai/install.sh | bash")
        case .codex:
            if hasBrew { Onboarding.runInTerminal(L("Codex 설치", "Installing Codex"), "brew install --cask codex") }
            else { NSWorkspace.shared.open(URL(string: "https://github.com/openai/codex#quickstart")!) }
        case .agy:
            if hasBrew { Onboarding.runInTerminal(L("Antigravity CLI 설치", "Installing Antigravity CLI"), "brew install --cask antigravity-cli") }
            else { NSWorkspace.shared.open(URL(string: "https://antigravity.google/docs/cli/install")!) }
        }
    }

    /// 로그인: 그 CLI 의 공식 로그인 흐름을 터미널에서 (브라우저가 열린다)
    func login(_ p: Provider) {
        guard let path = paths[p] else { return }
        let q = "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
        switch p {
        case .claude:
            Onboarding.runInTerminal(L("Claude 로그인 — 안내를 따라 로그인한 뒤 /exit 로 나오세요", "Claude login — follow the steps, then type /exit"), q)
        case .codex:
            Onboarding.runInTerminal(L("Codex 로그인 (ChatGPT 계정)", "Codex login (ChatGPT account)"), q + " login")
        case .agy:
            Onboarding.runInTerminal(L("Antigravity 로그인 — Google 로그인을 고른 뒤, 끝나면 창을 닫으세요", "Antigravity login — choose Google sign-in, then close the window"), q)
        }
    }

    func test(_ p: Provider) {
        connections.test(p)
        refresh()
    }

    func use(_ p: Provider) { onUseProvider?(p) }

    func installCua() { Connections.installCuaDriver() }

    func grantCua() {
        guard let cua = Connections.cuaDriverPath else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: cua)
        p.arguments = ["permissions", "grant"]
        try? p.run()
    }

    func installChrome() { ChromeExtensionInstaller.install() }

    func setWake(_ on: Bool) {
        AideSettings.wakeWordEnabled = on
        wakeOn = on
        onWakeToggled?(on)
    }

    func setLanguage(_ l: AppLanguage) {
        AppLanguage.chosen = l
        language = l
    }
}

// MARK: - 창

@MainActor
enum Onboarding {
    static let doneKey = "onboardingDone"
    static var isDone: Bool {
        get { UserDefaults.standard.bool(forKey: doneKey) }
        set { UserDefaults.standard.set(newValue, forKey: doneKey) }
    }
    static func markVerified(_ p: Provider) { UserDefaults.standard.set(true, forKey: "aiVerified." + p.rawValue) }
    static func isVerified(_ p: Provider) -> Bool { UserDefaults.standard.bool(forKey: "aiVerified." + p.rawValue) }

    private static var window: NSWindow?
    private static var model: OnboardingModel?

    static var isShowing: Bool { window?.isVisible == true }

    /// 이미 다 해 둔 사람(예전 버전 사용자)은 도우미를 건너뛴다
    static func shouldShowAtLaunch() -> Bool {
        if isDone { return false }
        // 예전 버전에서 연결 확인까지 했다면 지금 AI 는 확인된 것으로 친다
        if UserDefaults.standard.bool(forKey: "connectionTested"), Connections.path(AideSettings.provider) != nil {
            markVerified(AideSettings.provider)
        }
        let aiOK = Provider.allCases.contains { Connections.path($0) != nil && isVerified($0) }
        var cuaOK = false
        if let cua = Connections.cuaDriverPath {
            let r = cuaPermissionStatus(cua)
            cuaOK = r.accessibility && r.screen
        }
        let all = Permissions.microphone && Permissions.speech && Permissions.accessibility && aiOK && cuaOK
        if all { isDone = true }
        return !all
    }

    static func show(connections: Connections, onUseProvider: @escaping (Provider) -> Void,
                     onWakeToggled: @escaping (Bool) -> Void, onFinish: @escaping () -> Void) {
        if let w = window {
            model?.refresh()
            NSApp.activate(ignoringOtherApps: true)
            w.makeKeyAndOrderFront(nil)
            return
        }
        let m = OnboardingModel(connections: connections)
        m.onUseProvider = onUseProvider
        m.onWakeToggled = onWakeToggled
        model = m
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 780, height: 560),
                         styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.isMovableByWindowBackground = true
        w.isReleasedWhenClosed = false
        w.title = L("Aide 시작하기", "Welcome to Aide")
        let close: () -> Void = {
            m.stopPolling()
            window?.close()
            window = nil
            model = nil
            onFinish()
        }
        w.contentView = NSHostingView(rootView: OnboardingView(model: m, finish: {
            isDone = true
            close()
        }, later: close))
        w.center()
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
            Task { @MainActor in
                guard window != nil else { return }   // 버튼으로 닫힌 경우는 이미 처리됨
                m.stopPolling(); window = nil; model = nil; onFinish()
            }
        }
        window = w
        m.startPolling()
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    static func openPrivacy(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    /// 터미널 창에서 명령을 실행해 진행 상황을 보여 준다 (로그인 셸이라 brew 경로도 잡힌다)
    static func runInTerminal(_ title: String, _ command: String) {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("aide-setup-\(UUID().uuidString.prefix(8)).command")
        let done = L("끝났어요. 이 창은 닫아도 돼요. Aide 설정 창으로 돌아가세요.", "Done. You can close this window and go back to Aide.")
        let script = """
        #!/bin/zsh -l
        clear
        echo '── \(title.replacingOccurrences(of: "'", with: "’")) ──'
        echo
        \(command)
        echo
        echo '\(done.replacingOccurrences(of: "'", with: "’"))'
        """
        try? script.write(to: file, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        NSWorkspace.shared.open(file)
    }

    nonisolated static func cuaPermissionStatus(_ cua: String) -> (accessibility: Bool, screen: Bool) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: cua)
        p.arguments = ["permissions", "status", "--json"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        do { try p.run() } catch { return (false, false) }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return (false, false) }
        return (o["accessibility"] as? Bool ?? false, o["screen_recording"] as? Bool ?? false)
    }
}

// MARK: - 화면

private enum Palette {
    static let teal = Color(red: 0.33, green: 0.80, blue: 0.86)
    static let violet = Color(red: 0.56, green: 0.47, blue: 0.96)
    static let pink = Color(red: 0.96, green: 0.52, blue: 0.76)
    static let done = Color(red: 0.20, green: 0.70, blue: 0.45)
}

struct OnboardingView: View {
    @ObservedObject var model: OnboardingModel
    var finish: () -> Void
    var later: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            side
                .frame(width: 250)
                .background(sideBackground)
            Divider()
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        stepVoice
                        stepAccessibility
                        stepAI
                        stepCua
                        stepWake
                        stepChrome
                    }
                    .padding(.horizontal, 22).padding(.top, 34).padding(.bottom, 16)
                }
                Divider()
                footer
            }
            .frame(maxWidth: .infinity)
        }
        .frame(width: 780, height: 560)
        .id(model.language)   // 언어를 바꾸면 글자를 전부 다시 그린다
    }

    // MARK: 왼쪽: 채워지는 물방울

    private var side: some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer().frame(height: 30)
            HStack {
                Spacer()
                FillingDrop(progress: Double(model.doneCount) / 4)
                    .frame(width: 120, height: 150)
                Spacer()
            }
            Text("Aide").font(.system(size: 28, weight: .bold, design: .rounded))
            Text(L("반가워요!\n몇 가지만 준비하면 바로 쓸 수 있어요.", "Hi there!\nA few quick steps and you're ready."))
                .font(.system(size: 13)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(L("필수 4단계 중 \(model.doneCount)개 완료", "\(model.doneCount) of 4 required steps done"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(model.essentialsDone ? Palette.done : .primary)
            Text(L("물방울이 가득 차면 준비 끝이에요.", "When the drop is full, you're all set."))
                .font(.system(size: 11)).foregroundStyle(.tertiary)
            Spacer()
            Picker("", selection: Binding(get: { model.language }, set: { model.setLanguage($0) })) {
                ForEach(AppLanguage.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 170)
        }
        .padding(22)
    }

    private var sideBackground: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            LinearGradient(colors: [Palette.teal.opacity(0.18), Palette.violet.opacity(0.14), Palette.pink.opacity(0.12)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    // MARK: 단계들

    private var current: Int {
        if !model.voiceDone { return 1 }
        if !model.accessibility { return 2 }
        if !model.aiDone { return 3 }
        if !model.cuaDone { return 4 }
        return 5
    }

    private var stepVoice: some View {
        StepRow(number: 1, done: model.voiceDone, active: current == 1,
                title: L("목소리 들을 수 있게 허락하기", "Let Aide hear you"),
                detail: L("말로 물어보려면 마이크와 음성 인식이 필요해요. 목소리는 이 맥 안에서 글로 바뀌어요.",
                          "To ask by voice, Aide needs the microphone and speech recognition. Your voice is turned into text on this Mac.")) {
            if !model.voiceDone {
                Button(L("허용하기", "Allow")) { model.allowVoice() }.buttonStyle(.borderedProminent)
            }
        } extra: {
            if !model.voiceDone {
                HStack(spacing: 14) {
                    Check(ok: model.mic, label: L("마이크", "Microphone"))
                    Check(ok: model.speech, label: L("음성 인식", "Speech Recognition"))
                }
            }
        }
    }

    private var stepAccessibility: some View {
        StepRow(number: 2, done: model.accessibility, active: current == 2,
                title: L("키보드·화면 다루기 허락하기", "Let Aide use the keyboard and screen"),
                detail: L("⌥ 키를 알아채고 앱을 대신 눌러 주려면 '손쉬운 사용'이 필요해요. 열리는 설정 창에서 Aide 스위치를 켜 주세요.",
                          "To notice the ⌥ key and click for you, Aide needs Accessibility. In the settings window that opens, turn on Aide.")) {
            if !model.accessibility {
                Button(L("설정 열기", "Open Settings")) { model.allowAccessibility() }.buttonStyle(.borderedProminent)
            }
        } extra: { EmptyView() }
    }

    private var stepAI: some View {
        StepRow(number: 3, done: model.aiDone, active: current == 3,
                title: L("AI 하나 연결하기", "Connect an AI"),
                detail: L("이미 쓰고 있는 구독 하나면 돼요. 설치 → 로그인 → 연결 확인 순서로 눌러 주세요.",
                          "One subscription you already have is enough. Click Install → Log in → Check, in that order.")) {
            EmptyView()
        } extra: {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Provider.allCases, id: \.self) { p in providerLine(p) }
            }
            .padding(.top, 2)
        }
    }

    private func providerLine(_ p: Provider) -> some View {
        let installed = model.paths[p] != nil
        let ready = model.isReady(p)
        let testing = model.status[p] == .testing
        let inUse = AideSettings.provider == p
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(p == .agy ? "Antigravity (AGY)" : p == .codex ? "Codex (ChatGPT)" : "Claude")
                        .font(.system(size: 12.5, weight: .semibold))
                    if inUse && ready {
                        Text(L("사용 중", "in use")).font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 6).padding(.vertical, 1)
                            .background(Palette.done.opacity(0.15), in: Capsule()).foregroundStyle(Palette.done)
                    }
                }
                Text(providerStatus(p, installed: installed, ready: ready))
                    .font(.system(size: 11)).foregroundStyle(statusColor(p, ready: ready))
                    .lineLimit(1)
            }
            Spacer()
            if !installed {
                Button(L("설치", "Install")) { model.install(p) }
            } else if !ready {
                Button(L("로그인", "Log in")) { model.login(p) }
                Button(testing ? L("확인 중…", "Checking…") : L("연결 확인", "Check")) { model.test(p) }
                    .disabled(testing)
                    .buttonStyle(.borderedProminent)
            } else if !inUse {
                Button(L("이걸로 쓰기", "Use this")) { model.use(p) }
            }
        }
        .controlSize(.small)
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 8))
    }

    private func providerStatus(_ p: Provider, installed: Bool, ready: Bool) -> String {
        if ready {
            if case .ok(let s) = model.status[p] { return String(format: L("✓ 연결됨 (%.1f초)", "✓ connected (%.1fs)"), s) }
            return L("✓ 연결됨", "✓ connected")
        }
        if !installed { return L("설치 안 됨", "Not installed") }
        switch model.status[p] {
        case .testing?: return L("짧은 질문을 보내 보는 중… (최대 1분)", "Sending a short test question… (up to 1 min)")
        case .failed(let m)?: return L("안 됨: ", "Didn't work: ") + m + L(" — 로그인했는지 확인해 주세요", " — check that you're logged in")
        default: return L("설치됨 · 로그인 후 연결 확인을 눌러 주세요", "Installed · log in, then click Check")
        }
    }

    private func statusColor(_ p: Provider, ready: Bool) -> Color {
        if ready { return Palette.done }
        if case .failed? = model.status[p] { return .red }
        return .secondary
    }

    private var stepCua: some View {
        StepRow(number: 4, done: model.cuaDone, active: current == 4,
                title: L("화면 조작 도구 설치하기 (cua-driver)", "Install the screen tool (cua-driver)"),
                detail: L("AI가 앱 화면을 보고 클릭하게 해 주는 무료 도구예요. 설치한 뒤 이 도구의 권한 두 개도 켜 주세요.",
                          "A free tool that lets the AI see and click app windows. After installing, turn on its two permissions too.")) {
            if model.cuaPath == nil {
                Button(L("설치", "Install")) { model.installCua() }.buttonStyle(.borderedProminent)
            } else if !model.cuaDone {
                Button(L("권한 켜기", "Turn on permissions")) { model.grantCua() }.buttonStyle(.borderedProminent)
            }
        } extra: {
            if !model.cuaDone {
                HStack(spacing: 14) {
                    Check(ok: model.cuaPath != nil, label: L("설치", "Installed"))
                    Check(ok: model.cuaAccessibility, label: L("손쉬운 사용", "Accessibility"))
                    Check(ok: model.cuaScreen, label: L("화면 기록", "Screen Recording"))
                }
            }
        }
    }

    private var stepWake: some View {
        StepRow(number: 5, done: false, active: false, optional: true,
                title: L("\"하이 에이드\"로 부르기 (선택)", "Call it with \"Hey Aide\" (optional)"),
                detail: L("켜면 키를 누르지 않고 \"하이 에이드\"라고 불러서 물어볼 수 있어요. 대신 마이크가 계속 듣고 있어요(메뉴바에 주황색 점). 듣는 소리는 이 맥 밖으로 나가지 않아요. 메뉴에서 언제든 바꿀 수 있어요.",
                          "Turn this on to ask by saying \"Hey Aide\" instead of pressing a key. The microphone then keeps listening (orange dot in the menu bar). What it hears never leaves this Mac. You can change this any time in the menu.")) {
            Toggle("", isOn: Binding(get: { model.wakeOn }, set: { model.setWake($0) }))
                .toggleStyle(.switch).labelsHidden()
                .disabled(!model.voiceDone)
        } extra: {
            if !model.voiceDone {
                Text(L("1단계(목소리 허락)를 먼저 해 주세요.", "Finish step 1 (let Aide hear you) first."))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
    }

    private var stepChrome: some View {
        StepRow(number: 6, done: model.chromeConnected, active: current == 5 && !model.chromeConnected, optional: true,
                title: L("Chrome 확장 (선택)", "Chrome extension (optional)"),
                detail: model.chromeInstalled && !model.chromeConnected
                    ? L("설치했어요. Chrome 이 켜져 있으면 곧 연결돼요.", "Installed. It connects once Chrome is open.")
                    : L("웹페이지를 화면 사진 없이 직접 읽고 눌러서 훨씬 빨라요. 안 해도 Aide는 잘 돌아가요.",
                        "Lets the AI read and click web pages directly — much faster. Aide works fine without it.")) {
            if !model.chromeConnected {
                Button(model.chromeInstalled ? L("다시 설치", "Reinstall") : L("설치", "Install")) { model.installChrome() }
            }
        } extra: { EmptyView() }
    }

    // MARK: 아래

    private var footer: some View {
        HStack(spacing: 12) {
            if model.essentialsDone {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("준비 끝! 이렇게 써 보세요", "All set! Try it")).font(.system(size: 12, weight: .semibold))
                    Text(model.wakeOn
                         ? L("⌥ 를 누른 채 말하기 · ⌥⌘ 대화 창 · \"하이 에이드\" 부르기", "Hold ⌥ and talk · ⌥⌘ chat window · say \"Hey Aide\"")
                         : L("⌥ 를 누른 채 말하기 · ⌥⌘ 대화 창", "Hold ⌥ and talk · ⌥⌘ chat window"))
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
            } else {
                Text(L("나중에 메뉴 › 설정 도우미에서 다시 열 수 있어요.", "You can reopen this from menu › Setup Guide."))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            if !model.essentialsDone {
                Button(L("나중에 하기", "Later")) { later() }
            }
            Button(model.essentialsDone ? L("시작하기", "Start") : L("이대로 시작", "Start anyway")) { finish() }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 22).padding(.vertical, 14)
    }
}

/// 단계 한 줄: 번호(또는 ✓) · 제목 · 쉬운 설명 · 버튼
private struct StepRow<Actions: View, Extra: View>: View {
    let number: Int
    let done: Bool
    let active: Bool
    var optional = false
    let title: String
    let detail: String
    @ViewBuilder var actions: () -> Actions
    @ViewBuilder var extra: () -> Extra

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle().fill(done ? Palette.done : (active ? Palette.violet : Color.primary.opacity(0.08)))
                if done {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                } else {
                    Text("\(number)").font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(active ? .white : .secondary)
                }
            }
            .frame(width: 24, height: 24)
            .padding(.top, 1)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(done ? .secondary : .primary)
                    Spacer(minLength: 8)
                    if done {
                        Text(L("완료", "Done")).font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.done)
                    } else {
                        actions()
                    }
                }
                if !done || active {
                    Text(detail).font(.system(size: 12)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                extra()
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(active && !done ? Palette.violet.opacity(0.07) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(active && !done ? Palette.violet.opacity(0.35) : Color.clear, lineWidth: 1)
        )
        .opacity(done && !active ? 0.75 : (optional && !active ? 0.85 : 1))
        .animation(.easeOut(duration: 0.25), value: done)
    }
}

private struct Check: View {
    let ok: Bool
    let label: String
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(ok ? Palette.done : .secondary)
            Text(label).foregroundStyle(ok ? .primary : .secondary)
        }
        .font(.system(size: 11.5))
    }
}

/// 진행만큼 차오르는 물방울 (물결이 살랑인다)
private struct FillingDrop: View {
    let progress: Double
    @State private var windowVisible = true

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !windowVisible)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                let drop = Self.dropPath(in: CGRect(origin: .zero, size: size))
                // 빈 물방울
                ctx.fill(drop, with: .color(.primary.opacity(0.05)))
                // 물
                let level = 0.08 + 0.86 * max(0, min(1, progress))
                let y0 = size.height * (1 - level)
                var water = Path()
                water.move(to: CGPoint(x: 0, y: size.height))
                let amp = progress >= 1 ? 1.5 : 4.0
                for x in stride(from: 0.0, through: size.width, by: 2) {
                    let y = y0 + sin(x / size.width * .pi * 2.2 + t * 2.4) * amp + sin(x / size.width * .pi * 4.6 - t * 1.7) * amp * 0.4
                    water.addLine(to: CGPoint(x: x, y: y))
                }
                water.addLine(to: CGPoint(x: size.width, y: size.height))
                water.closeSubpath()
                ctx.drawLayer { l in
                    l.clip(to: drop)
                    l.fill(water, with: .linearGradient(Gradient(colors: [Palette.teal, Palette.violet, Palette.pink]),
                                                         startPoint: CGPoint(x: 0, y: y0), endPoint: CGPoint(x: size.width, y: size.height)))
                    // 반짝이는 하이라이트
                    let hl = Path(ellipseIn: CGRect(x: size.width * 0.24, y: size.height * 0.36, width: size.width * 0.14, height: size.height * 0.22))
                    l.fill(hl, with: .color(.white.opacity(0.45)))
                }
                ctx.stroke(drop, with: .color(.primary.opacity(0.18)), lineWidth: 1.5)
            }
        }
        .onWindowVisibilityChange { windowVisible = $0 }
        .animation(.easeInOut(duration: 0.6), value: progress)
    }

    static func dropPath(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        let cx = r.midX
        let cy = r.minY + h * 0.62
        let rad = w * 0.46
        p.move(to: CGPoint(x: cx, y: r.minY + 2))
        p.addCurve(to: CGPoint(x: cx + rad, y: cy),
                   control1: CGPoint(x: cx + w * 0.12, y: r.minY + h * 0.22),
                   control2: CGPoint(x: cx + rad, y: cy - rad * 0.75))
        p.addArc(center: CGPoint(x: cx, y: cy), radius: rad, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
        p.addCurve(to: CGPoint(x: cx, y: r.minY + 2),
                   control1: CGPoint(x: cx - rad, y: cy - rad * 0.75),
                   control2: CGPoint(x: cx - w * 0.12, y: r.minY + h * 0.22))
        p.closeSubpath()
        return p
    }
}

// MARK: - 개발 확인용: 화면에 띄우지 않고 그림 파일로 (Aide --render-setup out.png [ko|en])
@MainActor
enum OnboardingSnapshot {
    static func run(_ args: [String]) -> Never {
        guard let i = args.firstIndex(of: "--render-setup"), args.count > i + 1 else { print("사용법: --render-setup out.png [ko|en]"); exit(2) }
        if args.count > i + 2, let l = AppLanguage(rawValue: args[i + 2]) { AppLanguage.chosen = l }
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let m = OnboardingModel(connections: Connections())
        let view = NSHostingView(rootView: OnboardingView(model: m, finish: {}, later: {}))
        // 진짜 창 모양 그대로 찍으려고 제목 막대 있는 창을 화면 밖에 둔다 (사용자 화면엔 안 보임, 활성화 안 함)
        let w = NSWindow(contentRect: NSRect(x: -5000, y: -5000, width: 780, height: 560),
                         styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.contentView = view
        w.setFrameOrigin(NSPoint(x: -5000, y: -5000))
        w.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(1.5))   // cua 상태 확인·첫 그리기 기다림
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = ["-x", "-o", "-l", String(w.windowNumber), args[i + 1]]
        try? p.run(); p.waitUntilExit()
        print("저장: \(args[i + 1])")
        exit(0)
    }
}
