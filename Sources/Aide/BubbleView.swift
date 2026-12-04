import SwiftUI
import AideCore

struct BubbleView: View {
    @ObservedObject var session: SessionController
    var notice: String?
    var onSubmit: (String) -> Void = { _ in }
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if session.phase == .typing {
                HStack(spacing: 6) {
                    Image(systemName: "keyboard").font(.system(size: 11)).foregroundStyle(.secondary)
                    TextField("물어보거나 시키기… (Enter 보내기 · Esc 닫기)", text: $draft)
                        .textFieldStyle(.plain).font(.system(size: 14))
                        .focused($focused)
                        .onSubmit { let t = draft; draft = ""; onSubmit(t) }
                }
                .onAppear { draft = ""; DispatchQueue.main.async { focused = true } }
            } else if !session.userText.isEmpty || session.phase == .listening {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "mic.fill").font(.system(size: 11)).foregroundStyle(.secondary)
                        .padding(.top, 2)
                    Text(session.userText.isEmpty ? "듣는 중…" : session.userText)
                        .font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            if !session.answerText.isEmpty {
                ScrollView {
                    Text(session.answerText)
                        .font(.system(size: 14)).frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 96)
                .fixedSize(horizontal: false, vertical: true)
            }
            if let status = statusLine {
                HStack(spacing: 6) {
                    Circle().fill(statusColor).frame(width: 6, height: 6)
                    Text(status).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(width: 420, alignment: .leading)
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
