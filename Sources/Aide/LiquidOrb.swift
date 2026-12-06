import SwiftUI
import AideCore

/// 물방울 하나: 표면장력처럼 느리고 큰 물결만 남긴 말랑한 닫힌 곡선.
/// wobble = 가장자리 출렁임, squash = 눌림(+면 납작, -면 길쭉), phase = 시간.
struct DropletShape: Shape {
    var phase: Double
    var wobble: CGFloat
    var squash: CGFloat
    /// 한쪽으로 볼록 끌려 나오는 방향(라디안, 화면 위가 -π/2)과 세기
    var pullAngle: Double = 0
    var pull: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        let n = 96
        var pts: [CGPoint] = []
        for i in 0..<n {
            let th = Double(i) / Double(n) * 2 * .pi
            // 큰 물결 두 개 + 아주 작은 물결 하나 (잔물결이 많으면 덩어리처럼 보인다)
            let w = sin(2 * th + phase * 0.9) * 0.6 + sin(3 * th - phase * 1.3 + 0.8) * 0.3 + sin(4 * th + phase * 1.7 + 2) * 0.1
            // 끌리는 쪽만 부드럽게 볼록 (cos^3 로 좁고 둥글게)
            let facing = max(0, cos(th - pullAngle))
            let rr = r * (1 + wobble * CGFloat(w) + pull * CGFloat(facing * facing * facing))
            // 눌림: 가로로 퍼지고 세로로 줄어든다 (넓이는 거의 그대로)
            let sx = 1 + squash, sy = 1 / (1 + squash)
            pts.append(CGPoint(x: c.x + CGFloat(cos(th)) * rr * sx, y: c.y + CGFloat(sin(th)) * rr * sy))
        }
        let mid = { (a: CGPoint, b: CGPoint) in CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        var p = Path()
        p.move(to: mid(pts[n - 1], pts[0]))
        for i in 0..<n { p.addQuadCurve(to: mid(pts[i], pts[(i + 1) % n]), control: pts[i]) }
        p.closeSubpath()
        return p
    }
}

/// 창 뒤 화면을 흐리게 비춰 보이는 판을 물방울 모양으로 오린다.
/// (키보드를 받지 않는 창이라 Liquid Glass 는 회색으로 떨어진다 → 반투명 효과를 "항상 활성"으로 고정해 쓴다)
struct DropletBlur: NSViewRepresentable {
    var shape: DropletShape

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        v.wantsLayer = true
        v.layer?.mask = CAShapeLayer()
        v.alphaValue = 0.6   // 흐림을 덜 써서 뒤가 맑게 비친다
        return v
    }

    func updateNSView(_ v: NSVisualEffectView, context: Context) {
        guard let mask = v.layer?.mask as? CAShapeLayer else { return }
        let b = v.bounds
        // SwiftUI 좌표(위가 0) → 레이어 좌표(아래가 0)
        var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: b.height)
        let path = shape.path(in: b).cgPath.copy(using: &flip)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        mask.frame = b
        mask.path = path
        CATransaction.commit()
    }
}

/// 물방울: 뒤가 비치는 판 + 테두리 빛 + 위쪽 반사광 + 아래쪽에 비친 로고 색 + 로고
struct LiquidOrb: View {
    let provider: Provider
    let state: OrbState
    @ObservedObject var model: OrbModel
    var size: CGFloat
    var pokedAt: Double

    private var accent: Color {
        switch state {
        case .working: return .orange
        case .error: return .red
        default:
            switch provider {
            case .claude: return Color(red: 0.85, green: 0.47, blue: 0.34)
            case .agy: return Color(red: 0.3, green: 0.55, blue: 1)
            case .codex: return .white
            }
        }
    }

    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let m = motion(t)
            let d = size * 0.7
            let pl = pointerPull(d)
            let shape = DropletShape(phase: m.phase, wobble: m.wobble, squash: m.squash, pullAngle: pl.angle, pull: pl.strength)
            ZStack {
                DropletBlur(shape: shape).frame(width: d, height: d)
                // 아래쪽에 비친 로고 색 (물방울 바닥이 빛을 모은다)
                shape.fill(RadialGradient(colors: [accent.opacity(0.32), accent.opacity(0)],
                                          center: UnitPoint(x: 0.55, y: 0.9), startRadius: 0, endRadius: d * 0.55))
                    .frame(width: d, height: d)
                // 테두리: 빛을 받는 위·왼쪽은 밝고, 반대쪽은 로고 색으로 살짝
                shape.stroke(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.08), accent.opacity(0.5)],
                                            startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.3)
                    .frame(width: d, height: d)
                // 가장자리 굴절 (물방울 테두리 안쪽이 살짝 어둡다)
                shape.stroke(Color.black.opacity(0.16), lineWidth: 3).blur(radius: 3)
                    .frame(width: d, height: d).clipShape(shape)
                // 위쪽 반사광
                Ellipse()
                    .fill(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
                    .frame(width: d * 0.48, height: d * 0.2)
                    .rotationEffect(.degrees(-24))
                    .offset(x: -d * 0.14 + CGFloat(sin(t * 0.8)) * 1.5, y: -d * 0.27 + m.squash * d * 0.2)
                    .blur(radius: 0.6)
                if let glyph = LogoGlyph.image(for: provider) {
                    Image(nsImage: glyph).resizable().interpolation(.high)
                        .frame(width: d * 0.44, height: d * 0.44)
                        .scaleEffect(x: 1 + m.squash * 0.6, y: 1 / (1 + m.squash * 0.6))
                        .rotationEffect(.radians(m.logoTilt))
                        .shadow(color: .black.opacity(provider == .codex ? 0.55 : 0.25), radius: provider == .codex ? 3 : 2)   // 밝은 배경에서도 보이게
                        .shadow(color: accent.opacity(0.4), radius: 6)
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                // 누르면 바깥으로 물결 고리가 퍼진다
                let since = t - pokedAt
                if since >= 0 && since < 0.7 {
                    let k = CGFloat(since / 0.7)
                    Circle().stroke(Color.white.opacity(Double(1 - k) * 0.55), lineWidth: 1.5 * (1 - k) + 0.5)
                        .frame(width: d * (1 + k * 0.6), height: d * (1 + k * 0.6))
                }
            }
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.18), radius: 5, y: 3)
        }
        .frame(width: size, height: size)
        .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { model.onDragChanged($0.translation) }
            .onEnded { _ in model.onDragEnded() })
    }

    /// 마우스가 가까우면 그쪽으로 볼록 끌려 나온다 (표면장력에 손가락이 닿은 느낌)
    private func pointerPull(_ d: CGFloat) -> (angle: Double, strength: CGFloat) {
        // 끌어서 옮기는 중이면 움직이는 반대쪽으로 늘어난다
        let v = model.dragVelocity
        let speed = sqrt(v.dx * v.dx + v.dy * v.dy)
        if speed > 30 {
            return (atan2(Double(v.dy), Double(-v.dx)), min(0.22, speed / 4000))
        }
        guard let p = model.pointer() else { return (0, 0) }
        let dist = sqrt(p.dx * p.dx + p.dy * p.dy)
        let reach: CGFloat = d * 2.2
        guard dist < reach, dist > 1 else { return (0, 0) }
        // 가까울수록 세게, 물방울 안에 들어오면 살짝만
        let near = 1 - dist / reach
        let strength = (dist < d / 2 ? 0.05 : 0.16) * near
        // 화면 좌표(위가 +y) → 그리기 좌표(아래가 +y)
        return (atan2(Double(-p.dy), Double(p.dx)), strength)
    }
    /// 상태별 물방울 움직임
    private func motion(_ t: Double) -> (phase: Double, wobble: CGFloat, squash: CGFloat, logoTilt: Double) {
        let speaking = state == .speaking || (state == .idle && model.isSpeaking())
        var phase = t * 0.6, wobble: CGFloat = 0.025, squash: CGFloat = 0.02 * CGFloat(sin(t * 1.4)), tilt = 0.0
        switch state {
        case .listening:
            // 목소리만큼 위아래로 눌렸다 퍼진다 (탄성)
            phase = t * 0.9
            wobble = 0.03 + model.level * 0.05
            squash = model.level * 0.16 * CGFloat(sin(t * 7)) + 0.03 * CGFloat(sin(t * 2))
        case .thinking:
            // 안에서 물이 천천히 도는 듯 모양이 굴러간다
            phase = t * 1.6
            wobble = 0.05
            squash = 0.03 * CGFloat(sin(t * 1.8))
            tilt = sin(t * 1.2) * 0.12
        case .working:
            phase = t * 2.6
            wobble = 0.06
            squash = 0.04 * CGFloat(sin(t * 3))
            tilt = sin(t * 2) * 0.15
        case .error:
            wobble = 0.02
            squash = 0.04 * CGFloat(sin(t * 18)) * CGFloat(max(0, 1 - (t.truncatingRemainder(dividingBy: 2))))
        default:
            if speaking {
                phase = t * 1.1
                let out = model.outputLevel()
                wobble = 0.03 + out * 0.05
                // 실제 소리가 크면 크게 눌렸다 퍼진다 (소리 크기를 못 재면 리듬으로)
                squash = out > 0.01 ? out * 0.12 * CGFloat(sin(t * 9)) : 0.07 * CGFloat(sin(t * 6.5)) * CGFloat(abs(sin(t * 2.1)))
            }
        }
        // 건드리면 젤리처럼 떨리다가 가라앉는다
        let since = t - pokedAt
        if since >= 0 && since < 1.5 {
            let k = CGFloat(exp(-since * 3.2))
            squash += 0.14 * k * CGFloat(cos(since * 16))
            wobble += 0.04 * k
        }
        return (phase, wobble, squash, tilt)
    }
}
