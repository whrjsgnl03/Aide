import AppKit
import SwiftUI
import AideCore

/// 이 뷰가 속한 창이 화면에 실제로 보이는지(숨김·최소화·가려짐 제외) 관찰한다.
/// 안 보일 때는 TimelineView 를 멈춰 CPU 를 아낀다.
private struct WindowVisibilityObserver: NSViewRepresentable {
    var onChange: (Bool) -> Void

    func makeNSView(context: Context) -> ObserverView {
        let v = ObserverView()
        v.onChange = onChange
        return v
    }

    func updateNSView(_ v: ObserverView, context: Context) {
        v.onChange = onChange
        v.sync()
    }

    final class ObserverView: NSView {
        var onChange: ((Bool) -> Void)?
        private var observers: [NSObjectProtocol] = []
        private var visibleKVO: NSKeyValueObservation?
        private var lastReported: Bool?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            detach()
            guard let w = window else { report(false); return }
            let nc = NotificationCenter.default
            for name in [NSWindow.didChangeOcclusionStateNotification,
                         NSWindow.didMiniaturizeNotification,
                         NSWindow.didDeminiaturizeNotification] {
                observers.append(nc.addObserver(forName: name, object: w, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.sync() }
                })
            }
            observers.append(nc.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.report(false) }
            })
            visibleKVO = w.observe(\.isVisible, options: [.new]) { [weak self] _, _ in
                DispatchQueue.main.async { self?.sync() }
            }
            sync()
        }

        func sync() {
            let visible: Bool
            if let w = window {
                visible = w.isVisible && !w.isMiniaturized && w.occlusionState.contains(.visible)
            } else {
                visible = false
            }
            report(visible)
        }

        private func report(_ v: Bool) {
            guard lastReported != v else { return }
            lastReported = v
            DispatchQueue.main.async { [weak self] in self?.onChange?(v) }
        }

        private func detach() {
            let nc = NotificationCenter.default
            for o in observers { nc.removeObserver(o) }
            observers.removeAll()
            visibleKVO?.invalidate()
            visibleKVO = nil
        }

        deinit {
            let nc = NotificationCenter.default
            for o in observers { nc.removeObserver(o) }
            visibleKVO?.invalidate()
        }
    }
}

extension View {
    func onWindowVisibilityChange(_ onChange: @escaping (Bool) -> Void) -> some View {
        background(WindowVisibilityObserver(onChange: onChange).allowsHitTesting(false))
    }
}

/// 부드러운 잡음 (반복되지 않는 자연스러운 흔들림용). 정수 격자의 무작위 값을 매끈하게 잇는다.
enum Noise {
    static func hash(_ i: Int, _ seed: Int) -> Double {
        var x = UInt64(bitPattern: Int64(i &* 374761393 &+ seed &* 668265263))
        x = (x ^ (x >> 13)) &* 1274126177
        x ^= x >> 16
        return Double(x % 10000) / 5000 - 1          // -1…1
    }
    /// 1차원 값 잡음 (-1…1)
    static func n1(_ t: Double, _ seed: Int) -> Double {
        let i = Int(floor(t)), f = t - floor(t)
        let u = f * f * f * (f * (f * 6 - 15) + 10)   // 부드러운 보간
        return hash(i, seed) * (1 - u) + hash(i + 1, seed) * u
    }
    /// 여러 겹 (큰 흐름 + 잔 떨림)
    static func fbm(_ t: Double, _ seed: Int) -> Double {
        n1(t, seed) * 0.6 + n1(t * 2.1, seed + 17) * 0.28 + n1(t * 4.3, seed + 41) * 0.12
    }
}

/// 물방울 하나: 테두리는 물리 계산(DropletPhysics)의 진동 모드 합. 마우스 쪽 끌림을 더한다.
struct DropletShape: Shape {
    var physics: DropletPhysics
    var pullAngle: Double = 0
    var pull: CGFloat = 0
    private var cachedSize: CGSize?
    private var cachedPath: Path?

    init(physics: DropletPhysics, pullAngle: Double = 0, pull: CGFloat = 0, precomputedFor size: CGSize? = nil) {
        self.physics = physics
        self.pullAngle = pullAngle
        self.pull = pull
        if let size, size.width > 0, size.height > 0 {
            self.cachedSize = size
            self.cachedPath = Self.buildPath(in: CGRect(origin: .zero, size: size), physics: physics, pullAngle: pullAngle, pull: pull)
        }
    }

    func path(in rect: CGRect) -> Path {
        if let s = cachedSize, let p = cachedPath, rect.origin == .zero,
           abs(rect.width - s.width) < 0.5, abs(rect.height - s.height) < 0.5 {
            return p
        }
        return Self.buildPath(in: rect, physics: physics, pullAngle: pullAngle, pull: pull)
    }

    private static func buildPath(in rect: CGRect, physics: DropletPhysics, pullAngle: Double, pull: CGFloat) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2 * 0.9
        let n = 64
        var pts: [CGPoint] = []
        pts.reserveCapacity(n)
        for i in 0..<n {
            let th = Double(i) / Double(n) * 2 * .pi
            let facing = max(0, cos(th - pullAngle))
            let rr = r * (CGFloat(physics.radius(at: th)) + pull * CGFloat(facing * facing * facing))
            pts.append(CGPoint(x: c.x + CGFloat(cos(th)) * rr, y: c.y + CGFloat(sin(th)) * rr))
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
        guard b.width > 0, b.height > 0 else { return }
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
    var hover: Bool = false

    @State private var windowVisible = true
    @State private var dynamicHighFPS = false

    private static let idleInterval: TimeInterval = 1.0 / 12
    private static let activeInterval: TimeInterval = 1.0 / 30
    private static let pokeActiveWindow: TimeInterval = 1.5

    /// 상태·호버·드래그·톡 치기 등 즉시 30fps 가 필요한 경우
    private var immediateHighFPS: Bool {
        state != .idle || hover || !model.pendingTaps.isEmpty || model.dragVelocity != .zero
    }

    private var frameInterval: TimeInterval {
        (immediateHighFPS || dynamicHighFPS) ? Self.activeInterval : Self.idleInterval
    }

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
        TimelineView(.animation(minimumInterval: frameInterval, paused: !windowVisible)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let m = motion(t)
            let d = size * 0.7
            let pl = pointerPull(d)
            let phys = stepPhysics(t, drive: m.drive)
            let shape = DropletShape(physics: phys, pullAngle: pl.angle, pull: pl.strength,
                                     precomputedFor: CGSize(width: d, height: d))
            let wantDynamic = pl.strength > 0 || m.speaking || (t - pokedAt >= 0 && t - pokedAt < Self.pokeActiveWindow)
            let _ = syncDynamicFPS(wantDynamic)
            ZStack {
                DropletBlur(shape: shape).frame(width: d, height: d)
                // 그라데이션·빛 무늬·테두리·로고는 GPU(Metal) 합성으로 한 번에 그려 CPU 부담을 줄인다
                ZStack {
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
                    // 물속 빛 무늬: 밝은 얼룩 몇 개가 안에서 천천히 흘러다닌다
                    ZStack {
                        ForEach(0..<4, id: \.self) { k in
                            let px = Noise.fbm(t * 0.11 + Double(k) * 3.1, 200 + k) * 0.32
                            let py = Noise.fbm(t * 0.09 + Double(k) * 5.7, 300 + k) * 0.32
                            let a = 0.08 + 0.1 * max(0, Noise.fbm(t * 0.3, 400 + k))
                            Ellipse()
                                .fill(RadialGradient(colors: [(k % 2 == 0 ? Color.white : accent).opacity(a), .clear],
                                                     center: .center, startRadius: 0, endRadius: d * 0.22))
                                .frame(width: d * (0.42 + 0.1 * CGFloat(k % 2)), height: d * 0.3)
                                .rotationEffect(.radians(Noise.fbm(t * 0.1, 500 + k) * 2))
                                .offset(x: d * CGFloat(px), y: d * CGFloat(py))
                        }
                    }
                    .frame(width: d, height: d)
                    .blendMode(.plusLighter)
                    .clipShape(shape)
                    // 위쪽 반사광
                    Ellipse()
                        .fill(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
                        .frame(width: d * 0.48, height: d * 0.2)
                        .rotationEffect(.degrees(-24))
                        .offset(x: -d * 0.14 + CGFloat(Noise.fbm(t * 0.2, 700)) * d * 0.05,
                                y: -d * 0.27 + m.squash * d * 0.2 + CGFloat(Noise.fbm(t * 0.17, 701)) * d * 0.03)
                        .blur(radius: 0.6)
                    if let glyph = LogoGlyph.image(for: provider) {
                        Image(nsImage: glyph).resizable().interpolation(.high)
                            .frame(width: d * 0.44, height: d * 0.44)
                            .scaleEffect(x: 1 + m.squash * 0.6, y: 1 / (1 + m.squash * 0.6))
                            // 물에 떠 있는 듯 둥실거리고, 물방울보다 조금 늦게 흔들린다
                            .rotationEffect(.radians(m.logoTilt + Noise.fbm(t * 0.35 - 0.4, 600) * 0.12))
                            .offset(x: CGFloat(Noise.fbm(t * 0.3 - 0.5, 601)) * d * 0.05,
                                    y: CGFloat(Noise.fbm(t * 0.27 - 0.5, 602)) * d * 0.05)
                            .shadow(color: .black.opacity(provider == .codex ? 0.55 : 0.25), radius: provider == .codex ? 3 : 2)   // 밝은 배경에서도 보이게
                            .shadow(color: accent.opacity(0.4), radius: 6)
                            .allowsHitTesting(false)
                    }
                    // 누르면 바깥으로 물결 고리가 퍼진다
                    let since = t - pokedAt
                    if since >= 0 && since < 0.7 {
                        let k = CGFloat(since / 0.7)
                        Circle().stroke(Color.white.opacity(Double(1 - k) * 0.55), lineWidth: 1.5 * (1 - k) + 0.5)
                            .frame(width: d * (1 + k * 0.6), height: d * (1 + k * 0.6))
                    }
                }
                .frame(width: size, height: size)
                .drawingGroup()
            }
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.18), radius: 5, y: 3)
        }
        .frame(width: size, height: size)
        .onWindowVisibilityChange { visible in
            windowVisible = visible
            if !visible { model.physicsTime = nil }
        }
        .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { model.onDragChanged($0.translation) }
            .onEnded { _ in model.onDragEnded() })
    }

    private func syncDynamicFPS(_ want: Bool) {
        guard want != dynamicHighFPS else { return }
        DispatchQueue.main.async {
            if dynamicHighFPS != want { dynamicHighFPS = want }
        }
    }

    /// 마우스가 가까우면 그쪽으로 볼록 끌려 나온다 (표면장력에 손가락이 닿은 느낌)
    private func pointerPull(_ d: CGFloat) -> (angle: Double, strength: CGFloat) {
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
    /// 상태별로 물방울을 흔드는 세기 (공기·목소리·말소리) — 실제 모양은 물리 계산이 만든다
    private func motion(_ t: Double) -> (drive: Double, squash: CGFloat, logoTilt: Double, speaking: Bool) {
        let speaking = state == .speaking || (state == .idle && model.isSpeaking())
        // 측정값(반지름 대비 평균 일그러짐): drive 6 → 약 10%, 9 → 약 12%, 12 → 약 14% — 세게 출렁이는 물
        var drive = 6.0, tilt = 0.0
        switch state {
        case .listening: drive = min(24, 2.5 + Double(model.level) * 30)   // 조용하면 잔잔(약 6%), 크게 말하면 거세게(최대 약 25%)
        case .thinking: drive = 9.0; tilt = sin(t * 1.2) * 0.12
        case .working: drive = 12.0; tilt = sin(t * 2) * 0.15
        case .error: drive = 7.0
        default: if speaking { drive = 6.0 + Double(model.outputLevel()) * 8 }
        }
        // 로고는 타원 출렁임(2번 모드)을 따라 같이 눌린다
        let squash = CGFloat(model.physics.cosCoef(2)) * 2
        return (drive, squash, tilt, speaking)
    }

    /// 물리 한 걸음: 지난 프레임부터 흐른 시간만큼 진동을 계산한다
    private func stepPhysics(_ t: Double, drive: Double) -> DropletPhysics {
        let dt = model.physicsTime.map { max(0, min(0.15, t - $0)) } ?? 0
        model.physicsTime = t
        for (a, k) in model.pendingTaps { model.physics.tap(angle: a, strength: k) }
        model.pendingTaps.removeAll()
        // 끌어서 옮기면 반대쪽으로 쏠린다 (관성)
        let v = model.dragVelocity
        let speed = (v.dx * v.dx + v.dy * v.dy).squareRoot()
        if speed > 30 { model.physics.push(angle: atan2(Double(v.dy), Double(-v.dx)), strength: min(1.2, Double(speed) / 1500) * dt * 8) }
        if dt > 0 { model.physics.step(dt: dt, drive: drive) }
        return model.physics
    }
}
