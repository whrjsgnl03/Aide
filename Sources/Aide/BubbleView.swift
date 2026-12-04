import SwiftUI
import AideCore

struct BubbleView: View {
    @ObservedObject var session: SessionController
    var notice: String?
    var onSubmit: (String) -> Void = { _ in }
    var onClose: () -> Void = {}
    var onDragChanged: (CGSize) -> Void = { _ in }
    var onDragEnded: () -> Void = {}
    @State private var draft = ""
    @FocusState private var focused: Bool

    static let width: CGFloat = 600
    static let answerMaxHeight: CGFloat = 360

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if session.textMode {
                HStack {
                    // 이 막대를 잡고 끌면 창이 옮겨진다
                    HStack(spacing: 6) {
                        Image(systemName: "line.3.horizontal").font(.system(size: 10)).foregroundStyle(.tertiary)
                        Text("Aide").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                        .onChanged { v in onDragChanged(v.translation) }
                        .onEnded { _ in onDragEnded() })
                    .onHover { inside in if inside { NSCursor.openHand.push() } else { NSCursor.pop() } }
                    Button(action: onClose) {
                        Image(systemName: "xmark").font(.system(size: 11, weight: .semibold))
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("닫기")
                }
            }
            if !session.userText.isEmpty || session.phase == .listening {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: session.textMode && session.phase != .listening ? "keyboard" : "mic.fill")
                        .font(.system(size: 11)).foregroundStyle(.secondary).padding(.top, 2)
                    Text(session.userText.isEmpty ? "듣는 중…" : session.userText)
                        .font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(3)
                        .textSelection(.enabled)
                }
            }
            if !session.answerText.isEmpty {
                ScrollView {
                    Text(session.answerText)
                        .font(.system(size: 14)).lineSpacing(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: Self.answerMaxHeight)
                .fixedSize(horizontal: false, vertical: true)
            }
            if let status = statusLine {
                HStack(spacing: 6) {
                    Circle().fill(statusColor).frame(width: 6, height: 6)
                    Text(status).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            if session.textMode && session.phase != .listening {
                HStack(spacing: 6) {
                    Image(systemName: "keyboard").font(.system(size: 11)).foregroundStyle(.secondary)
                    TextField(session.answerText.isEmpty ? "물어보거나 시키기… (Enter 보내기 · ✕ 닫기)" : "이어서 물어보기… (Enter)",
                              text: $draft)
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
                .padding(.top, 2)
                .onAppear { DispatchQueue.main.async { focused = true } }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(width: Self.width, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.08)))
    }

    private var statusLine: String? {
        if let notice { return notice }
        switch session.phase {
        case .listening, .typing: return nil
        case .thinking: return "생각하는 중…"
        case .looking: return "화면 보는 중…"
        case .working: return "조작 중 · Esc로 멈추기"
        case .error(let m): return m
        case .answered, .hidden: return nil
        }
    }
    private var statusColor: Color {
        switch session.phase {
        case .error: return .red
        case .working: return .orange
        default: return .secondary
        }
    }
}
