import SwiftUI
import AideCore

/// 음성 모드 로고의 상태
enum OrbState: Equatable { case idle, listening, thinking, working, speaking, error }

/// 로고 애니메이션에 쓰는 실시간 값 (마이크 크기 등)
final class OrbModel: ObservableObject {
    @Published var level: CGFloat = 0          // 0…1 마이크 소리 크기
    var isSpeaking: () -> Bool = { false }
    /// AI 가 내는 소리 크기 0…1 (말할 때 실제 소리에 맞춰 출렁이게)
    var outputLevel: () -> CGFloat = { 0 }
    /// 물방울 중심에서 마우스까지 (화면 좌표, 위가 +y). 창이 없으면 nil
    var pointer: () -> CGVector? = { nil }
    /// 끌어서 옮기는 중의 속도 (늘어나는 방향·세기)
    var dragVelocity: CGVector = .zero
    /// 끌기 (물방울을 잡고 옮기기)
    var onDragChanged: (CGSize) -> Void = { _ in }
    var onDragEnded: () -> Void = {}
    /// 물방울 진동 (프레임마다 이어서 계산)
    var physics = DropletPhysics()
    var physicsTime: Double?
    /// 톡 칠 곳 (그리기 좌표 각도, 세기) — 다음 프레임에 반영
    var pendingTaps: [(Double, Double)] = []

    /// 오디오 스레드에서 와도 되게 메인으로 넘긴다. 부드럽게 따라가도록 섞는다.
    func setLevel(_ v: CGFloat) {
        DispatchQueue.main.async {
            let new = min(1, v)
            // 말이 갑자기 커지면(음절 시작) 물방울을 톡 친다 — 세게 말할수록 크게 튄다
            let rise = new - self.level
            if rise > 0.18 {
                self.pendingTaps.append((Double.random(in: 0..<(2 * .pi)), min(2.2, Double(rise) * 4.5)))
                if self.pendingTaps.count > 4 { self.pendingTaps.removeFirst(self.pendingTaps.count - 4) }
            }
            self.level = self.level * 0.6 + new * 0.4
        }
    }
}

/// AI 로고 (상태에 따라 움직임)
struct OrbView: View {
    let provider: Provider
    let state: OrbState
    @ObservedObject var model: OrbModel
    var size: CGFloat = 96
    /// 누르면 (대화 창 열기). 물방울 안의 끌기 동작이 바깥 Button 을 막아서 여기서 직접 부른다.
    var onTap: (() -> Void)? = nil

    @State private var hover = false
    @State private var tilt: CGSize = .zero
    @State private var bounce: CGFloat = 1
    /// 마지막으로 건드린 시각 (물방울이 출렁였다가 가라앉는다)
    @State private var pokedAt: Double = 0
    @State private var windowVisible = true

    private var small: Bool { size < 40 }

    var body: some View {
        if !small, LogoGlyph.image(for: provider) != nil {
            LiquidOrb(provider: provider, state: effectiveState, model: model, size: size, pokedAt: pokedAt, hover: hover)
                .scaleEffect(bounce)
                .onContinuousHover { phase in
                    if case .active(let p) = phase, !hover {
                        // 마우스가 닿은 곳을 살짝 톡 (물방울이 손끝에 반응)
                        model.pendingTaps.append((atan2(Double(p.y - size / 2), Double(p.x - size / 2)), 0.7))
                        hover = true
                    }
                    if case .ended = phase { hover = false }
                }
                .simultaneousGesture(SpatialTapGesture().onEnded { e in
                    // 누른 자리를 세게 톡 → 그 지점부터 여러 모드가 각자 빠르기로 울리다 잦아든다
                    model.pendingTaps.append((atan2(Double(e.location.y - size / 2), Double(e.location.x - size / 2)), 1.8))
                    pokedAt = Date.timeIntervalSinceReferenceDate
                    if let onTap { DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { onTap() } }   // 튀는 모습을 잠깐 보여 준 뒤
                })
        } else if small, let glyph = LogoGlyph.image(for: provider) {
            // 작은 목록·헤더 아이콘은 움직이지 않으므로 TimelineView 없이 정적으로 그린다
            ZStack {
                Canvas { ctx, sz in drawDisc(&ctx, CGPoint(x: sz.width / 2, y: sz.height / 2), sz) }
                Image(nsImage: glyph)
                    .resizable().interpolation(.high)
                    .frame(width: size * 0.52, height: size * 0.52)
            }
            .frame(width: size, height: size)
        } else {
            legacyBody
        }
    }

    private var legacyInterval: TimeInterval {
        (effectiveState == .idle && !hover) ? (1.0 / 12) : (1.0 / 30)
    }

    private var legacyBody: some View {
        TimelineView(.animation(minimumInterval: legacyInterval, paused: !windowVisible)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let st = effectiveState
            let m = motion(st, t)
            ZStack {
                Canvas { ctx, sz in
                    let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
                    if small { drawDisc(&ctx, c, sz) } else { drawStage(&ctx, c, sz, t, st) }
                    if LogoGlyph.image(for: provider) == nil {
                        // 앱이 없으면 예전에 직접 그린 모양으로
                        switch provider {
                        case .claude: drawClaude(&ctx, c, sz, t, st)
                        case .agy: drawGemini(&ctx, c, sz, t, st)
                        case .codex: drawCodex(&ctx, c, sz, t, st)
                        }
                    }
                }
                if let glyph = LogoGlyph.image(for: provider) {
                    Image(nsImage: glyph)
                        .resizable().interpolation(.high)
                        .frame(width: size * 0.52, height: size * 0.52)
                        .overlay {
                            // 생각·조작 중에는 로고 위로 빛줄기가 지나간다
                            if !small && (st == .thinking || st == .working) {
                                shimmer(t).mask(Image(nsImage: glyph).resizable().interpolation(.high))
                            }
                        }
                        .scaleEffect(small ? 1 : 1 + m.pulse * 0.9)
                        .rotationEffect(.radians(small ? 0 : glyphAngle(st, t, m.spin)))
                        .shadow(color: haloColor(st).opacity(small ? 0 : 0.35 + Double(max(0, m.pulse)) * 2), radius: small ? 0 : 5 + max(0, m.pulse) * 14)
                }
            }
            // 마우스를 올리면 그쪽으로 살짝 기울고 커진다, 누르면 튕긴다
            .rotation3DEffect(.degrees(Double(tilt.height) * 14), axis: (x: 1, y: 0, z: 0))
            .rotation3DEffect(.degrees(Double(-tilt.width) * 14), axis: (x: 0, y: 1, z: 0))
            .scaleEffect((hover ? 1.08 : 1) * bounce)
        }
        .frame(width: size, height: size)
        .onWindowVisibilityChange { windowVisible = $0 }
        .onContinuousHover { phase in
            guard !small else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
                switch phase {
                case .active(let p):
                    if !hover { pokedAt = Date.timeIntervalSinceReferenceDate }
                    hover = true
                    tilt = CGSize(width: (p.x / size - 0.5) * 2, height: (p.y / size - 0.5) * 2)
                case .ended:
                    hover = false; tilt = .zero
                }
            }
        }
        .simultaneousGesture(TapGesture().onEnded {
            guard !small else { return }
            bounce = 0.86
            pokedAt = Date.timeIntervalSinceReferenceDate
            withAnimation(.spring(response: 0.3, dampingFraction: 0.35)) { bounce = 1 }
            onTap?()
        })
    }

    /// 로고 회전: Claude 별빛·OpenAI 매듭은 돌고, Gemini 별은 반짝이듯 흔들린다
    private func glyphAngle(_ st: OrbState, _ t: Double, _ spin: Double) -> Double {
        switch provider {
        case .agy:
            return st == .thinking || st == .working ? sin(t * 2.2) * 0.35 + t * spin * 0.15 : sin(t * 1.3) * 0.06
        default:
            return t * spin
        }
    }

    /// 빛줄기: 비스듬한 흰 띠가 로고를 가로질러 지나간다
    private func shimmer(_ t: Double) -> some View {
        let phase = CGFloat((t * 0.8).truncatingRemainder(dividingBy: 1))
        return LinearGradient(stops: [
            .init(color: .white.opacity(0), location: max(0, phase - 0.25)),
            .init(color: .white.opacity(0.85), location: phase),
            .init(color: .white.opacity(0), location: min(1, phase + 0.25)),
        ], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// 물방울 출렁임 세기 (반지름 대비). 건드리면 커졌다가 서서히 가라앉는다
    private func wobble(_ st: OrbState, _ t: Double) -> CGFloat {
        var a: CGFloat
        switch st {
        case .idle: a = 0.025
        case .listening: a = 0.035 + model.level * 0.14
        case .thinking: a = 0.05
        case .working: a = 0.07
        case .speaking: a = 0.04 + 0.05 * CGFloat(abs(sin(t * 5.2)))
        case .error: a = 0.03
        }
        let since = t - pokedAt
        if since >= 0 && since < 1.6 { a += 0.12 * CGFloat(exp(-since * 3) * abs(cos(since * 14))) }
        return a
    }

    /// 일렁이는 물방울 테두리: 반지름에 속도가 다른 물결 여러 개를 더해 부드러운 닫힌 곡선으로
    private func blob(_ c: CGPoint, _ r: CGFloat, _ t: Double, _ amp: CGFloat) -> Path {
        let n = 64
        var pts: [CGPoint] = []
        for i in 0..<n {
            let th = Double(i) / Double(n) * 2 * .pi
            let w = sin(2 * th + t * 1.3) * 0.5 + sin(3 * th - t * 1.7 + 1.1) * 0.3
                  + sin(4 * th + t * 2.3 + 2.4) * 0.15 + sin(5 * th - t * 2.9) * 0.08
            let rr = r * (1 + amp * CGFloat(w))
            pts.append(CGPoint(x: c.x + CGFloat(cos(th)) * rr, y: c.y + CGFloat(sin(th)) * rr))
        }
        var p = Path()
        // 점 사이를 중간점 곡선으로 이어 모서리 없이 매끈하게
        let mid = { (a: CGPoint, b: CGPoint) in CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        p.move(to: mid(pts[n - 1], pts[0]))
        for i in 0..<n { p.addQuadCurve(to: mid(pts[i], pts[(i + 1) % n]), control: pts[i]) }
        p.closeSubpath()
        return p
    }

    /// 작은 아이콘(목록·제목줄)용: 어두운 원판만
    private func drawDisc(_ ctx: inout GraphicsContext, _ c: CGPoint, _ sz: CGSize) {
        let r = sz.width * 0.48
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(Color(white: 0.09)))
    }

    /// 무대: 은은한 빛무리 + 유리 원판 + 상태별 고리(듣기 물결, 생각 혜성, 조작 주황 호, 말하기 파동)
    private func drawStage(_ ctx: inout GraphicsContext, _ c: CGPoint, _ sz: CGSize, _ t: Double, _ st: OrbState) {
        let m = motion(st, t)
        let r = sz.width * 0.40
        let hc = haloColor(st)
        // 빛무리 (상태가 활발할수록 크고 밝게)
        let glow = 0.18 + Double(max(0, m.pulse)) * 1.4 + (st == .thinking || st == .working ? 0.12 : 0)
        let gr = r * (1.25 + max(0, m.pulse) * 0.5)
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - gr, y: c.y - gr, width: gr * 2, height: gr * 2)),
                 with: .radialGradient(Gradient(colors: [hc.opacity(min(0.6, glow)), hc.opacity(0)]), center: c, startRadius: r * 0.6, endRadius: gr))
        // 물방울: 가장자리가 여러 겹의 물결로 일렁인다
        let drop = blob(c, r, t, wobble(st, t))
        ctx.fill(drop, with: .radialGradient(Gradient(colors: [Color(white: 0.22), Color(white: 0.07), Color(white: 0.02)]),
                                             center: CGPoint(x: c.x - r * 0.3, y: c.y - r * 0.35), startRadius: 0, endRadius: r * 1.4))
        // 아래쪽 굴절 빛 (물방울 바닥이 밝게 비친다)
        ctx.fill(drop, with: .radialGradient(Gradient(colors: [hc.opacity(0.28), hc.opacity(0)]),
                                             center: CGPoint(x: c.x + r * 0.15, y: c.y + r * 0.75), startRadius: 0, endRadius: r * 0.9))
        ctx.stroke(drop, with: .linearGradient(Gradient(colors: [.white.opacity(0.35), .white.opacity(0.04), hc.opacity(0.4)]),
                                              startPoint: CGPoint(x: c.x - r, y: c.y - r), endPoint: CGPoint(x: c.x + r, y: c.y + r)),
                   lineWidth: 1.2)
        // 위쪽 반사광 (살짝 따라 움직인다)
        let hx = c.x - r * (0.38 + 0.04 * CGFloat(sin(t * 0.9))), hy = c.y - r * (0.5 + 0.03 * CGFloat(cos(t * 1.1)))
        var spec = Path(ellipseIn: CGRect(x: hx - r * 0.28, y: hy - r * 0.12, width: r * 0.56, height: r * 0.24))
        spec = spec.applying(CGAffineTransform(translationX: -hx, y: -hy).concatenating(CGAffineTransform(rotationAngle: -0.5)).concatenating(CGAffineTransform(translationX: hx, y: hy)))
        ctx.fill(spec, with: .radialGradient(Gradient(colors: [.white.opacity(0.42), .white.opacity(0)]),
                                             center: CGPoint(x: hx, y: hy), startRadius: 0, endRadius: r * 0.3))
        switch st {
        case .listening:
            // 목소리 크기만큼 물결이 퍼진다
            for k in 0..<3 {
                let w = CGFloat((t * 1.2 + Double(k) / 3).truncatingRemainder(dividingBy: 1))
                let rr = r * (1.02 + w * (0.25 + model.level * 0.35))
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)),
                           with: .color(hc.opacity(Double(1 - w) * (0.25 + Double(model.level) * 0.6))), lineWidth: 1.6)
            }
        case .thinking, .working:
            // 혜성: 테두리를 따라 도는 빛
            let speed = st == .working ? 3.2 : 1.6
            let a = t * speed
            var arc = Path()
            arc.addArc(center: c, radius: r * 1.06, startAngle: .radians(a - 1.2), endAngle: .radians(a), clockwise: false)
            ctx.stroke(arc, with: .linearGradient(Gradient(colors: [hc.opacity(0), hc.opacity(0.95)]),
                                                  startPoint: CGPoint(x: c.x + cos(a - 1.2) * r, y: c.y + sin(a - 1.2) * r),
                                                  endPoint: CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)),
                       style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
            let hp = CGPoint(x: c.x + cos(a) * r * 1.06, y: c.y + sin(a) * r * 1.06)
            ctx.fill(Path(ellipseIn: CGRect(x: hp.x - 2.6, y: hp.y - 2.6, width: 5.2, height: 5.2)), with: .color(.white))
        case .speaking:
            // 말하듯 두 겹 파동
            for k in 0..<2 {
                let w = CGFloat((t * 1.6 + Double(k) * 0.5).truncatingRemainder(dividingBy: 1))
                let rr = r * (1.02 + w * 0.32)
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)),
                           with: .color(hc.opacity(Double(1 - w) * 0.55)), lineWidth: 2)
            }
        case .error:
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r * 1.04, y: c.y - r * 1.04, width: r * 2.08, height: r * 2.08)),
                       with: .color(.red.opacity(0.7)), lineWidth: 2)
        case .idle:
            break
        }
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
            case .agy: return Color(red: 0.26, green: 0.52, blue: 0.96)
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
            OrbView(provider: provider(), state: state, model: orb, onTap: onTap)
                .contentShape(Circle())
                .accessibilityElement()
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { onTap() }
            .help(L("눌러서 대화 창 열기", "Click to open the chat window"))
            .accessibilityLabel(L("\(provider().title) 대화 창 열기", "Open \(provider().title) chat window"))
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
        case .listening: return session.userText.isEmpty ? L("듣는 중…", "Listening…") : session.userText
        case .error(let m): return m
        default: return nil
        }
    }
}
