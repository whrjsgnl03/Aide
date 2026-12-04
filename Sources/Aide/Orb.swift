import SwiftUI
import AideCore

/// 음성 모드 로고의 상태
enum OrbState: Equatable { case idle, listening, thinking, working, speaking, error }

/// 로고 애니메이션에 쓰는 실시간 값 (마이크 크기 등)
final class OrbModel: ObservableObject {
    @Published var level: CGFloat = 0          // 0…1 마이크 소리 크기
    var isSpeaking: () -> Bool = { false }

    /// 오디오 스레드에서 와도 되게 메인으로 넘긴다. 부드럽게 따라가도록 섞는다.
    func setLevel(_ v: CGFloat) {
        DispatchQueue.main.async { self.level = self.level * 0.6 + min(1, v) * 0.4 }
    }
}

/// AI 로고 (상태에 따라 움직임)
struct OrbView: View {
    let provider: Provider
    let state: OrbState
    @ObservedObject var model: OrbModel
    var size: CGFloat = 76

    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let st = effectiveState
            Canvas { ctx, sz in
                let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
                drawHalo(&ctx, c, sz, t, st)
                switch provider {
                case .claude: drawClaude(&ctx, c, sz, t, st)
                case .agy: drawGemini(&ctx, c, sz, t, st)
                case .codex: drawCodex(&ctx, c, sz, t, st)
                }
            }
        }
        .frame(width: size, height: size)
    }

    private var effectiveState: OrbState {
        if state == .idle, model.isSpeaking() { return .speaking }
        return state
    }

    // MARK: 공통

    /// 상태별 움직임 세기: (회전 속도, 맥박 크기)
    private func motion(_ st: OrbState, _ t: Double) -> (spin: Double, pulse: CGFloat) {
        switch st {
        case .idle: return (0.15, 0.04 * CGFloat(sin(t * 1.6)))                       // 숨쉬기
        case .listening: return (0.25, 0.05 + model.level * 0.35)                     // 목소리에 출렁
        case .thinking: return (1.1, 0.05 * CGFloat(sin(t * 3)))                      // 천천히 돈다
        case .working: return (2.6, 0.08 * CGFloat(sin(t * 6)))                       // 빠르게 돈다
        case .speaking: return (0.4, 0.10 * CGFloat(abs(sin(t * 5.2)) + abs(sin(t * 3.1))) * 0.6) // 말하듯 두근
        case .error: return (0, 0.03 * CGFloat(sin(t * 10)))
        }
    }

    private func haloColor(_ st: OrbState) -> Color {
        switch st {
        case .working: return .orange
        case .error: return .red
        default:
            switch provider {
            case .claude: return Color(red: 0.85, green: 0.47, blue: 0.34)
            case .agy: return Color(red: 0.45, green: 0.5, blue: 0.95)
            case .codex: return .white
            }
        }
    }

    private func drawHalo(_ ctx: inout GraphicsContext, _ c: CGPoint, _ sz: CGSize, _ t: Double, _ st: OrbState) {
        let m = motion(st, t)
        let r = sz.width * 0.46
        // 어두운 원판
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                 with: .color(Color(white: 0.08, opacity: 0.88)))
        // 빛 고리 (상태에 따라 밝기·크기 변화)
        let glow = 0.35 + Double(max(0, m.pulse)) * 1.6
        let gr = r * (1 + max(0, m.pulse) * 0.25)
        ctx.stroke(Path(ellipseIn: CGRect(x: c.x - gr, y: c.y - gr, width: gr * 2, height: gr * 2)),
                   with: .color(haloColor(st).opacity(min(0.9, glow))), lineWidth: 2)
        if st == .listening || st == .speaking {
            // 퍼져 나가는 물결
            let wave = CGFloat((t * 0.9).truncatingRemainder(dividingBy: 1))
            let wr = r * (1 + wave * 0.35)
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - wr, y: c.y - wr, width: wr * 2, height: wr * 2)),
                       with: .color(haloColor(st).opacity(Double(1 - wave) * 0.5)), lineWidth: 1.5)
        }
    }

    // MARK: Claude — 주황 별빛 (가늘어지는 광선)

    private func drawClaude(_ ctx: inout GraphicsContext, _ c: CGPoint, _ sz: CGSize, _ t: Double, _ st: OrbState) {
        let m = motion(st, t)
        let base = sz.width * 0.30 * (1 + m.pulse * 0.6)
        let rays = 12
        let rot = t * m.spin
        let color = Color(red: 0.85, green: 0.47, blue: 0.34)
        for i in 0..<rays {
            let a = rot + Double(i) / Double(rays) * 2 * .pi
            // 광선마다 길이가 조금씩 다르게 흔들린다
            let wobble = CGFloat(sin(t * 4 + Double(i) * 1.7)) * (st == .idle ? 0.05 : 0.14)
            let len = base * (0.78 + (i % 2 == 0 ? 0.22 : 0) + wobble)
            let w = sz.width * 0.045
            var p = Path()
            let tip = CGPoint(x: c.x + cos(a) * len, y: c.y + sin(a) * len)
            let side = CGPoint(x: cos(a + .pi / 2) * w, y: sin(a + .pi / 2) * w)
            p.move(to: CGPoint(x: c.x + side.x, y: c.y + side.y))
            p.addLine(to: tip)
            p.addLine(to: CGPoint(x: c.x - side.x, y: c.y - side.y))
            p.closeSubpath()
            ctx.fill(p, with: .color(color))
        }
        let core = sz.width * 0.06
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - core, y: c.y - core, width: core * 2, height: core * 2)), with: .color(color))
    }

    // MARK: Gemini — 파랑·보라 반짝이 별 (4갈래)

    private func drawGemini(_ ctx: inout GraphicsContext, _ c: CGPoint, _ sz: CGSize, _ t: Double, _ st: OrbState) {
        let m = motion(st, t)
        let r = sz.width * 0.30 * (1 + m.pulse * 0.6)
        let rot = t * m.spin * 0.6
        func star(_ r: CGFloat, _ rot: Double) -> Path {
            var p = Path()
            for k in 0..<4 {
                let a = rot + Double(k) * .pi / 2 - .pi / 2
                let tip = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
                let next = rot + Double(k + 1) * .pi / 2 - .pi / 2
                let nextTip = CGPoint(x: c.x + cos(next) * r, y: c.y + sin(next) * r)
                if k == 0 { p.move(to: tip) }
                // 가운데로 오목하게 휘는 변
                p.addQuadCurve(to: nextTip, control: CGPoint(x: c.x + (tip.x - c.x + nextTip.x - c.x) * 0.06,
                                                               y: c.y + (tip.y - c.y + nextTip.y - c.y) * 0.06))
            }
            p.closeSubpath()
            return p
        }
        let hue = t * 0.35   // 색이 천천히 흐른다
        let g = Gradient(colors: [
            Color(red: 0.28, green: 0.59, blue: 0.89), Color(red: 0.57, green: 0.47, blue: 0.78),
            Color(red: 0.79, green: 0.4, blue: 0.45), Color(red: 0.28, green: 0.59, blue: 0.89),
        ])
        ctx.fill(star(r, rot), with: .conicGradient(g, center: c, angle: .radians(hue)))
        // 생각/말하는 중에는 작은 별이 궤도를 돈다
        if st != .idle && st != .error {
            for k in 0..<3 {
                let a = t * (1.2 + Double(k) * 0.4) + Double(k) * 2.1
                let orbit = r * 1.18
                let sp = CGPoint(x: c.x + cos(a) * orbit, y: c.y + sin(a) * orbit)
                let sr = sz.width * 0.035 * (1 + 0.5 * CGFloat(sin(t * 5 + Double(k))))
                ctx.fill(Path(ellipseIn: CGRect(x: sp.x - sr, y: sp.y - sr, width: sr * 2, height: sr * 2)),
                         with: .color(.white.opacity(0.85)))
            }
        }
    }

    // MARK: Codex — 육각 꽃 매듭 (6개의 둥근 고리)

    private func drawCodex(_ ctx: inout GraphicsContext, _ c: CGPoint, _ sz: CGSize, _ t: Double, _ st: OrbState) {
        let m = motion(st, t)
        let s = sz.width * 0.19 * (1 + m.pulse * 0.6)
        let rot = t * m.spin * 0.5
        for k in 0..<6 {
            let a = rot + Double(k) * .pi / 3
            var inner = ctx
            inner.translateBy(x: c.x, y: c.y)
            inner.rotate(by: .radians(a))
            let rect = CGRect(x: -s * 0.35, y: -s * 1.25, width: s * 0.95, height: s * 1.6)
            inner.stroke(Path(roundedRect: rect, cornerRadius: s * 0.45),
                         with: .color(.white.opacity(0.92)), lineWidth: sz.width * 0.03)
        }
    }
}

/// 음성 모드 화면: 로고 + (듣는 중 받아쓰기 / 오류) 한 줄
struct VoiceView: View {
    @ObservedObject var session: SessionController
    @ObservedObject var orb: OrbModel
    var provider: () -> Provider
    var onTap: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            Button(action: onTap) {
                OrbView(provider: provider(), state: state, model: orb).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("눌러서 대화 창 열기")
            .accessibilityLabel("\(provider().title) 대화 창 열기")
            if let caption {
                Text(caption)
                    .font(.system(size: 12)).foregroundStyle(isError ? .red : .secondary)
                    .lineLimit(2).multilineTextAlignment(.center)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(.ultraThinMaterial, in: Capsule())
                    .frame(maxWidth: 420)
            }
        }
        .padding(8)
        .fixedSize()
    }

    private var isError: Bool { if case .error = session.phase { return true }; return false }

    private var state: OrbState {
        switch session.phase {
        case .listening: return .listening
        case .thinking, .looking: return .thinking
        case .working: return .working
        case .error: return .error
        case .answered, .hidden, .typing: return .idle   // 말하는 중이면 OrbView 가 speaking 으로 바꾼다
        }
    }

    private var caption: String? {
        if session.isNotice, session.phase == .answered { return session.answerText }
        switch session.phase {
        case .listening: return session.userText.isEmpty ? "듣는 중…" : session.userText
        case .error(let m): return m
        default: return nil
        }
    }
}
