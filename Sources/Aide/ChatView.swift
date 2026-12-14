import SwiftUI
import AideCore

/// 대화방 저장소를 화면과 묶는 모델
final class Conversations: ObservableObject {
    @Published private(set) var store: ConversationStore

    init() {
        store = (try? ConversationStore.load()) ?? ConversationStore()
    }

    func update(_ change: (inout ConversationStore) -> Void) {
        change(&store)
        try? store.save()
    }
}

/// 텍스트 모드 창: 대화방 목록 + 현재 방의 대화 + 입력칸
struct ChatView: View {
    @ObservedObject var session: SessionController
    @ObservedObject var conversations: Conversations
    @ObservedObject var orb: OrbModel
    var onSubmit: (String) -> Void
    var onClose: () -> Void
    var onMinimize: () -> Void = {}
    var onDragChanged: (CGSize) -> Void
    var onDragEnded: () -> Void
    var onSelectRoom: (UUID) -> Void
    var onNewRoom: () -> Void
    var onMuteChanged: (Bool) -> Void = { _ in }
    @State private var muted = !AideSettings.speakAnswers
    var onDeleteRoom: (UUID) -> Void
    var onRelayout: () -> Void = {}

    @State private var draft = ""
    @State private var showRooms = false
    /// 접힘: 마지막 질문·답 몇 줄 + 입력칸만 (마지막 선택을 기억)
    @AppStorage("chatCompact") private var compact = false
    @FocusState private var focused: Bool

    static let chatWidth: CGFloat = 600
    static let listWidth: CGFloat = 210
    static let height: CGFloat = 460
    /// 사용자가 모서리를 끌어 바꾼 크기 (기억)
    @AppStorage("chatWidth") private var chatW: Double = 600
    @AppStorage("chatHeight") private var chatH: Double = 460
    @State private var resizeStart: (w: Double, h: Double, mouse: NSPoint)?
    var onResizeBegan: () -> Void = {}

    private var room: ConversationStore.Room? { conversations.store.current }
    private var provider: Provider { room?.provider ?? AideSettings.provider }

    var body: some View {
        Group { if compact { compactBody } else { fullBody } }
            .overlay(alignment: .bottomTrailing) { resizeGrip }
    }

    // MARK: 크기 조절 (오른쪽 아래 모서리 끌기)

    private var resizeGrip: some View {
        Canvas { ctx, size in
            for i in 0..<3 {
                let o = CGFloat(i) * 4 + 3
                var p = Path()
                p.move(to: CGPoint(x: size.width - o, y: size.height - 2))
                p.addLine(to: CGPoint(x: size.width - 2, y: size.height - o))
                ctx.stroke(p, with: .color(.secondary.opacity(0.6)), lineWidth: 1)
            }
        }
        .frame(width: 16, height: 16)
        .padding(4)
        .contentShape(Rectangle())
        .help(L("끌어서 창 크기 바꾸기", "Drag to resize"))
        .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { _ in
                let m = NSEvent.mouseLocation
                if resizeStart == nil { resizeStart = (chatW, chatH, m); onResizeBegan() }
                guard let s = resizeStart else { return }
                chatW = min(1400, max(380, s.w + Double(m.x - s.mouse.x)))
                if !compact { chatH = min(1100, max(260, s.h + Double(s.mouse.y - m.y))) }   // 화면 좌표는 위가 +
                onRelayout()
            }
            .onEnded { _ in resizeStart = nil })
    }

    // MARK: 접힌 창

    private var lastUser: String? {
        if session.isBusy || session.phase == .listening, !session.userText.isEmpty { return session.userText }
        return room?.messages.last(where: { $0.role == .user })?.text
    }
    private var lastAnswer: String? {
        if session.isBusy { return session.answerText.isEmpty ? nil : session.answerText }
        return room?.messages.last(where: { $0.role == .assistant })?.text
    }

    private var compactBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if let u = lastUser {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "person.fill").font(.system(size: 10)).foregroundStyle(.secondary).padding(.top, 2)
                    Text(u).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(2).textSelection(.enabled)
                }
            }
            if let a = lastAnswer {
                ScrollView {
                    Text(a).font(.system(size: 14)).lineSpacing(3).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 130)
                .fixedSize(horizontal: false, vertical: true)
            }
            status
            input
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(width: CGFloat(chatW), alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.08)))
    }

    // MARK: 펼친 창

    private var fullBody: some View {
        HStack(spacing: 0) {
            if showRooms {
                roomList
                Divider().opacity(0.4)
            }
            VStack(alignment: .leading, spacing: 8) {
                header
                messages
                status
                input
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(width: CGFloat(chatW), height: CGFloat(chatH))
        }
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.08)))
    }

    // MARK: 머리 (끌어서 옮기기, 목록, 새 대화, 닫기)

    private var header: some View {
        HStack(spacing: 8) {
            if !compact {
                Button { showRooms.toggle(); onRelayout() } label: {
                    Image(systemName: "sidebar.left").font(.system(size: 12))
                }
                .buttonStyle(.plain).foregroundStyle(showRooms ? .primary : .secondary).help(L("대화 목록", "Conversations"))
            }

            HStack(spacing: 6) {
                OrbView(provider: provider, state: .idle, model: orb, size: 22)
                Text(room?.title ?? ConversationStore.Room.untitled).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                Text(provider.title).font(.system(size: 10)).foregroundStyle(.tertiary)
                Spacer()
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { onDragChanged($0.translation) }
                .onEnded { _ in onDragEnded() })

            Button {
                muted.toggle()
                onMuteChanged(muted)
            } label: {
                Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill").font(.system(size: 12))
                    .frame(width: 16)
            }
            .buttonStyle(.plain).foregroundStyle(muted ? Color.orange : Color.secondary)
            .help(muted ? L("소리 켜기 (답을 읽어 줘요)", "Unmute (read answers aloud)") : L("음소거 (답을 읽지 않아요)", "Mute (don't read answers)"))
            .onAppear { muted = !AideSettings.speakAnswers }
            Button(action: onNewRoom) { Image(systemName: "square.and.pencil").font(.system(size: 12)) }
                .buttonStyle(.plain).foregroundStyle(.secondary).help(L("새 대화", "New conversation"))
            Button {
                compact.toggle()
                if compact { showRooms = false }
                onRelayout()
            } label: {
                Image(systemName: compact ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left")
                    .font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(.plain).foregroundStyle(.secondary)
            .help(compact ? L("펼치기 (대화 전체·목록)", "Expand (full conversation & list)") : L("접기 (마지막 대화 + 입력칸)", "Collapse (last message + input)"))
            .accessibilityLabel(compact ? L("펼치기", "Expand") : L("접기", "Collapse"))
            Button(action: onMinimize) {
                Image(systemName: "minus").font(.system(size: 12, weight: .semibold)).frame(width: 22, height: 22).contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundStyle(.secondary)
            .help(L("물방울로 줄이기 (하던 일은 계속, 물방울을 누르면 다시 열림)", "Minimize to the orb (work continues; click the orb to reopen)"))
            .accessibilityLabel(L("물방울로 줄이기", "Minimize to orb"))
            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).frame(width: 22, height: 22).contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundStyle(.secondary).help(L("닫기", "Close"))
        }
    }

    // MARK: 대화

    private var messages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if let room, !room.messages.isEmpty {
                        ForEach(room.messages) { m in bubble(m.role, m.text).id(m.id) }
                    } else if !session.isBusy {
                        Text(L("물어보거나 시켜 보세요. 말로 하려면 \(AideSettings.holdKey.label) 를 길게 누르세요.", "Ask or tell me to do something. Hold \(AideSettings.holdKey.label) to talk."))
                            .font(.system(size: 13)).foregroundStyle(.tertiary).padding(.top, 8)
                    }
                    // 지금 만들어지는 답 (끝나면 기록으로 옮겨진다)
                    if session.isBusy && !session.answerText.isEmpty {
                        bubble(.assistant, session.answerText).id("live")
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
            }
            .onChange(of: room?.messages.count) { _ in withAnimation { proxy.scrollTo("bottom") } }
            .onChange(of: session.answerText) { _ in proxy.scrollTo("bottom") }
            .onChange(of: conversations.store.currentId) { _ in proxy.scrollTo("bottom") }
            .onAppear { proxy.scrollTo("bottom") }
        }
    }

    @ViewBuilder private func bubble(_ role: ConversationStore.Role, _ text: String) -> some View {
        if role == .user {
            HStack {
                Spacer(minLength: 60)
                Text(text).font(.system(size: 13)).textSelection(.enabled)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            }
        } else {
            Text(text).font(.system(size: 14)).lineSpacing(3).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var status: some View {
        let s: String? = {
            switch session.phase {
            case .thinking: return L("생각하는 중…", "Thinking…")
            case .looking: return L("화면 보는 중…", "Looking at the screen…")
            case .working: return L("조작 중 · Esc로 멈추기", "Working · Esc to stop")
            case .listening: return session.userText.isEmpty ? L("듣는 중…", "Listening…") : "🎙 " + session.userText
            case .error(let m): return m
            default: return nil
            }
        }()
        if let s {
            HStack(spacing: 6) {
                Circle().fill(isError ? Color.red : Color.secondary).frame(width: 6, height: 6)
                Text(s).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
            }
        }
    }

    private var isError: Bool { if case .error = session.phase { return true }; return false }

    private var input: some View {
        HStack(spacing: 6) {
            Image(systemName: "keyboard").font(.system(size: 11)).foregroundStyle(.secondary)
            TextField(L("물어보거나 시키기… (Enter 보내기)", "Ask or tell me… (Enter to send)"), text: $draft)
                .textFieldStyle(.plain).font(.system(size: 14))
                .focused($focused)
                .onSubmit {
                    let t = draft
                    guard !t.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                    draft = ""
                    onSubmit(t)
                    DispatchQueue.main.async { focused = true }
                }
        }
        .padding(8)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
        .onAppear { DispatchQueue.main.async { focused = true } }
    }

    // MARK: 대화방 목록

    private var roomList: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L("대화 목록", "Conversations")).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                .padding(.horizontal, 10).padding(.top, 14).padding(.bottom, 4)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(conversations.store.sortedRooms) { r in
                        let selected = r.id == conversations.store.currentId
                        Button { onSelectRoom(r.id) } label: {
                        HStack(spacing: 6) {
                            OrbView(provider: r.provider, state: .idle, model: orb, size: 18)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(r.title).font(.system(size: 12)).lineLimit(1)
                                Text(Self.dateText(r.updatedAt)).font(.system(size: 10)).foregroundStyle(.tertiary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .background(selected ? Color.white.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L("\(r.provider.title) 대화: \(r.title)", "\(r.provider.title) conversation: \(r.title)"))
                        .contextMenu { Button(L("이 대화 지우기", "Delete this conversation"), role: .destructive) { onDeleteRoom(r.id) } }
                    }
                }
                .padding(.horizontal, 6)
            }
        }
        .frame(width: Self.listWidth, height: CGFloat(chatH))
    }

    static func dateText(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.dateFormat = Calendar.current.isDateInToday(d) ? "a h:mm" : L("M월 d일", "MMM d")
        return f.string(from: d)
    }
}

/// 말풍선 창의 내용: 텍스트 모드면 채팅, 아니면 움직이는 로고
struct BubbleView: View {
    @ObservedObject var session: SessionController
    @ObservedObject var conversations: Conversations
    @ObservedObject var orb: OrbModel
    let actions: BubbleActions

    var body: some View {
        if session.textMode {
            ChatView(session: session, conversations: conversations, orb: orb,
                     onSubmit: actions.submit, onClose: actions.close, onMinimize: actions.minimize,
                     onDragChanged: actions.dragChanged, onDragEnded: actions.dragEnded,
                     onSelectRoom: actions.selectRoom, onNewRoom: actions.newRoom, onMuteChanged: actions.muteChanged,
                     onDeleteRoom: actions.deleteRoom, onRelayout: actions.relayout, onResizeBegan: actions.resizeBegan)
        } else {
            VoiceView(session: session, orb: orb,
                      provider: { conversations.store.current?.provider ?? AideSettings.provider },
                      onTap: actions.openChat)
        }
    }
}

struct BubbleActions {
    var submit: (String) -> Void
    var close: () -> Void
    var dragChanged: (CGSize) -> Void
    var dragEnded: () -> Void
    var selectRoom: (UUID) -> Void
    var newRoom: () -> Void
    var deleteRoom: (UUID) -> Void
    var openChat: () -> Void
    var relayout: () -> Void
    var muteChanged: (Bool) -> Void = { _ in }
    var minimize: () -> Void = {}
    var resizeBegan: () -> Void = {}
}
