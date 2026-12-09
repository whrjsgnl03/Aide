import AppKit
import QuartzCore
import SwiftUI
import AideCore

/// 물방울을 대체하는 친근한 리퀴드 글래스 Aide 컴패니언.
///
/// 설계 핵심:
/// - **GPU 60~120fps · 초저 CPU**: SwiftUI `TimelineView`와 매 프레임 CPU 경로 그리기를 완전히 없애고,
///   CoreAnimation(`CALayer` · `CAGradientLayer` · `CAShapeLayer` · `CAAnimation`)으로 WindowServer GPU에서
///   부드럽게 부유·호흡·테두리 광채 회전·깜박임을 실행한다.
/// - **Aide 고유 정체성**: 모델 로고 대신 Aide 앱 아이콘의 다크 글래스 + 청록·보라·분홍 테두리 + 5막대 음성 파형을 담고,
///   마우스를 바라보며 웃는 친근한 눈 표정을 결합했다.
/// - **가려지면 즉시 정지**: 창이 숨겨지거나 가려지면 `layer.speed = 0`과 타이머 정지로 CPU·GPU 0%를 유지한다.
struct AideCompanion: View {
    let state: OrbState
    @ObservedObject var model: OrbModel
    var size: CGFloat = 96
    var hover: Bool = false
    var pokeCount: Int = 0

    var body: some View {
        AideCompanionHost(state: state, model: model, size: size, hover: hover, pokeCount: pokeCount)
            .frame(width: size, height: size)
            .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .global)
                .onChanged { model.onDragChanged($0.translation) }
                .onEnded { _ in model.onDragEnded() })
    }
}

private struct AideCompanionHost: NSViewRepresentable {
    let state: OrbState
    let model: OrbModel
    let size: CGFloat
    let hover: Bool
    let pokeCount: Int

    func makeNSView(context: Context) -> AideCompanionNSView {
        let v = AideCompanionNSView(size: size, model: model)
        v.apply(state: state, hover: hover, pokeCount: pokeCount)
        return v
    }

    func updateNSView(_ v: AideCompanionNSView, context: Context) {
        v.model = model
        v.resizeIfNeeded(size)
        v.apply(state: state, hover: hover, pokeCount: pokeCount)
    }
}

/// 순수 CoreAnimation GPU 레이어로 구현한 친근한 Aide 컴패니언 뷰.
@MainActor
final class AideCompanionNSView: NSView {
    var model: OrbModel
    private var stageSize: CGFloat

    // Aide 브랜드 팔레트 (AppIcon & 웹사이트 동일: 청록 → 보라 → 분홍)
    private static let teal = NSColor(red: 0.33, green: 0.80, blue: 0.86, alpha: 1).cgColor
    private static let cyanBright = NSColor(red: 0.34, green: 0.90, blue: 0.97, alpha: 1).cgColor
    private static let violet = NSColor(red: 0.56, green: 0.47, blue: 0.96, alpha: 1).cgColor
    private static let pink = NSColor(red: 0.96, green: 0.52, blue: 0.76, alpha: 1).cgColor
    private static let coral = NSColor(red: 0.98, green: 0.46, blue: 0.52, alpha: 1).cgColor

    // Layer hierarchy
    private let stageLayer = CALayer()
    private let shadowLayer = CAShapeLayer()
    private let auraLayer = CAGradientLayer()
    private let podLayer = CALayer()            // 부유·호흡·찌르기 바운스 담당
    private let bodyLayer = CALayer()           // 다크 글래스 둥근 사각 몸체
    private let bodyFill = CAGradientLayer()
    private let innerGlow = CAGradientLayer()
    private let specularLayer = CAGradientLayer()
    private let crestLayer = CAShapeLayer()     // 이마의 미니 Aide 'A' 마크
    private let rimContainer = CALayer()        // 회전하는 무지개빛 유리 테두리
    private let rimGradient = CAGradientLayer()
    private let rimMask = CALayer()
    private let faceLayer = CALayer()           // 마우스 시선 따라가는 얼굴 컨테이너
    private let leftEye = CAShapeLayer()
    private let rightEye = CAShapeLayer()
    private let leftSmile = CAShapeLayer()
    private let rightSmile = CAShapeLayer()
    private let leftBlush = CAShapeLayer()
    private let rightBlush = CAShapeLayer()
    private var waveBars: [CALayer] = []        // Aide 상징 5막대 음성 파형
    private let rippleLayer = CALayer()         // 톡 눌렀을 때 퍼지는 파동

    // State
    private var requestedState: OrbState = .idle
    private var effectiveState: OrbState = .idle
    private var isHovered = false
    private var lastPokeCount = 0
    private var isWindowVisible = true

    // Timers (보일 때만, 필요한 상태에서만 가볍게 실행)
    private var observers: [NSObjectProtocol] = []
    private var visibleKVO: NSKeyValueObservation?
    private var pollTimer: Timer?               // 10Hz: 마우스 시선(변화 있을 때만)·말하기 여부 확인
    private var audioTimer: Timer?              // 20Hz: 듣는 중/말하는 중에만 파형 갱신
    private var blinkWork: DispatchWorkItem?
    private var lastMouseInView: CGPoint = CGPoint(x: -9999, y: -9999)
    private var currentGaze: CGPoint = .zero
    private var currentTilt: CGFloat = 0

    init(size: CGFloat, model: OrbModel) {
        self.stageSize = size
        self.model = model
        super.init(frame: NSRect(x: 0, y: 0, width: size, height: size))
        wantsLayer = true
        layer = stageLayer
        buildLayers()
        layoutLayers()
        applyVisualState(animated: false)
        installIdleLoopAnimations()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    deinit {
        pollTimer?.invalidate()
        audioTimer?.invalidate()
        blinkWork?.cancel()
        let nc = NotificationCenter.default
        for o in observers { nc.removeObserver(o) }
        visibleKVO?.invalidate()
    }

    override var intrinsicContentSize: NSSize { NSSize(width: stageSize, height: stageSize) }

    func resizeIfNeeded(_ newSize: CGFloat) {
        guard abs(newSize - stageSize) > 0.5 else { return }
        stageSize = newSize
        layoutLayers()
        installIdleLoopAnimations()
        applyVisualState(animated: false)
    }

    func apply(state: OrbState, hover: Bool, pokeCount: Int) {
        let stateChanged = (state != requestedState)
        let hoverChanged = (hover != isHovered)
        requestedState = state
        isHovered = hover

        if pokeCount != lastPokeCount {
            lastPokeCount = pokeCount
            triggerPokeReaction()
        }

        let nextEffective = computeEffectiveState()
        if stateChanged || hoverChanged || nextEffective != effectiveState {
            effectiveState = nextEffective
            applyVisualState(animated: true)
            syncAudioTimer()
            scheduleNextBlinkIfNeeded()
        }
    }

    private func computeEffectiveState() -> OrbState {
        (requestedState == .idle && model.isSpeaking()) ? .speaking : requestedState
    }

    // MARK: - Window Visibility (0% CPU/GPU when hidden)

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        detachWindowObservers()
        guard let w = window else { setVisible(false); return }

        let scale = w.backingScaleFactor
        applyContentsScale(scale)

        let nc = NotificationCenter.default
        for name in [NSWindow.didChangeOcclusionStateNotification,
                     NSWindow.didMiniaturizeNotification,
                     NSWindow.didDeminiaturizeNotification] {
            observers.append(nc.addObserver(forName: name, object: w, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.syncVisibility() }
            })
        }
        observers.append(nc.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.setVisible(false) }
        })
        visibleKVO = w.observe(\.isVisible, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.syncVisibility() }
        }
        syncVisibility()
    }

    private func detachWindowObservers() {
        let nc = NotificationCenter.default
        for o in observers { nc.removeObserver(o) }
        observers.removeAll()
        visibleKVO?.invalidate()
        visibleKVO = nil
    }

    private func syncVisibility() {
        guard let w = window else { setVisible(false); return }
        let vis = w.isVisible && !w.isMiniaturized && w.occlusionState.contains(.visible)
        setVisible(vis)
    }

    private func setVisible(_ visible: Bool) {
        isWindowVisible = visible
        if visible {
            if stageLayer.speed == 0 {
                let pausedTime = stageLayer.timeOffset
                stageLayer.speed = 1
                stageLayer.timeOffset = 0
                stageLayer.beginTime = 0
                let since = stageLayer.convertTime(CACurrentMediaTime(), from: nil) - pausedTime
                stageLayer.beginTime = since
            }
            startPollTimerIfNeeded()
            syncAudioTimer()
            scheduleNextBlinkIfNeeded()
        } else {
            if stageLayer.speed != 0 {
                let pausedTime = stageLayer.convertTime(CACurrentMediaTime(), from: nil)
                stageLayer.speed = 0
                stageLayer.timeOffset = pausedTime
            }
            pollTimer?.invalidate()
            pollTimer = nil
            audioTimer?.invalidate()
            audioTimer = nil
            blinkWork?.cancel()
            blinkWork = nil
        }
    }

    // MARK: - Layer Construction

    private func buildLayers() {
        stageLayer.masksToBounds = false

        // 1) 바닥 부유 그림자
        shadowLayer.fillColor = NSColor.black.withAlphaComponent(0.32).cgColor
        stageLayer.addSublayer(shadowLayer)

        // 2) 뒤쪽 부드러운 물방울색 후광 (radial)
        auraLayer.type = .radial
        auraLayer.colors = [
            Self.teal.copy(alpha: 0.42)!,
            Self.violet.copy(alpha: 0.20)!,
            NSColor.clear.cgColor
        ]
        auraLayer.locations = [0.0, 0.55, 1.0]
        auraLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
        auraLayer.endPoint = CGPoint(x: 1.0, y: 1.0)
        stageLayer.addSublayer(auraLayer)

        // 3) 톡 눌렀을 때 퍼지는 파동 링 컨테이너
        stageLayer.addSublayer(rippleLayer)

        // 4) 메인 부유 포드
        podLayer.masksToBounds = false
        podLayer.shadowColor = NSColor.black.cgColor
        podLayer.shadowOpacity = 0.36
        podLayer.shadowRadius = 7
        podLayer.shadowOffset = CGSize(width: 0, height: -4)
        stageLayer.addSublayer(podLayer)

        // 4a) 다크 리퀴드 글래스 몸체
        bodyLayer.masksToBounds = true
        bodyLayer.cornerCurve = .continuous
        bodyFill.colors = [
            NSColor(red: 0.13, green: 0.15, blue: 0.24, alpha: 0.95).cgColor,
            NSColor(red: 0.06, green: 0.07, blue: 0.12, alpha: 0.96).cgColor
        ]
        bodyFill.startPoint = CGPoint(x: 0.2, y: 1.0)
        bodyFill.endPoint = CGPoint(x: 0.85, y: 0.0)
        bodyLayer.addSublayer(bodyFill)

        // 몸체 내부 아래쪽 은은한 오로라 빛
        innerGlow.type = .radial
        innerGlow.colors = [
            Self.violet.copy(alpha: 0.36)!,
            Self.teal.copy(alpha: 0.16)!,
            NSColor.clear.cgColor
        ]
        innerGlow.locations = [0.0, 0.55, 1.0]
        innerGlow.startPoint = CGPoint(x: 0.5, y: 0.2)
        innerGlow.endPoint = CGPoint(x: 1.0, y: 0.95)
        bodyLayer.addSublayer(innerGlow)

        // 위쪽 유리 반사광 (경계선 없이 부드럽게 녹아드는 광택)
        specularLayer.colors = [
            NSColor.white.withAlphaComponent(0.22).cgColor,
            NSColor.white.withAlphaComponent(0.05).cgColor,
            NSColor.clear.cgColor
        ]
        specularLayer.locations = [0.0, 0.42, 1.0]
        specularLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
        specularLayer.endPoint = CGPoint(x: 0.5, y: 0.0)
        bodyLayer.addSublayer(specularLayer)

        // 이마의 미니 Aide 'A' 엠블럼
        crestLayer.fillColor = nil
        crestLayer.strokeColor = NSColor.white.withAlphaComponent(0.32).cgColor
        crestLayer.lineCap = .round
        crestLayer.lineJoin = .round
        bodyLayer.addSublayer(crestLayer)

        podLayer.addSublayer(bodyLayer)

        // 4b) 회전하는 무지개빛 유리 테두리 (conic gradient + continuous corner border mask)
        rimGradient.type = .conic
        rimGradient.startPoint = CGPoint(x: 0.5, y: 0.5)
        rimGradient.endPoint = CGPoint(x: 0.5, y: 1.0)
        rimGradient.colors = [
            Self.teal,
            Self.violet,
            Self.pink,
            Self.cyanBright,
            Self.teal
        ]
        rimMask.backgroundColor = nil
        rimMask.borderColor = NSColor.white.cgColor
        rimMask.cornerCurve = .continuous
        rimContainer.mask = rimMask
        rimContainer.addSublayer(rimGradient)
        podLayer.addSublayer(rimContainer)

        // 4c) 친근한 얼굴 (마우스 시선 + 표정)
        faceLayer.masksToBounds = false
        bodyLayer.addSublayer(faceLayer)

        for blush in [leftBlush, rightBlush] {
            blush.fillColor = Self.pink.copy(alpha: 0.42)
            blush.opacity = 0
            faceLayer.addSublayer(blush)
        }

        for eye in [leftEye, rightEye] {
            eye.fillColor = NSColor(red: 0.94, green: 0.99, blue: 1.0, alpha: 1).cgColor
            eye.shadowColor = Self.cyanBright
            eye.shadowOpacity = 0.72
            eye.shadowRadius = 4.5
            eye.shadowOffset = .zero
            faceLayer.addSublayer(eye)
        }

        for smile in [leftSmile, rightSmile] {
            smile.fillColor = nil
            smile.strokeColor = NSColor(red: 0.96, green: 0.99, blue: 1.0, alpha: 1).cgColor
            smile.lineCap = .round
            smile.shadowColor = Self.pink
            smile.shadowOpacity = 0.75
            smile.shadowRadius = 4.0
            smile.shadowOffset = .zero
            smile.opacity = 0
            faceLayer.addSublayer(smile)
        }

        // 4d) Aide 상징 5막대 음성 파형 (입/파형 공용)
        for _ in 0..<5 {
            let bar = CALayer()
            bar.backgroundColor = NSColor.white.withAlphaComponent(0.95).cgColor
            bar.shadowColor = Self.cyanBright
            bar.shadowOpacity = 0.55
            bar.shadowRadius = 3
            bar.shadowOffset = .zero
            faceLayer.addSublayer(bar)
            waveBars.append(bar)
        }
    }

    private func layoutLayers() {
        let s = stageSize / 96.0
        let cx = stageSize / 2
        let cy = stageSize / 2 + 2.5 * s
        let podW = 68 * s
        let podH = 60 * s
        let cornerR = 22.5 * s

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        stageLayer.frame = CGRect(x: 0, y: 0, width: stageSize, height: stageSize)
        rippleLayer.frame = stageLayer.bounds

        // 바닥 그림자
        let shW = 44 * s, shH = 7.5 * s
        shadowLayer.bounds = CGRect(x: 0, y: 0, width: shW, height: shH)
        shadowLayer.position = CGPoint(x: cx, y: 10 * s)
        shadowLayer.path = CGPath(ellipseIn: shadowLayer.bounds, transform: nil)

        // 뒤쪽 후광
        let auraD = 88 * s
        auraLayer.frame = CGRect(x: cx - auraD / 2, y: cy - auraD / 2, width: auraD, height: auraD)

        // 포드
        podLayer.bounds = CGRect(x: 0, y: 0, width: podW, height: podH)
        podLayer.position = CGPoint(x: cx, y: cy)
        podLayer.shadowRadius = 7 * s
        podLayer.shadowOffset = CGSize(width: 0, height: -4 * s)

        // 글래스 몸체
        bodyLayer.frame = podLayer.bounds
        bodyLayer.cornerRadius = cornerR
        bodyFill.frame = bodyLayer.bounds
        innerGlow.frame = bodyLayer.bounds
        specularLayer.frame = CGRect(x: 0, y: podH - 28 * s, width: podW, height: 28 * s)

        // 이마 미니 'A' 마크 (AppIcon의 A 프레임을 미니멀하게 오마주)
        let aW = 7.2 * s, aH = 5.6 * s
        let aPath = CGMutablePath()
        aPath.move(to: CGPoint(x: -aW / 2, y: -aH / 2))
        aPath.addLine(to: CGPoint(x: -aW * 0.08, y: aH / 2))
        aPath.addLine(to: CGPoint(x: aW * 0.08, y: aH / 2))
        aPath.addLine(to: CGPoint(x: aW / 2, y: -aH / 2))
        crestLayer.path = aPath
        crestLayer.lineWidth = max(1.0, 1.25 * s)
        crestLayer.position = CGPoint(x: podW / 2, y: podH - 7.8 * s)

        // 무지개빛 유리 테두리 (bodyLayer와 동일한 continuous superellipse)
        rimContainer.frame = podLayer.bounds
        let diag = ceil(hypot(podW, podH)) + 6 * s
        rimGradient.bounds = CGRect(x: 0, y: 0, width: diag, height: diag)
        rimGradient.position = CGPoint(x: podW / 2, y: podH / 2)
        rimMask.frame = podLayer.bounds
        rimMask.cornerRadius = cornerR
        rimMask.borderWidth = max(1.5, 2.2 * s)

        // 얼굴 컨테이너
        faceLayer.bounds = podLayer.bounds
        faceLayer.position = CGPoint(x: podW / 2, y: podH / 2)

        // 두 눈
        let eyeW = 8.4 * s, eyeH = 12.2 * s
        let eyeY = podH * 0.56
        let eyeDX = 12.6 * s
        let eyeRect = CGRect(x: -eyeW / 2, y: -eyeH / 2, width: eyeW, height: eyeH)
        let eyePath = CGPath(roundedRect: eyeRect, cornerWidth: eyeW / 2, cornerHeight: eyeW / 2, transform: nil)
        leftEye.path = eyePath
        rightEye.path = eyePath
        leftEye.position = CGPoint(x: podW / 2 - eyeDX, y: eyeY)
        rightEye.position = CGPoint(x: podW / 2 + eyeDX, y: eyeY)
        leftEye.shadowRadius = 4.2 * s
        rightEye.shadowRadius = 4.2 * s

        // 웃는 눈 (^ ^)
        let smW = 10.6 * s, smH = 5.4 * s
        let smilePath = CGMutablePath()
        smilePath.move(to: CGPoint(x: -smW / 2, y: -smH * 0.3))
        smilePath.addQuadCurve(to: CGPoint(x: smW / 2, y: -smH * 0.3), control: CGPoint(x: 0, y: smH * 1.15))
        for (layer, dx) in [(leftSmile, -eyeDX), (rightSmile, eyeDX)] {
            layer.path = smilePath
            layer.lineWidth = max(1.8, 2.7 * s)
            layer.position = CGPoint(x: podW / 2 + dx, y: eyeY + 0.5 * s)
            layer.shadowRadius = 3.8 * s
        }

        // 발그레한 볼 (호버/웃을 때)
        let bW = 10.5 * s, bH = 5.5 * s
        let blushPath = CGPath(ellipseIn: CGRect(x: -bW / 2, y: -bH / 2, width: bW, height: bH), transform: nil)
        leftBlush.path = blushPath
        rightBlush.path = blushPath
        leftBlush.position = CGPoint(x: podW / 2 - eyeDX - 4.2 * s, y: eyeY - 9.2 * s)
        rightBlush.position = CGPoint(x: podW / 2 + eyeDX + 4.2 * s, y: eyeY - 9.2 * s)

        // Aide 상징 5막대 음성 파형 (미세한 미소 곡선 배치)
        let barW = max(2.0, 2.7 * s)
        let barMaxH = 10.8 * s
        let barSpacing = 5.4 * s
        let barY = podH * 0.24
        let smileCurveY: [CGFloat] = [1.1 * s, 0.35 * s, 0, 0.35 * s, 1.1 * s]
        for (i, bar) in waveBars.enumerated() {
            let offset = CGFloat(i - 2) * barSpacing
            bar.bounds = CGRect(x: 0, y: 0, width: barW, height: barMaxH)
            bar.position = CGPoint(x: podW / 2 + offset, y: barY + smileCurveY[i])
            bar.cornerRadius = barW / 2
            bar.shadowRadius = 2.6 * s
        }

        applyContentsScale(window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2)
        CATransaction.commit()
    }

    private func applyContentsScale(_ scale: CGFloat) {
        let all: [CALayer] = [stageLayer, shadowLayer, auraLayer, podLayer, bodyLayer,
                              crestLayer, rimMask, leftEye, rightEye, leftSmile, rightSmile, leftBlush, rightBlush] + waveBars
        for l in all { l.contentsScale = scale }
    }

    // MARK: - Silky GPU Loop Animations (WindowServer 60~120fps, 0% CPU)

    private func installIdleLoopAnimations() {
        let s = stageSize / 96.0
        let baseY = stageSize / 2 + 2.5 * s

        // 1) 부드러운 공중 부유 (위아래 둥실둥실)
        let floatAnim = CABasicAnimation(keyPath: "position.y")
        floatAnim.fromValue = baseY - 2.8 * s
        floatAnim.toValue = baseY + 3.2 * s
        floatAnim.duration = 2.4
        floatAnim.autoreverses = true
        floatAnim.repeatCount = .infinity
        floatAnim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        podLayer.add(floatAnim, forKey: "floatY")

        // 2) 바닥 그림자 동기화 (올라갈수록 작고 연하게)
        let shScale = CABasicAnimation(keyPath: "transform.scale")
        shScale.fromValue = 1.04
        shScale.toValue = 0.84
        shScale.duration = 2.4
        shScale.autoreverses = true
        shScale.repeatCount = .infinity
        shScale.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        shadowLayer.add(shScale, forKey: "shadowScale")

        let shOp = CABasicAnimation(keyPath: "opacity")
        shOp.fromValue = Float(0.36)
        shOp.toValue = Float(0.18)
        shOp.duration = 2.4
        shOp.autoreverses = true
        shOp.repeatCount = .infinity
        shOp.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        shadowLayer.add(shOp, forKey: "shadowOpacity")

        // 3) 미세한 호흡 스케일
        let breathe = CABasicAnimation(keyPath: "transform.scale")
        breathe.fromValue = 0.992
        breathe.toValue = 1.018
        breathe.duration = 3.2
        breathe.autoreverses = true
        breathe.repeatCount = .infinity
        breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        bodyLayer.add(breathe, forKey: "breathe")

        // 4) 유리 테두리 무지개빛 회전
        installRimSpin(duration: 8.5)
    }

    private func installRimSpin(duration: CFTimeInterval) {
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        spin.toValue = CGFloat.pi * 2
        spin.duration = duration
        spin.repeatCount = .infinity
        spin.timingFunction = CAMediaTimingFunction(name: .linear)
        rimGradient.add(spin, forKey: "rimSpin")
    }

    // MARK: - State Visuals & Expressions

    private func applyVisualState(animated: Bool) {
        let st = effectiveState
        let smileMode = isHovered && (st == .idle || st == .speaking)

        CATransaction.begin()
        CATransaction.setAnimationDuration(animated ? 0.24 : 0)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))

        // 1) 눈 & 웃는 표정 전환
        let showSmile = smileMode
        leftEye.opacity = showSmile ? 0 : 1
        rightEye.opacity = showSmile ? 0 : 1
        leftSmile.opacity = showSmile ? 1 : 0
        rightSmile.opacity = showSmile ? 1 : 0
        leftBlush.opacity = showSmile ? 1 : 0
        rightBlush.opacity = showSmile ? 1 : 0

        // 눈 크기·모양 (상태별 감정 표현)
        let eyeTransform: CATransform3D = {
            switch st {
            case .listening: return CATransform3DMakeScale(1.08, 1.12, 1)
            case .thinking, .working: return CATransform3DMakeScale(1.02, 0.72, 1)
            case .speaking: return CATransform3DMakeScale(1.04, 0.94, 1)
            case .error: return CATransform3DMakeScale(1.12, 0.78, 1)
            case .idle: return CATransform3DIdentity
            }
        }()
        leftEye.transform = eyeTransform
        rightEye.transform = eyeTransform

        let eyeGlowColor: CGColor = {
            switch st {
            case .listening: return Self.cyanBright
            case .thinking, .working: return Self.violet
            case .speaking: return Self.pink
            case .error: return Self.coral
            case .idle: return Self.teal
            }
        }()
        leftEye.shadowColor = eyeGlowColor
        rightEye.shadowColor = eyeGlowColor

        // 2) 뒤쪽 후광 & 테두리 속도
        switch st {
        case .idle:
            auraLayer.opacity = isHovered ? 0.62 : 0.36
            auraLayer.colors = isHovered
                ? [Self.pink.copy(alpha: 0.44)!, Self.violet.copy(alpha: 0.22)!, NSColor.clear.cgColor]
                : [Self.teal.copy(alpha: 0.40)!, Self.violet.copy(alpha: 0.18)!, NSColor.clear.cgColor]
            installRimSpin(duration: isHovered ? 4.2 : 8.5)
        case .listening:
            auraLayer.opacity = 0.78
            auraLayer.colors = [Self.cyanBright.copy(alpha: 0.58)!, Self.teal.copy(alpha: 0.24)!, NSColor.clear.cgColor]
            installRimSpin(duration: 3.0)
        case .thinking, .working:
            auraLayer.opacity = 0.72
            auraLayer.colors = [Self.violet.copy(alpha: 0.56)!, Self.pink.copy(alpha: 0.28)!, NSColor.clear.cgColor]
            installRimSpin(duration: st == .working ? 1.8 : 2.5)
        case .speaking:
            auraLayer.opacity = 0.68
            auraLayer.colors = [Self.teal.copy(alpha: 0.52)!, Self.pink.copy(alpha: 0.26)!, NSColor.clear.cgColor]
            installRimSpin(duration: 3.4)
        case .error:
            auraLayer.opacity = 0.62
            auraLayer.colors = [Self.coral.copy(alpha: 0.52)!, Self.pink.copy(alpha: 0.18)!, NSColor.clear.cgColor]
            installRimSpin(duration: 10.0)
        }

        // 3) 5막대 파형 상태
        for bar in waveBars { bar.removeAnimation(forKey: "wave") }
        switch st {
        case .idle:
            // 대기: 작고 선명한 Aide 미니 파형 미소
            let restScales: [CGFloat] = isHovered ? [0.34, 0.50, 0.64, 0.50, 0.34] : [0.28, 0.42, 0.56, 0.42, 0.28]
            for (i, bar) in waveBars.enumerated() {
                bar.opacity = isHovered ? 0.88 : 0.62
                bar.transform = CATransform3DMakeScale(1, restScales[i], 1)
                bar.backgroundColor = NSColor.white.withAlphaComponent(0.94).cgColor
            }
        case .thinking, .working:
            // 생각·조작 중: GPU 순차 웨이브 (CPU 0%)
            let period = (st == .working) ? 0.52 : 0.72
            for (i, bar) in waveBars.enumerated() {
                bar.opacity = 0.92
                bar.backgroundColor = NSColor(red: 0.86, green: 0.84, blue: 1.0, alpha: 1).cgColor
                let wave = CABasicAnimation(keyPath: "transform.scale.y")
                wave.fromValue = 0.22
                wave.toValue = (i == 2) ? 0.92 : (i == 1 || i == 3 ? 0.76 : 0.52)
                wave.duration = period
                wave.beginTime = CACurrentMediaTime() + Double(i) * (period * 0.22)
                wave.autoreverses = true
                wave.repeatCount = .infinity
                wave.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                bar.add(wave, forKey: "wave")
            }
        case .listening, .speaking:
            let tint = (st == .listening)
                ? NSColor(red: 0.85, green: 0.99, blue: 1.0, alpha: 1).cgColor
                : NSColor(red: 0.98, green: 0.92, blue: 1.0, alpha: 1).cgColor
            for bar in waveBars {
                bar.opacity = 1.0
                bar.backgroundColor = tint
            }
            updateAudioBars()
        case .error:
            for (i, bar) in waveBars.enumerated() {
                bar.opacity = 0.65
                bar.backgroundColor = Self.coral
                bar.transform = CATransform3DMakeScale(1, i == 2 ? 0.35 : 0.20, 1)
            }
        }

        // 호버 시 살짝 커지며 반김
        let hoverScale: CGFloat = isHovered ? 1.055 : 1.0
        podLayer.transform = CATransform3DConcat(
            CATransform3DMakeRotation(currentTilt, 0, 0, 1),
            CATransform3DMakeScale(hoverScale, hoverScale, 1)
        )

        CATransaction.commit()
    }

    // MARK: - Poke / Tap Reaction

    private func triggerPokeReaction() {
        let s = stageSize / 96.0
        // 1) 탄력 있는 톡 바운스 (GPU 키프레임 — 호버 배율과 자연스럽게 이어짐)
        let base: CGFloat = isHovered ? 1.055 : 1.0
        let bounce = CAKeyframeAnimation(keyPath: "transform.scale")
        bounce.values = [base, base * 0.84, base * 1.09, base * 0.98, base]
        bounce.keyTimes = [0, 0.22, 0.56, 0.82, 1.0]
        bounce.duration = 0.36
        bounce.timingFunction = CAMediaTimingFunction(name: .easeOut)
        podLayer.add(bounce, forKey: "pokeBounce")

        // 2) 바깥으로 퍼지는 물방울색 파동 링
        let ring = CAShapeLayer()
        ring.position = CGPoint(x: stageSize / 2, y: stageSize / 2 + 2.5 * s)
        let r0 = 28 * s, r1 = 46 * s
        let p0 = CGPath(ellipseIn: CGRect(x: -r0, y: -r0, width: r0 * 2, height: r0 * 2), transform: nil)
        let p1 = CGPath(ellipseIn: CGRect(x: -r1, y: -r1, width: r1 * 2, height: r1 * 2), transform: nil)
        ring.path = p0
        ring.fillColor = nil
        ring.strokeColor = Self.teal
        ring.lineWidth = 2.0 * s
        ring.opacity = 0
        rippleLayer.addSublayer(ring)

        let pathAnim = CABasicAnimation(keyPath: "path")
        pathAnim.fromValue = p0
        pathAnim.toValue = p1
        let opAnim = CABasicAnimation(keyPath: "opacity")
        opAnim.fromValue = Float(0.75)
        opAnim.toValue = Float(0)
        let group = CAAnimationGroup()
        group.animations = [pathAnim, opAnim]
        group.duration = 0.5
        group.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.3, 1.0)
        group.isRemovedOnCompletion = true

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak ring] in ring?.removeFromSuperlayer() }
        ring.add(group, forKey: "pokeRipple")
        CATransaction.commit()
    }

    // MARK: - Natural Blink & Gaze Tracking

    private func scheduleNextBlinkIfNeeded() {
        blinkWork?.cancel()
        blinkWork = nil
        guard isWindowVisible, effectiveState == .idle else { return }

        let delay = Double.random(in: 2.8...5.4)
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.isWindowVisible, self.effectiveState == .idle else { return }
                if !self.isHovered { self.performBlink() }
                self.scheduleNextBlinkIfNeeded()
            }
        }
        blinkWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func performBlink() {
        let blink = CAKeyframeAnimation(keyPath: "transform.scale.y")
        let doubleBlink = Int.random(in: 0..<5) == 0
        if doubleBlink {
            blink.values = [1.0, 0.08, 1.0, 0.08, 1.0]
            blink.keyTimes = [0, 0.22, 0.48, 0.74, 1.0]
            blink.duration = 0.32
        } else {
            blink.values = [1.0, 0.08, 1.0]
            blink.keyTimes = [0, 0.48, 1.0]
            blink.duration = 0.16
        }
        blink.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        leftEye.add(blink, forKey: "blink")
        rightEye.add(blink, forKey: "blink")
    }

    private func startPollTimerIfNeeded() {
        guard pollTimer == nil else { return }
        let t = Timer(timeInterval: 0.10, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pollTick() }
        }
        t.tolerance = 0.03
        RunLoop.main.add(t, forMode: .common)
        pollTimer = t
    }

    private func pollTick() {
        guard isWindowVisible else { return }

        // 1) 말하기 상태 전환 감지 (TTS 시작/종료)
        let nextEff = computeEffectiveState()
        if nextEff != effectiveState {
            effectiveState = nextEff
            applyVisualState(animated: true)
            syncAudioTimer()
            scheduleNextBlinkIfNeeded()
        }

        // 2) 마우스 시선 추적 + 드래그 기울임 (값이 바뀔 때만 GPU 보간 애니메이션 갱신)
        updateGazeAndTilt()
    }

    private func updateGazeAndTilt() {
        let s = stageSize / 96.0
        let podW = 68 * s, podH = 60 * s
        var targetGaze = CGPoint.zero
        var targetTilt: CGFloat = 0

        if let win = window {
            let pt = convert(win.mouseLocationOutsideOfEventStream, from: nil)
            let moved = hypot(pt.x - lastMouseInView.x, pt.y - lastMouseInView.y) > 1.5
            let dragging = abs(model.dragVelocity.dx) + abs(model.dragVelocity.dy) > 15
            guard moved || dragging || currentGaze != .zero || abs(currentTilt) > 0.002 else { return }
            lastMouseInView = pt

            let dx = pt.x - bounds.midX
            let dy = pt.y - bounds.midY
            let dist = hypot(dx, dy)
            let reach = stageSize * 3.2
            if dist > 1, dist < reach {
                let falloff = min(1, dist / (stageSize * 0.9)) * (1 - dist / reach * 0.45)
                let ux = dx / dist
                let uy = dy / dist
                targetGaze = CGPoint(x: ux * 4.4 * s * falloff, y: uy * 3.0 * s * falloff)
                targetTilt = max(-0.075, min(0.075, -ux * 0.045 * falloff))
            }
        }

        // 생각/작업 중에는 호기심 어린 시선 살짝 위쪽
        if effectiveState == .thinking || effectiveState == .working {
            targetGaze.y += 1.6 * s
        }

        // 끌어서 옮길 때 관성 기울임
        let v = model.dragVelocity
        if abs(v.dx) > 20 {
            targetTilt = max(-0.18, min(0.18, -v.dx / 2400))
        }

        let gazeDelta = hypot(targetGaze.x - currentGaze.x, targetGaze.y - currentGaze.y)
        let tiltDelta = abs(targetTilt - currentTilt)
        guard gazeDelta > 0.18 || tiltDelta > 0.004 else { return }

        currentGaze = targetGaze
        currentTilt = targetTilt

        CATransaction.begin()
        CATransaction.setAnimationDuration(0.18)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        faceLayer.position = CGPoint(x: podW / 2 + targetGaze.x, y: podH / 2 + targetGaze.y)
        let hoverScale: CGFloat = isHovered ? 1.055 : 1.0
        podLayer.transform = CATransform3DConcat(
            CATransform3DMakeRotation(targetTilt, 0, 0, 1),
            CATransform3DMakeScale(hoverScale, hoverScale, 1)
        )
        CATransaction.commit()
    }

    // MARK: - Live Audio Waveform (20Hz target updates → GPU 120fps interpolation)

    private func syncAudioTimer() {
        let needAudio = isWindowVisible && (effectiveState == .listening || effectiveState == .speaking)
        if needAudio {
            if audioTimer == nil {
                let t = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated { self?.updateAudioBars() }
                }
                RunLoop.main.add(t, forMode: .common)
                audioTimer = t
            }
        } else {
            audioTimer?.invalidate()
            audioTimer = nil
        }
    }

    private func updateAudioBars() {
        let rawLevel: CGFloat = (effectiveState == .listening) ? model.level : model.outputLevel()
        let energy = min(1.0, max(0.12, rawLevel * 1.35))
        let now = CACurrentMediaTime()
        let baseWeights: [CGFloat] = [0.46, 0.80, 1.0, 0.80, 0.46]

        CATransaction.begin()
        CATransaction.setAnimationDuration(0.065)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        for (i, bar) in waveBars.enumerated() {
            let ripple = CGFloat(0.74 + 0.26 * sin(now * 10.5 + Double(i) * 1.15))
            let scaleY = min(1.15, max(0.20, (0.20 + energy * 0.92) * baseWeights[i] * ripple))
            bar.transform = CATransform3DMakeScale(1, scaleY, 1)
        }
        CATransaction.commit()
    }
}
