import AppKit
import SwiftUI
import AideCore

// Aide 메인 창: 대화 / 루틴·예약 / 한 일 / 설정.
// 검은 바탕 + 물방울 색(청록·보라·분홍) 빛 + 유리 — 웹사이트·설정 도우미와 같은 결.

enum MainSection: String, CaseIterable {
    case chat, auto, activity, settings
    var title: String {
        switch self {
        case .chat: return L("대화", "Conversations")
        case .auto: return L("루틴 · 예약", "Routines & Schedule")
        case .activity: return L("한 일", "Activity")
        case .settings: return L("설정", "Settings")
        }
    }
    var subtitle: String {
        switch self {
        case .chat: return L("말로 한 것도, 글로 한 것도 여기 다 남아요.", "Everything you said or typed, in one place.")
        case .auto: return L("자주 시키는 일은 이름 하나로, 나중 일은 시간에 맞춰.", "Name the things you repeat. Time the things for later.")
        case .activity: return L("Aide 가 대신 누르고 고친 것. 마음에 안 들면 되돌려요.", "What Aide clicked and changed for you — undo what you don't like.")
        case .settings: return L("AI, 목소리, 부르는 법, 권한.", "AI, voice, how to call Aide, permissions.")
        }
    }
}

/// 창이 쓰는 앱 쪽 동작 (AppDelegate 가 채운다)
struct MainActions {
    var submit: (String) -> Void = { _ in }
    var stop: () -> Void = {}
    var selectRoom: (UUID) -> Void = { _ in }
    var newRoom: () -> Void = {}
    var deleteRoom: (UUID) -> Void = { _ in }
    var switchProvider: (Provider) -> Void = { _ in }
    var wakeToggled: (Bool) -> Void = { _ in }
    var menuBarIconToggled: (Bool) -> Void = { _ in }
    var voiceChanged: () -> Void = {}
    var runRoutine: (Routine) -> Void = { _ in }
    var undo: (ActionRecord) -> Void = { _ in }
    var notify: (String) -> Void = { _ in }
    var setupGuide: () -> Void = {}
    /// 단축키 녹화 중이면 수정키 상태를 받는 함수, 끝나면 nil
    var setHotkeyRecorder: (((ModifierState) -> Void)?) -> Void = { _ in }
}

enum HotkeyTarget { case hold, combo }

@MainActor
final class MainModel: ObservableObject {
    @Published var section: MainSection = .chat
    @Published var routines: [Routine] = []
    @Published var schedules: [ScheduledTask] = []
    @Published var actions: [ActionRecord] = []
    @Published var tick = 0   // 권한·연결 상태처럼 밖에서 바뀌는 것을 다시 그리기
    @Published var recordingHotkey: HotkeyTarget?
    @Published var hotkeyNote: String?
    private var hotkeyRecorder = HotkeyRecorder()
    private var hotkeyTimeout: DispatchWorkItem?

    /// 설정 › 단축키 "바꾸기": 다음에 누르는 수정키를 받아 저장. 15초 지나면 그냥 취소(단축키가 먹통으로 남지 않게).
    func recordHotkey(_ t: HotkeyTarget?) {
        recordingHotkey = t; hotkeyRecorder = HotkeyRecorder()
        hotkeyTimeout?.cancel(); hotkeyTimeout = nil
        guard let t else { act.setHotkeyRecorder(nil); return }
        hotkeyNote = nil
        act.setHotkeyRecorder { [weak self] s in MainActor.assumeIsolated { self?.feedHotkey(s, t) } }
        let w = DispatchWorkItem { [weak self] in self?.recordHotkey(nil) }
        hotkeyTimeout = w; DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: w)
    }

    private func feedHotkey(_ s: ModifierState, _ t: HotkeyTarget) {
        guard let r = hotkeyRecorder.feed(s) else { return }
        switch (t, r) {
        case (.hold, .single(let k)): AideSettings.holdKey = k
        case (.combo, .multiple(let c)): AideSettings.comboKeys = c
        case (.hold, .multiple): hotkeyNote = L("말하기 키는 하나만 눌러 주세요.", "Press just one key for talking."); return
        case (.combo, .single): hotkeyNote = L("두 개 이상을 함께 눌러 주세요.", "Press two or more keys together."); return
        }
        hotkeyNote = nil; recordHotkey(nil); tick += 1
    }
    let session: SessionController
    let connections: Connections
    var act = MainActions()
    private var timer: Timer?
    let preview = SystemSpeaker()

    init(session: SessionController, connections: Connections) {
        self.session = session; self.connections = connections
        // 키체인은 화면을 그리기 전에 미리 읽어 둔다(결과는 Keychain 이 기억). 설정 화면이 그리는 도중
        // `security` 를 실행하면 SwiftUI 가 그 뒤로 이 화면을 다시 그리지 않았다 (2026-12-12)
        for k in VoiceKeys.Kind.allCases { _ = Keychain.read(k) }
        reload()
    }

    func reload() {
        routines = Routines.load()
        schedules = Schedules.load()
        actions = ActionLog.load()
        tick += 1
    }

    func startPolling() {
        timer?.invalidate()
        let t = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.reload() } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
    func stopPolling() { timer?.invalidate(); timer = nil }

    // MARK: 설정 바꾸기 (메뉴와 같은 동작)

    func rebuildBackend() {
        let p = AideSettings.provider
        session.replaceBackendFactory { BackendFactory.make(p) }
    }
    func setModel(_ m: String) { AideSettings.setModel(m, for: AideSettings.provider); rebuildBackend(); tick += 1 }
    func setEffort(_ e: String) { AideSettings.setEffort(e, for: AideSettings.provider); rebuildBackend(); tick += 1 }
    func setFullTools(_ on: Bool) {
        guard on != AideSettings.fullTools else { return }
        AideSettings.fullTools = on; rebuildBackend(); tick += 1
    }
    func setVoice(_ id: String) {
        UserDefaults.standard.set(id, forKey: "voice")
        act.voiceChanged()
        preview.stop(); preview.speak(L("이 목소리로 읽어 드릴게요.", "I'll read with this voice."))
        tick += 1
    }
    func setLanguage(_ l: AppLanguage?) {
        let before = AppLanguage.current
        AppLanguage.chosen = l
        tick += 1
        guard AppLanguage.current != before else { return }
        rebuildBackend()
        act.voiceChanged()
    }
    func enterKey(_ kind: VoiceKeys.Kind) {
        let r = KeyEntry.ask(kind)
        if r.deleted { act.notify(L("\(kind.title) 키를 지웠어요.", "Deleted the \(kind.title) key.")) }
        tick += 1
        guard r.saved, let key = Keychain.read(kind) else { return }
        Keychain.check(kind, key: key) { [weak self] _, message in self?.act.notify(message) }
    }

    // MARK: 루틴·예약 직접 만들기

    func saveRoutine(name: String, request: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines), r = request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, !r.isEmpty else { return }
        var list = Routines.load()
        list.removeAll { Routines.key($0.name) == Routines.key(n) }
        list.append(Routine(name: n, request: r))
        try? Routines.save(list); reload()
    }
    func deleteRoutine(_ r: Routine) {
        var list = Routines.load(); list.removeAll { $0.name == r.name }; try? Routines.save(list); reload()
    }
    func addSchedule(text: String, at: Date, repeats: ScheduledTask.Repeat, kind: ScheduledTask.Kind) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        var when = at
        // 시각만 고른 것이니 이미 지났으면 다음 날
        while when <= Date() { when = Calendar.current.date(byAdding: .day, value: 1, to: when)! }
        var list = Schedules.load()
        list.append(ScheduledTask(at: when, repeats: repeats, kind: kind, text: t))
        try? Schedules.save(list.sorted { $0.at < $1.at }); reload()
    }
    func cancelSchedule(_ t: ScheduledTask) {
        var list = Schedules.load(); list.removeAll { $0.id == t.id }; try? Schedules.save(list); reload()
    }
}

// MARK: - 창

@MainActor
enum MainWindow {
    private static var window: NSWindow?
    /// 개발용(AIDE_OPEN_MAIN): 활성화·포커스 없이 화면 밖에 띄운다
    static var quiet = false
    static func closeForDebug() { window?.performClose(nil) }
    private(set) static var model: MainModel?

    static var isKey: Bool { window?.isKeyWindow == true }
    static var isVisible: Bool { window?.isVisible == true }

    static func show(session: SessionController, conversations: Conversations, orb: OrbModel, connections: Connections,
                     actions: MainActions, section: MainSection? = nil) {
        if let w = window, let m = model {
            if let section { m.section = section }
            m.act = actions
            m.reload()
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
            w.makeKeyAndOrderFront(nil)
            return
        }
        let m = MainModel(session: session, connections: connections)
        m.act = actions
        if let section { m.section = section }
        model = m
        let w = makeWindow(rootView: MainView(model: m, conversations: conversations, orb: orb))
        w.setFrameAutosaveName("AideMainWindow")
        if w.frame.origin == .zero || !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(w.frame) }) { w.center() }
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
            MainActor.assumeIsolated {
                model?.stopPolling()
                // 창이 없으면 다시 메뉴바 앱으로 (Dock 아이콘 숨김) — 메뉴바 아이콘을 껐으면 Dock 에 남는다
                if AideSettings.showMenuBarIcon { NSApp.setActivationPolicy(.accessory) }
            }
        }
        window = w
        m.startPolling()
        if quiet { w.setFrameOrigin(NSPoint(x: -6000, y: 200)); w.orderFrontRegardless(); return }
        NSApp.setActivationPolicy(.regular)   // 창이 떠 있는 동안은 Dock·⌘Tab 에 보인다
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    static func makeWindow<V: View>(rootView: V) -> NSWindow {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1060, height: 700),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.isMovableByWindowBackground = true
        w.isReleasedWhenClosed = false
        w.title = "Aide"
        w.appearance = NSAppearance(named: .darkAqua)
        w.backgroundColor = .black
        w.minSize = NSSize(width: 880, height: 580)
        w.contentView = NSHostingView(rootView: rootView)
        return w
    }

    /// 창이 열려 있으면 다시 읽기 (예약이 울렸을 때 등)
    static func refresh() { model?.reload() }
}

// MARK: - 색·글꼴

enum Tone {
    static let teal = Color(red: 0.33, green: 0.80, blue: 0.86)
    static let violet = Color(red: 0.56, green: 0.47, blue: 0.96)
    static let pink = Color(red: 0.96, green: 0.52, blue: 0.76)
    static let ok = Color(red: 0.36, green: 0.84, blue: 0.56)
    static let warn = Color(red: 1.0, green: 0.72, blue: 0.35)
    static let bad = Color(red: 1.0, green: 0.42, blue: 0.42)
    static var flow: LinearGradient { LinearGradient(colors: [teal, violet, pink], startPoint: .leading, endPoint: .trailing) }
    static let line = Color.white.opacity(0.08)
    static let soft = Color.white.opacity(0.62)
    static let faint = Color.white.opacity(0.38)
}

/// 뒤에 천천히 떠다니는 빛 (웹사이트 .aurora 와 같은 색)
struct Aurora: View {
    @State private var windowVisible = true
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12, paused: !windowVisible)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                let blobs: [(Color, Double, Double, Double, Double)] = [
                    (Tone.teal, 0.18, 0.12, 0.42, 0.0), (Tone.violet, 0.78, 0.18, 0.5, 2.1),
                    (Tone.pink, 0.66, 0.92, 0.45, 4.2), (Color(red: 0.25, green: 0.4, blue: 1), 0.2, 0.86, 0.38, 1.3),
                ]
                ctx.addFilter(.blur(radius: 90))
                for (c, x, y, r, ph) in blobs {
                    let cx = size.width * (x + 0.05 * sin(t * 0.07 + ph)), cy = size.height * (y + 0.05 * cos(t * 0.06 + ph))
                    let rad = min(size.width, size.height) * r
                    ctx.fill(Path(ellipseIn: CGRect(x: cx - rad, y: cy - rad, width: rad * 2, height: rad * 2)), with: .color(c.opacity(0.16)))
                }
            }
        }
        .onWindowVisibilityChange { windowVisible = $0 }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// 생각하는 중 점 3개 (15fps, 창이 안 보이면 멈춤)
private struct ThinkingDots: View {
    let label: String
    @State private var windowVisible = true
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15, paused: !windowVisible)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(Tone.flow).frame(width: 5, height: 5)
                        .opacity(0.3 + 0.7 * max(0, sin(t * 4 - Double(i) * 0.7)))
                }
                Text(label).font(.system(size: 12)).foregroundStyle(Tone.soft)
            }
        }
        .onWindowVisibilityChange { windowVisible = $0 }
    }
}

/// 유리판
struct Glass: ViewModifier {
    var radius: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .background(.ultraThinMaterial.opacity(0.55), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .background(Color.white.opacity(0.025), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }
}
extension View { func glass(_ r: CGFloat = 16) -> some View { modifier(Glass(radius: r)) } }

/// 물방울 색 버튼
struct FlowButton: View {
    let title: String
    var small = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: small ? 11.5 : 13, weight: .semibold))
                .foregroundStyle(.black.opacity(0.85))
                .padding(.horizontal, small ? 11 : 16).padding(.vertical, small ? 5 : 8)
                .background(Tone.flow, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct LineButton: View {
    let title: String
    var role: ButtonRole? = nil
    let action: () -> Void
    var body: some View {
        Button(role: role, action: action) {
            Text(title).font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(role == .destructive ? Tone.bad : Color.white.opacity(0.85))
                .padding(.horizontal, 11).padding(.vertical, 5)
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.18)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

private func eyebrow(_ s: String) -> some View {
    Text(s.uppercased()).font(.system(size: 10.5, weight: .semibold)).tracking(1.6).foregroundStyle(Tone.faint)
}

// MARK: - 전체

struct MainView: View {
    @ObservedObject var model: MainModel
    @ObservedObject var conversations: Conversations
    @ObservedObject var orb: OrbModel

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            Aurora()
            HStack(spacing: 0) {
                Sidebar(model: model, session: model.session, orb: orb)
                    .frame(width: 232)
                Rectangle().fill(Tone.line).frame(width: 1)
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(model.section.title).font(.system(size: 30, weight: .bold)).tracking(-0.6)
                        Text(model.section.subtitle).font(.system(size: 13)).foregroundStyle(Tone.soft)
                    }
                    .padding(.horizontal, 32).padding(.top, 40).padding(.bottom, 20)
                    Group {
                        switch model.section {
                        case .chat: ChatPane(model: model, session: model.session, conversations: conversations)
                        case .auto: AutomationPane(model: model)
                        case .activity: ActivityPane(model: model)
                        case .settings: SettingsPane(model: model)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .frame(minWidth: 880, minHeight: 580)
    }
}

// MARK: - 왼쪽: 살아 있는 물방울 + 이동

struct Sidebar: View {
    @ObservedObject var model: MainModel
    @ObservedObject var session: SessionController
    @ObservedObject var orb: OrbModel
    @State private var hover: MainSection?

    private var state: OrbState {
        switch session.phase {
        case .listening: return .listening
        case .thinking, .looking: return .thinking
        case .working: return .working
        case .error: return .error
        default: return .idle
        }
    }

    private var statusText: (String, Color) {
        switch session.phase {
        case .listening: return (L("듣는 중", "Listening"), Tone.teal)
        case .thinking: return (L("생각하는 중", "Thinking"), Tone.violet)
        case .looking: return (L("화면 보는 중", "Looking"), Tone.violet)
        case .working: return (L("대신 하는 중", "Working"), Tone.pink)
        case .error: return (L("문제가 있어요", "Something's wrong"), Tone.bad)
        default: return (L("기다리는 중", "Ready"), Tone.ok)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer().frame(height: 46)
            HStack(alignment: .center, spacing: 12) {
                OrbView(provider: AideSettings.provider, state: state, model: orb, size: 64)
                    .frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Aide").font(.system(size: 24, weight: .bold)).tracking(-0.5)
                    HStack(spacing: 6) {
                        Circle().fill(statusText.1).frame(width: 6, height: 6)
                            .shadow(color: statusText.1, radius: 4)
                        Text(statusText.0).font(.system(size: 11.5)).foregroundStyle(Tone.soft)
                    }
                    Text(AideSettings.provider.title + (AideSettings.model(for: AideSettings.provider).map { " · " + Provider.modelLabel($0).components(separatedBy: " (").first! } ?? ""))
                        .font(.system(size: 10.5)).foregroundStyle(Tone.faint).lineLimit(1)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 30)

            VStack(alignment: .leading, spacing: 2) {
                ForEach(MainSection.allCases, id: \.self) { s in navItem(s) }
            }
            .padding(.horizontal, 10)

            Spacer()

            VStack(alignment: .leading, spacing: 7) {
                keyHint(AideSettings.holdKey.label, AideSettings.tapToTalk ? L("짧게 또는 길게 눌러 말하기", "tap or hold to talk") : L("길게 누르고 말하기", "hold and talk"))
                keyHint(AideSettings.comboKeys.label, L("글로 묻기", "type a question"))
                if AideSettings.wakeWordEnabled { keyHint("“", L("하이 에이드”라고 부르기", "Hey Aide” to call")) }
            }
            .padding(.horizontal, 20).padding(.bottom, 14)
            Text("Aide \(Updater.shared.currentVersion)").font(.system(size: 10)).foregroundStyle(Tone.faint)
                .padding(.horizontal, 20).padding(.bottom, 16)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.white.opacity(0.02))
    }

    private func count(_ s: MainSection) -> Int? {
        switch s {
        case .auto: let n = model.routines.count + model.schedules.count; return n > 0 ? n : nil
        case .activity: return model.actions.isEmpty ? nil : model.actions.count
        default: return nil
        }
    }

    private func navItem(_ s: MainSection) -> some View {
        let on = model.section == s
        return Button { withAnimation(.easeOut(duration: 0.18)) { model.section = s } } label: {
            HStack(spacing: 10) {
                Capsule().fill(on ? AnyShapeStyle(Tone.flow) : AnyShapeStyle(Color.clear)).frame(width: 3, height: 18)
                Text(s.title).font(.system(size: 14, weight: on ? .semibold : .regular))
                    .foregroundStyle(on ? Color.white : Tone.soft)
                Spacer()
                if let n = count(s) { Text("\(n)").font(.system(size: 11).monospacedDigit()).foregroundStyle(Tone.faint) }
            }
            .padding(.vertical, 9).padding(.trailing, 10)
            .background(on ? Color.white.opacity(0.07) : hover == s ? Color.white.opacity(0.035) : .clear,
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 ? s : (hover == s ? nil : hover) }
    }

    private func keyHint(_ k: String, _ t: String) -> some View {
        HStack(spacing: 8) {
            if k == "“" {
                Text("“" + t).font(.system(size: 11)).foregroundStyle(Tone.faint)
            } else {
                Text(k).font(.system(size: 10.5, weight: .semibold))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.white.opacity(0.22)))
                    .foregroundStyle(Tone.soft)
                Text(t).font(.system(size: 11)).foregroundStyle(Tone.faint)
            }
        }
    }
}

// MARK: - 대화

struct ChatPane: View {
    @ObservedObject var model: MainModel
    @ObservedObject var session: SessionController
    @ObservedObject var conversations: Conversations
    @State private var draft = ""
    @FocusState private var focused: Bool

    private var room: ConversationStore.Room? { conversations.store.current }

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            roomList.frame(width: 236)
            VStack(spacing: 0) {
                messages
                Rectangle().fill(Tone.line).frame(height: 1)
                inputBar
            }
            .glass(18)
        }
        .padding(.horizontal, 32).padding(.bottom, 28)
    }

    private var roomList: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                eyebrow(L("대화방", "Rooms"))
                Spacer()
                Button(action: model.act.newRoom) {
                    Label(L("새 대화", "New"), systemImage: "plus").font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.plain).foregroundStyle(Tone.soft)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 3) {
                    ForEach(conversations.store.sortedRooms) { r in roomRow(r) }
                }
            }
        }
    }

    private func roomRow(_ r: ConversationStore.Room) -> some View {
        let on = r.id == conversations.store.currentId
        return Button { model.act.selectRoom(r.id) } label: {
            HStack(alignment: .top, spacing: 10) {
                if let img = LogoGlyph.image(for: r.provider) {
                    Image(nsImage: img).resizable().aspectRatio(contentMode: .fit).frame(width: 14, height: 14).opacity(on ? 1 : 0.6).padding(.top, 2)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(r.title).font(.system(size: 13, weight: on ? .semibold : .regular)).lineLimit(1)
                        .foregroundStyle(on ? .white : Tone.soft)
                    Text(r.messages.last?.text.replacingOccurrences(of: "\n", with: " ") ?? L("비어 있음", "Empty"))
                        .font(.system(size: 11)).foregroundStyle(Tone.faint).lineLimit(1)
                }
                Spacer(minLength: 0)
                Text(ChatPane.short(r.updatedAt)).font(.system(size: 10).monospacedDigit()).foregroundStyle(Tone.faint)
            }
            .padding(.horizontal, 10).padding(.vertical, 9)
            .background(on ? Color.white.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(L("이 대화 지우기", "Delete Conversation"), role: .destructive) { model.act.deleteRoom(r.id) }
        }
    }

    static func short(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = Calendar.current.isDateInToday(d) ? "HH:mm" : "M/d"
        return f.string(from: d)
    }

    private var messages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    if let room, !room.messages.isEmpty {
                        ForEach(room.messages) { m in message(m.role, m.text, m.date).id(m.id) }
                    } else if !session.isBusy {
                        emptyChat
                    }
                    if session.isBusy {
                        if room?.messages.last?.text != session.userText, !session.userText.isEmpty {
                            message(.user, session.userText, nil)
                        }
                        if !session.answerText.isEmpty { message(.assistant, session.answerText, nil) }
                        thinkingLine
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(24)
            }
            .onChange(of: room?.messages.count) { _ in withAnimation { proxy.scrollTo("bottom") } }
            .onChange(of: session.answerText) { _ in proxy.scrollTo("bottom") }
            .onChange(of: conversations.store.currentId) { _ in proxy.scrollTo("bottom") }
            .onAppear { proxy.scrollTo("bottom") }
        }
    }

    private var emptyChat: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("무엇이든 물어보거나 시켜 보세요.", "Ask anything, or tell Aide what to do."))
                .font(.system(size: 20, weight: .semibold))
            Text(L("여기서 쓰거나, 어디서든 \(AideSettings.holdKey.label) 를 길게 누르고 말하면 돼요.", "Type here, or hold \(AideSettings.holdKey.label) anywhere and talk."))
                .font(.system(size: 13)).foregroundStyle(Tone.soft)
            VStack(alignment: .leading, spacing: 8) {
                ForEach([L("다운로드 폴더를 종류별로 정리해 줘", "Sort my Downloads folder by type"),
                         L("30분 뒤에 스트레칭하라고 알려 줘", "Remind me to stretch in 30 minutes"),
                         L("이 페이지 세 줄로 요약해 줘", "Summarize this page in three lines")], id: \.self) { ex in
                    Button { draft = ex; focused = true } label: {
                        Text("“\(ex)”").font(.system(size: 13)).foregroundStyle(Tone.soft)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 6)
        }
        .padding(.top, 30)
    }

    @ViewBuilder private func message(_ role: ConversationStore.Role, _ text: String, _ date: Date?) -> some View {
        if role == .user {
            HStack {
                Spacer(minLength: 120)
                Text(text).font(.system(size: 13.5)).textSelection(.enabled)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(LinearGradient(colors: [Tone.teal.opacity(0.22), Tone.violet.opacity(0.22)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.1)))
            }
        } else {
            HStack(alignment: .top, spacing: 12) {
                Circle().fill(Tone.flow).frame(width: 7, height: 7).padding(.top, 7)
                Text(text).font(.system(size: 14)).lineSpacing(4).textSelection(.enabled)
                    .frame(maxWidth: 620, alignment: .leading)
                Spacer(minLength: 0)
            }
        }
    }

    private var thinkingLine: some View {
        let s: String = {
            switch session.phase {
            case .looking: return L("화면 보는 중…", "Looking at the screen…")
            case .working: return L("대신 하는 중…", "Working on it…")
            default: return L("생각하는 중…", "Thinking…")
            }
        }()
        return ThinkingDots(label: s)
    }

    private var inputBar: some View {
        HStack(spacing: 10) {
            TextField(L("Aide 에게 물어보거나 시키기…", "Ask or tell Aide…"), text: $draft, axis: .vertical)
                .textFieldStyle(.plain).font(.system(size: 14))
                .lineLimit(1...5)
                .focused($focused)
                .onSubmit(send)
            if session.isBusy {
                Button(action: model.act.stop) {
                    Image(systemName: "stop.fill").font(.system(size: 11)).foregroundStyle(.white)
                        .frame(width: 30, height: 30).background(Color.white.opacity(0.14), in: Circle())
                }
                .buttonStyle(.plain).help(L("멈추기", "Stop"))
            }
            Button(action: send) {
                Image(systemName: "arrow.up").font(.system(size: 13, weight: .bold)).foregroundStyle(.black.opacity(0.85))
                    .frame(width: 30, height: 30)
                    .background(draft.trimmingCharacters(in: .whitespaces).isEmpty ? AnyShapeStyle(Color.white.opacity(0.18)) : AnyShapeStyle(Tone.flow), in: Circle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.return, modifiers: .command)
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
    }

    private func send() {
        let t = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        draft = ""
        model.act.submit(t)
    }
}

// MARK: - 루틴 · 예약

struct AutomationPane: View {
    @ObservedObject var model: MainModel
    @State private var newName = ""
    @State private var newRequest = ""
    @State private var addingRoutine = false
    @State private var addingSchedule = false
    @State private var sText = ""
    @State private var sTime = Date().addingTimeInterval(3600)
    @State private var sRepeat: ScheduledTask.Repeat = .none
    @State private var sKind: ScheduledTask.Kind = .remind

    var body: some View {
        ScrollView {
            HStack(alignment: .top, spacing: 20) {
                routinesColumn
                schedulesColumn
            }
            .padding(.horizontal, 32).padding(.bottom, 32)
        }
    }

    private var routinesColumn: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                eyebrow(L("루틴", "Routines"))
                Spacer()
                LineButton(title: addingRoutine ? L("닫기", "Close") : L("+ 직접 만들기", "+ New")) { withAnimation { addingRoutine.toggle() } }
            }
            if addingRoutine {
                VStack(alignment: .leading, spacing: 10) {
                    TextField(L("부를 이름 (예: 아침 정리)", "Name (e.g. Morning cleanup)"), text: $newName).textFieldStyle(.plain)
                        .font(.system(size: 14, weight: .semibold))
                    Rectangle().fill(Tone.line).frame(height: 1)
                    TextField(L("시킬 일 전체 (예: 다운로드 폴더를 종류별로 정리하고 오늘 메일을 세 줄로 요약해 줘)", "What to do (e.g. sort Downloads by type and summarize today's email in three lines)"),
                              text: $newRequest, axis: .vertical).textFieldStyle(.plain).font(.system(size: 13)).lineLimit(2...5)
                    HStack {
                        Spacer()
                        FlowButton(title: L("저장", "Save"), small: true) {
                            model.saveRoutine(name: newName, request: newRequest); newName = ""; newRequest = ""; addingRoutine = false
                        }
                    }
                }
                .padding(16).glass(14)
            }
            if model.routines.isEmpty && !addingRoutine {
                empty(L("아직 루틴이 없어요", "No routines yet"),
                      L("일을 한 번 시킨 뒤 이렇게 말해 보세요", "After Aide does something, say"),
                      L("“방금 거 아침 정리 루틴으로 저장해”", "“Save that as the morning cleanup routine”"))
            }
            ForEach(model.routines, id: \.name) { r in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(r.name).font(.system(size: 16, weight: .semibold))
                        Spacer()
                        FlowButton(title: L("실행", "Run"), small: true) { model.act.runRoutine(r) }
                        Menu {
                            Button(L("지우기", "Delete"), role: .destructive) { model.deleteRoutine(r) }
                        } label: { Image(systemName: "ellipsis").foregroundStyle(Tone.soft).frame(width: 22, height: 22) }
                            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    }
                    Text(r.request).font(.system(size: 12.5)).foregroundStyle(Tone.soft).lineLimit(3)
                    Text(L("말하기: “\(r.name) 해 줘”", "Say: “\(r.name)”")).font(.system(size: 11)).foregroundStyle(Tone.faint)
                }
                .padding(16).glass(14)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var schedulesColumn: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                eyebrow(L("예약", "Scheduled"))
                Spacer()
                LineButton(title: addingSchedule ? L("닫기", "Close") : L("+ 직접 예약", "+ New")) { withAnimation { addingSchedule.toggle() } }
            }
            if addingSchedule {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("", selection: $sKind) {
                        Text(L("알려 주기", "Remind me")).tag(ScheduledTask.Kind.remind)
                        Text(L("일 시키기", "Do a job")).tag(ScheduledTask.Kind.task)
                    }
                    .pickerStyle(.segmented).labelsHidden()
                    TextField(sKind == .remind ? L("알릴 말 (예: 물 마시기)", "What to say (e.g. drink water)") : L("시킬 일 (예: 오늘 공부한 거 노트로 정리해 줘)", "The job (e.g. make notes of what I studied today)"),
                              text: $sText, axis: .vertical).textFieldStyle(.plain).font(.system(size: 13.5)).lineLimit(1...4)
                    HStack {
                        DatePicker("", selection: $sTime, displayedComponents: .hourAndMinute).labelsHidden().datePickerStyle(.field)
                        Picker("", selection: $sRepeat) {
                            Text(L("한 번", "Once")).tag(ScheduledTask.Repeat.none)
                            Text(L("매일", "Daily")).tag(ScheduledTask.Repeat.daily)
                            Text(L("평일", "Weekdays")).tag(ScheduledTask.Repeat.weekdays)
                            Text(L("매주", "Weekly")).tag(ScheduledTask.Repeat.weekly)
                        }
                        .labelsHidden().fixedSize()
                        Spacer()
                        FlowButton(title: L("예약", "Schedule"), small: true) {
                            model.addSchedule(text: sText, at: sTime, repeats: sRepeat, kind: sKind); sText = ""; addingSchedule = false
                        }
                    }
                }
                .padding(16).glass(14)
            }
            if model.schedules.isEmpty && !addingSchedule {
                empty(L("예약이 없어요", "Nothing scheduled"),
                      L("어디서든 이렇게 말하면 돼요", "Just say, anywhere"),
                      L("“30분 뒤에 알려 줘” · “매일 밤 11시에 오늘 한 거 정리해 줘”", "“Remind me in 30 minutes” · “Every night at 11, summarize my day”"))
            }
            ForEach(model.schedules) { t in
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Self.clock(t.at)).font(.system(size: 26, weight: .light).monospacedDigit()).tracking(-0.5)
                        Text(Self.when(t)).font(.system(size: 10.5)).foregroundStyle(Tone.faint)
                    }
                    .frame(width: 92, alignment: .leading)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(t.kind == .remind ? L("알림", "REMINDER") : L("작업", "JOB"))
                            .font(.system(size: 9.5, weight: .bold)).tracking(1)
                            .foregroundStyle(t.kind == .remind ? Tone.teal : Tone.pink)
                        Text(t.text).font(.system(size: 13.5)).lineLimit(3)
                    }
                    Spacer()
                    Button { model.cancelSchedule(t) } label: {
                        Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Tone.soft)
                            .frame(width: 22, height: 22).background(Color.white.opacity(0.07), in: Circle())
                    }
                    .buttonStyle(.plain).help(L("예약 취소", "Cancel"))
                }
                .padding(16).glass(14)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    static func clock(_ d: Date) -> String { let f = DateFormatter(); f.dateFormat = "HH:mm"; return f.string(from: d) }
    static func when(_ t: ScheduledTask) -> String {
        switch t.repeats {
        case .daily: return L("매일", "every day")
        case .weekdays: return L("평일마다", "weekdays")
        case .weekly:
            let f = DateFormatter(); f.locale = Locale(identifier: AppLanguage.current == .ko ? "ko_KR" : "en_US"); f.dateFormat = "EEEE"
            return L("매주 ", "every ") + f.string(from: t.at)
        case .none:
            if Calendar.current.isDateInToday(t.at) { return L("오늘", "today") }
            if Calendar.current.isDateInTomorrow(t.at) { return L("내일", "tomorrow") }
            let f = DateFormatter(); f.dateFormat = "M/d (E)"; f.locale = Locale(identifier: AppLanguage.current == .ko ? "ko_KR" : "en_US")
            return f.string(from: t.at)
        }
    }
}

private func empty(_ title: String, _ lead: String, _ example: String) -> some View {
    VStack(alignment: .leading, spacing: 6) {
        Text(title).font(.system(size: 14, weight: .semibold))
        Text(lead).font(.system(size: 12)).foregroundStyle(Tone.soft)
        Text(example).font(.system(size: 13, weight: .medium)).foregroundStyle(Tone.flow)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(18)
    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 4])).foregroundStyle(Color.white.opacity(0.14)))
}

// MARK: - 한 일

struct ActivityPane: View {
    @ObservedObject var model: MainModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if model.actions.isEmpty {
                    empty(L("아직 기록이 없어요", "Nothing yet"),
                          L("Aide 가 앱을 누르거나 파일을 바꾸면 여기 시간순으로 남아요.", "When Aide clicks in apps or changes files, it shows up here."),
                          L("“다운로드 폴더 정리해 줘”", "“Tidy up my Downloads folder”"))
                }
                ForEach(Array(model.actions.enumerated()), id: \.element.id) { i, r in
                    row(r, last: i == model.actions.count - 1)
                }
            }
            .padding(.horizontal, 32).padding(.bottom, 32)
            .frame(maxWidth: 860, alignment: .leading)
        }
    }

    private func row(_ r: ActionRecord, last: Bool) -> some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .trailing, spacing: 2) {
                Text(AutomationPane.clock(r.date)).font(.system(size: 15, weight: .medium).monospacedDigit())
                Text(ChatPane.short(r.date) == AutomationPane.clock(r.date) ? L("오늘", "today") : ChatPane.short(r.date))
                    .font(.system(size: 10.5)).foregroundStyle(Tone.faint)
            }
            .frame(width: 54, alignment: .trailing)
            VStack(spacing: 0) {
                Circle().fill(Tone.flow).frame(width: 9, height: 9).padding(.top, 5)
                if !last { Rectangle().fill(Tone.line).frame(width: 1).frame(maxHeight: .infinity) }
            }
            .frame(width: 9)
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(r.request).font(.system(size: 14.5, weight: .semibold)).lineLimit(2)
                    Spacer(minLength: 12)
                    LineButton(title: L("되돌리기", "Undo")) { model.act.undo(r) }
                        .help(L("AI 에게 이 일을 원래대로 돌려 달라고 부탁해요", "Ask the AI to reverse this"))
                }
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(r.actions.prefix(8).enumerated()), id: \.offset) { _, a in
                        Text(a).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(Tone.soft).lineLimit(1).truncationMode(.middle)
                    }
                    if r.actions.count > 8 {
                        Text(L("…외 \(r.actions.count - 8)개", "…and \(r.actions.count - 8) more")).font(.system(size: 11)).foregroundStyle(Tone.faint)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                if !r.answer.isEmpty {
                    Text(r.answer).font(.system(size: 12.5)).foregroundStyle(Tone.soft).lineLimit(2)
                }
            }
            .padding(.bottom, 26)
        }
    }
}

// MARK: - 설정

struct SettingsPane: View {
    @ObservedObject var model: MainModel

    var body: some View {
        let _ = model.tick
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                group(L("AI", "AI")) { aiRows }
                group(L("목소리", "Voice")) { voiceRows }
                group(L("부르는 법 · 언어", "Calling · Language")) { callRows }
                group(L("폰 연결", "Phone")) { RemoteSettingsRows(bridge: RemoteBridgeBox.shared) }
                group(L("연결 · 권한", "Connections · Permissions")) { permissionRows }
                group(L("업데이트", "Updates")) { updateRows }
            }
            .padding(.horizontal, 32).padding(.bottom, 40)
            .frame(maxWidth: 820, alignment: .leading)
        }
    }

    private func group<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            eyebrow(title)
            VStack(spacing: 0) { content() }.glass(14)
        }
    }

    private func row<C: View>(_ title: String, _ note: String? = nil, divider: Bool = true, @ViewBuilder _ control: () -> C) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 13.5, weight: .medium))
                    if let note { Text(note).font(.system(size: 11.5)).foregroundStyle(Tone.faint).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 12)
                control()
            }
            .padding(.horizontal, 18).padding(.vertical, 13)
            if divider { Rectangle().fill(Tone.line).frame(height: 1).padding(.leading, 18) }
        }
    }

    // AI

    @ViewBuilder private var aiRows: some View {
        let cur = AideSettings.provider
        HStack(spacing: 10) {
            ForEach(Provider.allCases, id: \.self) { p in providerChoice(p, selected: p == cur) }
        }
        .padding(14)
        Rectangle().fill(Tone.line).frame(height: 1).padding(.leading, 18)
        if !cur.models.isEmpty {
            row(L("모델", "Model"), L("빠를수록 답이 일찍 와요.", "Faster models answer sooner.")) {
                Picker("", selection: Binding(get: { AideSettings.model(for: cur) ?? "" }, set: { model.setModel($0) })) {
                    ForEach(cur.models, id: \.self) { Text(Provider.modelLabel($0)).tag($0) }
                }
                .labelsHidden().fixedSize()
            }
        }
        // 목록을 아직 못 받은 Codex: 모델 칸이 통째로 사라져 생각 수준이 모델처럼 보이지 않게
        else {
            row(L("모델", "Model"), L("Codex 를 한 번 쓰면 고를 수 있어요.", "Use Codex once to choose a model.")) {
                Text(L("Codex 기본", "Codex default")).font(.system(size: 12.5)).foregroundStyle(Tone.faint)
            }
        }
        row(L("생각 수준", "Thinking level"), L("높일수록 꼼꼼하지만 느려요. 보통은 low.", "Higher is more careful but slower. low is usually fine.")) {
            Picker("", selection: Binding(get: { AideSettings.effort(for: cur) }, set: { model.setEffort($0) })) {
                ForEach(cur.efforts(for: AideSettings.model(for: cur)), id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
        }
        row(L("도구", "Tools"), L("빠르게 = 화면 조작만. 웹·파일·스킬은 못 써요.", "Fast = screen control only, no web, files or skills."), divider: false) {
            Picker("", selection: Binding(get: { AideSettings.fullTools }, set: { model.setFullTools($0) })) {
                Text(L("전부 쓰기", "Everything")).tag(true)
                Text(L("빠르게", "Fast")).tag(false)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
        }
    }

    private func providerChoice(_ p: Provider, selected: Bool) -> some View {
        let installed = Connections.path(p) != nil
        let status = model.connections.status[p] ?? .unknown
        let (dot, label): (Color, String) = {
            if !installed { return (Tone.faint, L("설치 안 됨", "Not installed")) }
            switch status {
            case .ok(let s): return (Tone.ok, String(format: L("연결됨 · %.1f초", "Connected · %.1fs"), s))
            case .failed: return (Tone.bad, L("연결 실패", "Failed"))
            case .testing: return (Tone.warn, L("확인 중…", "Checking…"))
            case .unknown: return (Tone.soft, L("설치됨", "Installed"))
            }
        }()
        return Button { if installed, !selected { model.act.switchProvider(p); model.tick += 1 } } label: {
            HStack(spacing: 10) {
                Group {
                    if let img = LogoGlyph.image(for: p) { Image(nsImage: img).resizable().aspectRatio(contentMode: .fit) }
                    else { Text(String(p.title.prefix(1))).font(.system(size: 14, weight: .bold)) }
                }
                .frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.title).font(.system(size: 13.5, weight: .semibold))
                    HStack(spacing: 5) {
                        Circle().fill(dot).frame(width: 5, height: 5)
                        Text(label).font(.system(size: 10.5)).foregroundStyle(Tone.faint)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(selected ? Color.white.opacity(0.09) : Color.white.opacity(0.02), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(selected ? AnyShapeStyle(Tone.flow) : AnyShapeStyle(Color.white.opacity(0.08)), lineWidth: selected ? 1.3 : 1))
            .opacity(installed ? 1 : 0.45)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(L("연결 테스트", "Test Connection")) { model.connections.test(p) }.disabled(!installed)
        }
    }

    // 목소리

    private struct VoiceOption: Hashable { let id: String; let label: String; let enabled: Bool }

    private var voiceGroups: [(String, [VoiceOption])] {
        var g: [(String, [VoiceOption])] = []
        g.append((L("맥 목소리 (무료·즉시)", "Mac (free, instant)"),
                  VoicePicker.choices(SystemSpeaker.installed).map { VoiceOption(id: $0.identifier, label: $0.label, enabled: true) }))
        if LocalTTS.isInstalled {
            g.append((L("내장 Supertonic (무료·오프라인)", "Built-in Supertonic (free, offline)"), LocalTTS.voices.map {
                VoiceOption(id: VoiceChoice.local(voice: $0).id,
                            label: ($0.hasPrefix("F") ? L("여성 ", "Female ") : L("남성 ", "Male ")) + $0.dropFirst(), enabled: true)
            }))
        }
        let gem = Keychain.geminiKey != nil
        g.append((L("Gemini (내 키·빠름)", "Gemini (your key, fast)"), GeminiTTS.voices.map { VoiceOption(id: VoiceChoice.gemini(voice: $0).id, label: "Gemini · " + $0, enabled: gem) }))
        let oa = SystemSpeaker.openAIConfig != nil
        g.append((L("OpenAI (내 키)", "OpenAI (your key)"), OpenAITTS.voices.map { VoiceOption(id: VoiceChoice.openAI(voice: $0).id, label: "OpenAI · " + $0, enabled: oa) }))
        return g
    }

    private var currentVoiceId: String {
        if let s = SystemSpeaker.savedChoice { if case .apple = s { return SystemSpeaker.appleVoice?.identifier ?? s.id }; return s.id }
        return SystemSpeaker.appleVoice?.identifier ?? ""
    }

    @ViewBuilder private var voiceRows: some View {
        row(L("답 읽어 주기", "Read answers aloud"), L("말로 물은 것도 글로 물은 것도 소리로 읽어요. 대화 창의 스피커 버튼으로도 끌 수 있어요.", "Answers are read aloud, spoken or typed. The speaker button in the chat window also mutes it.")) {
            Toggle("", isOn: Binding(get: { AideSettings.speakAnswers }, set: { AideSettings.speakAnswers = $0; model.tick += 1 }))
                .toggleStyle(.switch).labelsHidden().tint(Tone.violet)
        }
        row(L("목소리", "Voice"), L("고르면 바로 들려줘요.", "Plays a sample when you pick.")) {
            Picker("", selection: Binding(get: { currentVoiceId }, set: { model.setVoice($0) })) {
                ForEach(voiceGroups, id: \.0) { title, opts in
                    Section(title) {
                        ForEach(opts, id: \.self) { o in Text(o.label + (o.enabled ? "" : L(" — 키 필요", " — needs key"))).tag(o.id).disabled(!o.enabled) }
                    }
                }
            }
            .labelsHidden().frame(maxWidth: 260)
        }
        row(L("음성 API 키", "Voice API keys"), L("Gemini·OpenAI 목소리를 쓸 때만. 키체인에 저장돼요.", "Only for Gemini/OpenAI voices. Stored in Keychain."), divider: false) {
            HStack(spacing: 8) {
                ForEach(VoiceKeys.Kind.allCases, id: \.self) { k in
                    LineButton(title: k.title + (Keychain.read(k) != nil ? " ✓" : "")) { model.enterKey(k) }
                }
            }
        }
    }

    // 부르기·언어

    private func hotkeyControl(_ t: HotkeyTarget, _ label: String) -> some View {
        HStack(spacing: 10) {
            Text(model.recordingHotkey == t ? L("눌러 보세요…", "Press keys…") : label)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(model.recordingHotkey == t ? 0.16 : 0.08)))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(model.recordingHotkey == t ? Tone.violet : Color.white.opacity(0.14)))
            LineButton(title: model.recordingHotkey == t ? L("취소", "Cancel") : L("바꾸기", "Change")) {
                model.recordHotkey(model.recordingHotkey == t ? nil : t)
            }
        }
    }

    @ViewBuilder private var callRows: some View {
        row(L("말하기 키", "Talk key"),
            model.recordingHotkey == .hold ? (model.hotkeyNote ?? L("길게 누를 키를 한 번 눌렀다 떼세요. 오른쪽 키를 누르면 그쪽만 써요(왼쪽은 글자 입력용으로 남음).", "Press and release the key to hold. Press a right-side key to use only that side."))
                                           : L("이 키를 길게 누른 채 말하고, 떼면 보내요. ⌃ ⌥ ⇧ ⌘ fn 중 하나.", "Hold this key and talk; release to send. One of ⌃ ⌥ ⇧ ⌘ fn.")) {
            hotkeyControl(.hold, AideSettings.holdKey.label)
        }
        row(L("짧게 눌러 계속 듣기", "Tap to keep listening"),
            L("말하기 키를 짧게 누르면 손을 떼도 들어요. 다시 누르면 보내고, Esc 는 취소예요.", "Tap the talk key to listen hands-free; tap again to send, Esc to cancel.")) {
            Toggle("", isOn: Binding(get: { AideSettings.tapToTalk }, set: { AideSettings.tapToTalk = $0; model.tick += 1 }))
                .toggleStyle(.switch).labelsHidden().tint(Tone.violet)
        }
        row(L("글로 묻기 키", "Type key"),
            model.recordingHotkey == .combo ? (model.hotkeyNote ?? L("함께 누를 키들을 눌렀다 떼세요 (두 개 이상).", "Press the keys together, then release (two or more)."))
                                            : L("함께 눌렀다 떼면 대화 창이 열려요. 한 번 더 누르면 닫혀요.", "Press together to open the chat window; again to close.")) {
            HStack(spacing: 10) {
                hotkeyControl(.combo, AideSettings.comboKeys.label)
                if AideSettings.holdKey != .standard || AideSettings.comboKeys != .standard {
                    LineButton(title: L("기본으로", "Reset")) { AideSettings.resetHotkeys(); model.recordHotkey(nil); model.tick += 1 }
                }
            }
        }
        row(L("“하이 에이드”로 부르기", "“Hey Aide” wake word"), L("켜 두면 마이크가 계속 들어요 (맥 위쪽에 주황 점).", "Keeps the mic listening (orange dot at the top of the screen).")) {
            Toggle("", isOn: Binding(get: { AideSettings.wakeWordEnabled }, set: {
                AideSettings.wakeWordEnabled = $0; model.act.wakeToggled($0); model.tick += 1
            }))
            .toggleStyle(.switch).labelsHidden().tint(Tone.violet)
        }
        row(L("이어폰으로도 부르기", "Call through earbuds"),
            L("블루투스 이어폰을 끼고 있으면 맥에서 멀리 있어도 들어요. 음악·영상이 나오면 음질을 지키려고 바로 맥 마이크로 바꿔요.",
              "With Bluetooth earbuds in, Aide hears you even away from the Mac. When music or video plays it switches to the Mac's mic to keep audio quality.")) {
            Toggle("", isOn: Binding(get: { AideSettings.earbudsWake }, set: { AideSettings.earbudsWake = $0; model.tick += 1 }))
                .toggleStyle(.switch).labelsHidden().tint(Tone.violet)
        }
        row(L("메뉴바에 아이콘 보이기", "Show in menu bar"),
            L("끄면 화면 위 상단바에서 빠지고 Dock 에 보여요. Dock 아이콘을 누르면 이 창이 열려요.",
              "When off, Aide leaves the menu bar and lives in the Dock. Click the Dock icon to open this window.")) {
            Toggle("", isOn: Binding(get: { AideSettings.showMenuBarIcon }, set: { model.act.menuBarIconToggled($0); model.tick += 1 }))
                .toggleStyle(.switch).labelsHidden().tint(Tone.violet)
        }
        row(L("언어", "Language"), L("메뉴·창·AI 답·음성 인식이 함께 바뀌어요.", "Changes menus, windows, AI answers and speech recognition."), divider: false) {
            Picker("", selection: Binding(get: { AppLanguage.chosen?.rawValue ?? "" }, set: { model.setLanguage(AppLanguage(rawValue: $0)) })) {
                Text(L("맥 설정 따르기", "Same as Mac")).tag("")
                ForEach(AppLanguage.allCases, id: \.self) { Text($0.title).tag($0.rawValue) }
            }
            .labelsHidden().fixedSize()
        }
    }

    // 권한

    private func state(_ ok: Bool, _ okText: String = L("허용됨", "Allowed"), _ noText: String = L("필요해요", "Needed")) -> some View {
        HStack(spacing: 6) {
            Circle().fill(ok ? Tone.ok : Tone.warn).frame(width: 6, height: 6).shadow(color: ok ? Tone.ok : Tone.warn, radius: 3)
            Text(ok ? okText : noText).font(.system(size: 11.5)).foregroundStyle(ok ? Tone.soft : Tone.warn)
        }
    }

    @ViewBuilder private var permissionRows: some View {
        row(L("마이크 · 음성 인식", "Microphone · Speech"), L("말로 물을 때", "To ask by voice")) {
            HStack(spacing: 10) {
                state(Permissions.microphone && Permissions.speech)
                if !(Permissions.microphone && Permissions.speech) { LineButton(title: L("열기", "Open")) { Onboarding.openPrivacy("Privacy_Microphone") } }
            }
        }
        row(L("손쉬운 사용", "Accessibility"), L("⌥ 키 감지, 접근성으로 앱 읽고 누르기", "Option key, reading and controlling apps via Accessibility")) {
            HStack(spacing: 10) {
                state(Permissions.accessibility)
                if !Permissions.accessibility { LineButton(title: L("열기", "Open")) { Onboarding.openPrivacy("Privacy_Accessibility") } }
            }
        }
        row(L("화면 기록 (선택)", "Screen Recording (optional)"), L("사진·차트 캡처, 화면 글자 위에 그림 그리기", "Screenshots for visuals and drawing on screen text")) {
            HStack(spacing: 10) {
                state(Permissions.screenRecording, L("허용됨", "Allowed"), L("꺼짐 (선택)", "Off (optional)"))
                if !Permissions.screenRecording {
                    LineButton(title: L("열기", "Open")) {
                        Permissions.requestScreenRecording()
                        Onboarding.openPrivacy("Privacy_ScreenCapture")
                    }
                }
            }
        }
        row(L("Chrome 확장", "Chrome extension"), L("웹페이지를 마우스 없이 빠르게", "Fast web pages without the mouse")) {
            HStack(spacing: 10) {
                state(ChromeHub.shared.extensionConnected, L("연결됨", "Connected"),
                      ChromeExtensionInstaller.isInstalled ? L("연결 안 됨", "Not connected") : L("설치 안 됨", "Not installed"))
                LineButton(title: ChromeExtensionInstaller.isInstalled ? L("다시 설치", "Reinstall") : L("설치", "Install")) { ChromeExtensionInstaller.install() }
            }
        }
        row(L("설정 도우미", "Setup guide"), L("처음 설정을 처음부터 다시 따라가기", "Walk through setup again"), divider: false) {
            LineButton(title: L("열기", "Open")) { model.act.setupGuide() }
        }
    }

    // 업데이트

    @ViewBuilder private var updateRows: some View {
        let up = Updater.shared
        row("Aide \(up.currentVersion)", {
            switch up.state {
            case .available(let r), .ready(let r): return L("새 버전 \(r.version) 이 있어요", "Version \(r.version) is available")
            case .downloading(let r): return L("\(r.version) 받는 중…", "Downloading \(r.version)…")
            case .checking: return L("확인 중…", "Checking…")
            case .failed(let m): return m
            case .idle: return L("최신이에요", "Up to date")
            }
        }()) {
            switch up.state {
            case .available, .ready: FlowButton(title: L("설치", "Install"), small: true) { up.installFromMenu() }
            default: LineButton(title: L("확인", "Check")) { up.check(userInitiated: true) }
            }
        }
        row(L("자동으로 업데이트", "Update automatically"), L("안 쓰고 있을 때 바꿔 끼우고 다시 켜요.", "Installs when you're not using Aide."), divider: false) {
            Toggle("", isOn: Binding(get: { AideSettings.autoUpdate }, set: { AideSettings.autoUpdate = $0; model.tick += 1 }))
                .toggleStyle(.switch).labelsHidden().tint(Tone.violet)
        }
    }
}

// MARK: - 개발 확인용: 화면에 띄우지 않고 그림으로 (Aide --render-main out.png [chat|auto|activity|settings] [ko|en])

@MainActor
enum MainSnapshot {
    static func run(_ args: [String]) -> Never {
        guard let i = args.firstIndex(of: "--render-main"), args.count > i + 1 else { print("사용법: --render-main out.png [section] [ko|en]"); exit(2) }
        if args.count > i + 3, let l = AppLanguage(rawValue: args[i + 3]) { AppLanguage.chosen = l }
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let session = SessionController(makeBackend: { BackendFactory.make(AideSettings.provider) }, speaker: SystemSpeaker(), speakAnswers: { false })
        let m = MainModel(session: session, connections: Connections())
        if args.count > i + 2, let s = MainSection(rawValue: args[i + 2]) { m.section = s }
        if args.contains("--sample") {   // 보기용 예시 (파일은 안 건드림)
            let now = Date()
            m.routines = [Routine(name: L("아침 정리", "Morning cleanup"), request: L("다운로드 폴더를 종류별로 정리하고 오늘 받은 메일을 세 줄로 요약해 줘", "Sort Downloads by type and summarize today's email in three lines")),
                          Routine(name: L("공부 마무리", "Wrap up study"), request: L("오늘 연 PDF 와 노트를 보고 공부한 내용을 마크다운 노트로 정리해 줘", "Turn today's PDFs and notes into a markdown study note"))]
            m.schedules = [ScheduledTask(id: "a", at: now.addingTimeInterval(1800), kind: .remind, text: L("물 마시고 스트레칭하기", "Drink water and stretch")),
                           ScheduledTask(id: "b", at: now.addingTimeInterval(8 * 3600), repeats: .daily, kind: .task, text: L("오늘 공부한 거 노트로 정리해 줘", "Make a note of what I studied today"))]
            m.actions = [ActionRecord(date: now.addingTimeInterval(-600), request: L("다운로드 폴더 종류별로 정리해 줘", "Sort my Downloads by type"),
                                      actions: ["Bash — mkdir -p ~/Downloads/{Docs,Images,Archives}", "Bash — mv ~/Downloads/*.pdf ~/Downloads/Docs/", "Bash — mv ~/Downloads/*.png ~/Downloads/Images/"],
                                      answer: L("PDF 12개, 사진 31개, 압축 파일 4개를 폴더별로 옮겼어요.", "Moved 12 PDFs, 31 images and 4 archives into folders.")),
                         ActionRecord(date: now.addingTimeInterval(-5400), request: L("이 메일에 내일 3시 괜찮다고 답장 써 줘", "Reply that 3pm tomorrow works"),
                                      actions: [L("click — 답장", "click — Reply"), L("type_text — 네, 내일 3시 괜찮습니다.", "type_text — Sure, 3pm tomorrow works.")],
                                      answer: L("답장 칸에 써 두었어요. 보내기는 누르지 않았어요.", "Drafted it. I didn't press Send."))]
        }
        let w = MainWindow.makeWindow(rootView: MainView(model: m, conversations: Conversations(), orb: OrbModel()))
        if args.contains("--tall") { w.setContentSize(NSSize(width: 1060, height: 1500)) }
        w.setFrameOrigin(NSPoint(x: -6000, y: -6000))
        w.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(2))
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = ["-x", "-o", "-l", String(w.windowNumber), args[i + 1]]
        try? p.run(); p.waitUntilExit()
        print("저장: \(args[i + 1])")
        exit(0)
    }
}
