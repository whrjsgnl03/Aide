import AppKit
import QuartzCore
import AideCore

/// AI가 화면을 조작할 때 대상 위치를 부드럽게 보여 주는 Aide 물방울 에이전트 커서 + 파동 오버레이.
///
/// 설계 원칙:
/// - **클릭·포커스 무간섭**: `.nonactivatingPanel` + `ignoresMouseEvents = true` 로 사용자 입력을 절대 가로채지 않는다.
/// - **대기 시 CPU 0%**: 숨겨진 상태에서는 `orderOut(nil)` 로 창을 끄고 타이머·애니메이션을 전혀 돌리지 않는다.
///   보이는 동안에도 SwiftUI `TimelineView` 없이 GPU 가속 `CALayer` 애니메이션만 사용한다.
/// - **화면 잔류 방지(이중 자동 숨김)**:
///   1) `SessionController.onTurnEnded` 에서 턴 종료·오류·Esc 시 즉시 페이드아웃.
///   2) 마지막 액션 후 2.2초 무활동 시 자동 페이드아웃(단독 MCP 호출에서도 남지 않음).
/// - **스크린샷 제외**: `NativeScreenCapture` 가 Aide 자체 번들 창을 자동 제외하므로 AI 화면 캡처에 찍히지 않는다.
@MainActor
final class AgentCursor {
    static let shared = AgentCursor()

    enum Action: Sendable {
        case click
        case type
        case scroll
        case drag(to: CGPoint)
    }

    // Aide 물방울 팔레트 (청록 → 보라 → 분홍)
    private static let tealColor = NSColor(red: 0.33, green: 0.80, blue: 0.86, alpha: 1).cgColor
    private static let violetColor = NSColor(red: 0.56, green: 0.47, blue: 0.96, alpha: 1).cgColor
    private static let pinkColor = NSColor(red: 0.96, green: 0.52, blue: 0.76, alpha: 1).cgColor

    private var panel: NSPanel?
    private var rootLayer: CALayer?
    private var effectLayer: CALayer?
    private var cursorLayer: CALayer?
    private var badgeContainer: CALayer?
    private var badgeBg: CAShapeLayer?
    private var badgeText: CATextLayer?

    private var currentScreenFrame: NSRect = .zero
    private var isShown = false
    private var generation: UInt64 = 0
    private var autoHideWork: DispatchWorkItem?

    private init() {}

    /// CoreGraphics 화면 좌표(주 화면 좌상단 원점, +y 아래) 기준으로 에이전트 커서와 파동을 표시한다.
    func show(_ action: Action, at cgPoint: CGPoint, rect cgRect: AXFrame? = nil, label: String? = nil) {
        guard let mainScreen = NSScreen.screens.first else { return }
        let mainH = mainScreen.frame.height
        let appKitPt = CGPoint(x: cgPoint.x, y: mainH - cgPoint.y)
        let targetScreen = NSScreen.screens.first(where: { $0.frame.contains(appKitPt) }) ?? mainScreen

        ensurePanel(for: targetScreen)
        guard let panel, let rootLayer, let cursorLayer else { return }

        generation &+= 1
        autoHideWork?.cancel()
        rootLayer.removeAnimation(forKey: "fadeOut")

        let localPt = localPoint(from: cgPoint, screen: targetScreen, mainHeight: mainH)
        let wasShown = isShown
        isShown = true

        // 뱃지 텍스트·위치 갱신 (화면 오른쪽 끝에서는 커서 왼쪽으로 자동 배치)
        updateBadge(label: label, localPoint: localPt, bounds: targetScreen.frame.size, scale: targetScreen.backingScaleFactor)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rootLayer.opacity = 1
        CATransaction.commit()

        panel.orderFrontRegardless()

        if !wasShown {
            // 처음 나타날 때: 대상 우하단에서 부드럽게 미끄러져 들어오며 페이드인
            let entryPt = CGPoint(x: localPt.x + 22, y: localPt.y - 26)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            cursorLayer.position = entryPt
            cursorLayer.opacity = 0
            cursorLayer.transform = CATransform3DMakeScale(0.8, 0.8, 1)
            CATransaction.commit()

            animateCursorMove(to: localPt, duration: 0.22, fadeIn: true)
        } else {
            let currentPos = cursorLayer.presentation()?.position ?? cursorLayer.position
            let dist = hypot(localPt.x - currentPos.x, localPt.y - currentPos.y)
            let duration = min(0.28, max(0.11, Double(dist) / 2400.0))
            animateCursorMove(to: localPt, duration: duration, fadeIn: false)
        }

        // 대상 요소 테두리 하이라이트 (화면 전체를 덮는 초대형 컨테이너는 제외)
        if let cgRect {
            let lr = localRect(from: cgRect, screen: targetScreen, mainHeight: mainH)
            let screenArea = targetScreen.frame.width * targetScreen.frame.height
            let rectArea = lr.width * lr.height
            if lr.width >= 6, lr.height >= 6, rectArea < screenArea * 0.82 {
                spawnRectHighlight(rect: lr, action: action)
            }
        }

        switch action {
        case .click:
            animatePressBounce(delay: 0.06)
            spawnRipple(at: localPt, primaryColor: Self.tealColor, secondaryColor: Self.pinkColor, maxRadius: 34, doubleRing: true)
        case .type:
            spawnRipple(at: localPt, primaryColor: Self.violetColor, secondaryColor: Self.tealColor, maxRadius: 24, doubleRing: false)
        case .scroll:
            spawnRipple(at: localPt, primaryColor: Self.tealColor, secondaryColor: Self.violetColor, maxRadius: 26, doubleRing: false)
        case .drag(let endCG):
            let endLocal = localPoint(from: endCG, screen: targetScreen, mainHeight: mainH)
            animatePressBounce(delay: 0.04)
            spawnRipple(at: localPt, primaryColor: Self.tealColor, secondaryColor: Self.violetColor, maxRadius: 26, doubleRing: false)
            spawnDragTrail(from: localPt, to: endLocal)
            // 드래그 끝점으로 부드럽게 이동 + 도착 파동
            let dragGen = generation
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
                guard let self, self.generation == dragGen, self.isShown else { return }
                self.animateCursorMove(to: endLocal, duration: 0.24, fadeIn: false)
                self.spawnRipple(at: endLocal, primaryColor: Self.pinkColor, secondaryColor: Self.violetColor, maxRadius: 30, doubleRing: true)
            }
        }

        scheduleAutoHide()
    }

    /// 커서를 부드럽게 페이드아웃하고 오버레이 창을 닫아 CPU 사용량을 0%로 돌려놓는다.
    func hide() {
        autoHideWork?.cancel()
        autoHideWork = nil
        guard isShown, let panel, let rootLayer else { return }
        isShown = false
        generation &+= 1
        let hideGen = generation

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.generation == hideGen, !self.isShown else { return }
                self.effectLayer?.sublayers?.forEach { $0.removeFromSuperlayer() }
                panel.orderOut(nil)
            }
        }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = rootLayer.presentation()?.opacity ?? rootLayer.opacity
        fade.toValue = Float(0)
        fade.duration = 0.22
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        rootLayer.opacity = 0
        rootLayer.add(fade, forKey: "fadeOut")
        CATransaction.commit()
    }

    private func scheduleAutoHide() {
        autoHideWork?.cancel()
        let gen = generation
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.generation == gen else { return }
                self.hide()
            }
        }
        autoHideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: work)
    }

    // MARK: - Panel & Layer Setup

    private func ensurePanel(for screen: NSScreen) {
        if panel == nil {
            let p = NSPanel(contentRect: screen.frame,
                            styleMask: [.nonactivatingPanel, .borderless],
                            backing: .buffered, defer: false)
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = false
            p.ignoresMouseEvents = true
            p.hidesOnDeactivate = false
            p.level = .screenSaver
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

            let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
            view.wantsLayer = true
            let root = CALayer()
            root.frame = view.bounds
            root.contentsScale = screen.backingScaleFactor
            view.layer = root

            let effects = CALayer()
            effects.frame = root.bounds
            root.addSublayer(effects)

            let cursor = buildCursorLayer(scale: screen.backingScaleFactor)
            root.addSublayer(cursor)

            p.contentView = view
            self.panel = p
            self.rootLayer = root
            self.effectLayer = effects
            self.cursorLayer = cursor
            self.currentScreenFrame = screen.frame
        }

        guard let panel, let rootLayer, let effectLayer else { return }
        if currentScreenFrame != screen.frame {
            currentScreenFrame = screen.frame
            panel.setFrame(screen.frame, display: false)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            let localBounds = CGRect(origin: .zero, size: screen.frame.size)
            rootLayer.frame = localBounds
            rootLayer.contentsScale = screen.backingScaleFactor
            effectLayer.frame = localBounds
            badgeText?.contentsScale = screen.backingScaleFactor
            CATransaction.commit()
        }
    }

    private func buildCursorLayer(scale: CGFloat) -> CALayer {
        // 원점 (0, 0) 이 화살표 꼭짓점(클릭 지점)이 되도록 구성한다 (AppKit/CALayer: +y 위, -y 아래)
        let container = CALayer()
        container.bounds = .zero
        container.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        container.shadowColor = NSColor(red: 0.45, green: 0.58, blue: 0.96, alpha: 0.68).cgColor
        container.shadowOpacity = 1
        container.shadowRadius = 9
        container.shadowOffset = .zero

        let arrowPath = Self.makePointerPath()

        // 1) 반투명 다크 글래스 본체 (밝은 문서·다크 모드 모두 선명한 대비)
        let fillLayer = CAShapeLayer()
        fillLayer.path = arrowPath
        fillLayer.fillColor = NSColor(red: 0.09, green: 0.10, blue: 0.16, alpha: 0.90).cgColor
        fillLayer.strokeColor = nil
        container.addSublayer(fillLayer)

        // 2) Aide 물방울 그라데이션 테두리 (청록 → 보라 → 분홍)
        let gradBounds = CGRect(x: -4, y: -28, width: 24, height: 32)
        let rimGradient = CAGradientLayer()
        rimGradient.frame = gradBounds
        rimGradient.colors = [Self.tealColor, Self.violetColor, Self.pinkColor]
        rimGradient.startPoint = CGPoint(x: 0.0, y: 1.0)
        rimGradient.endPoint = CGPoint(x: 1.0, y: 0.0)

        let rimMask = CAShapeLayer()
        var shift = CGAffineTransform(translationX: -gradBounds.minX, y: -gradBounds.minY)
        rimMask.path = arrowPath.copy(using: &shift)
        rimMask.fillColor = nil
        rimMask.strokeColor = NSColor.white.cgColor
        rimMask.lineWidth = 2.0
        rimMask.lineJoin = .round
        rimMask.lineCap = .round
        rimGradient.mask = rimMask
        container.addSublayer(rimGradient)

        // 3) 꼭짓점 미세 하이라이트 점 (액체 유리 광택)
        let glint = CAShapeLayer()
        glint.path = CGPath(ellipseIn: CGRect(x: 2.0, y: -8.5, width: 3.0, height: 3.0), transform: nil)
        glint.fillColor = NSColor.white.withAlphaComponent(0.55).cgColor
        container.addSublayer(glint)

        // 4) 액션 뱃지 필 (커서 옆 작은 글래스 태그)
        let badge = CALayer()
        badge.anchorPoint = CGPoint(x: 0, y: 1)
        badge.position = CGPoint(x: 15, y: -18)

        let bg = CAShapeLayer()
        bg.fillColor = NSColor(red: 0.09, green: 0.10, blue: 0.16, alpha: 0.84).cgColor
        bg.strokeColor = NSColor(red: 0.56, green: 0.62, blue: 0.96, alpha: 0.55).cgColor
        bg.lineWidth = 1.0
        badge.addSublayer(bg)

        // 작은 물방울 점
        let dot = CAGradientLayer()
        dot.frame = CGRect(x: 7, y: 7, width: 6, height: 6)
        dot.cornerRadius = 3
        dot.colors = [Self.tealColor, Self.violetColor, Self.pinkColor]
        dot.startPoint = CGPoint(x: 0, y: 1)
        dot.endPoint = CGPoint(x: 1, y: 0)
        badge.addSublayer(dot)

        let textLayer = CATextLayer()
        textLayer.contentsScale = scale
        textLayer.font = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
        textLayer.fontSize = 10.5
        textLayer.foregroundColor = NSColor.white.withAlphaComponent(0.94).cgColor
        textLayer.alignmentMode = .left
        textLayer.truncationMode = .end
        badge.addSublayer(textLayer)

        container.addSublayer(badge)
        self.badgeContainer = badge
        self.badgeBg = bg
        self.badgeText = textLayer

        return container
    }

    private static func makePointerPath() -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: 0))
        p.addLine(to: CGPoint(x: 0, y: -19.5))
        p.addLine(to: CGPoint(x: 4.8, y: -15.0))
        p.addLine(to: CGPoint(x: 8.1, y: -22.2))
        p.addLine(to: CGPoint(x: 11.2, y: -20.8))
        p.addLine(to: CGPoint(x: 7.9, y: -13.6))
        p.addLine(to: CGPoint(x: 14.5, y: -13.6))
        p.closeSubpath()
        return p
    }

    private func updateBadge(label: String?, localPoint: CGPoint, bounds: CGSize, scale: CGFloat) {
        guard let badgeContainer, let badgeBg, let badgeText else { return }
        let display = (label?.isEmpty == false) ? "Aide · \(label!)" : "Aide"
        let font = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
        let textWidth = ceil((display as NSString).size(withAttributes: [.font: font]).width)
        let height: CGFloat = 20
        let width = max(46, textWidth + 24)

        let flipLeft = localPoint.x + 15 + width > bounds.width - 12
        let flipUp = localPoint.y - 18 - height < 12

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        badgeContainer.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        badgeContainer.anchorPoint = CGPoint(x: flipLeft ? 1 : 0, y: flipUp ? 0 : 1)
        badgeContainer.position = CGPoint(x: flipLeft ? -6 : 15, y: flipUp ? 8 : -18)
        badgeBg.path = CGPath(roundedRect: CGRect(x: 0, y: 0, width: width, height: height),
                              cornerWidth: height / 2, cornerHeight: height / 2, transform: nil)
        badgeText.contentsScale = scale
        badgeText.string = display
        badgeText.frame = CGRect(x: 16, y: 3, width: textWidth + 4, height: 14)
        CATransaction.commit()
    }

    // MARK: - Animations

    private func animateCursorMove(to target: CGPoint, duration: CFTimeInterval, fadeIn: Bool) {
        guard let cursorLayer else { return }
        let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)

        let fromPos = cursorLayer.presentation()?.position ?? cursorLayer.position
        let move = CABasicAnimation(keyPath: "position")
        move.fromValue = NSValue(point: fromPos)
        move.toValue = NSValue(point: target)
        move.duration = duration
        move.timingFunction = timing

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        cursorLayer.position = target
        cursorLayer.add(move, forKey: "glide")

        if fadeIn {
            let op = CABasicAnimation(keyPath: "opacity")
            op.fromValue = Float(0)
            op.toValue = Float(1)
            op.duration = 0.16
            op.timingFunction = CAMediaTimingFunction(name: .easeOut)
            cursorLayer.opacity = 1
            cursorLayer.add(op, forKey: "fadeIn")

            let sc = CABasicAnimation(keyPath: "transform.scale")
            sc.fromValue = 0.8
            sc.toValue = 1.0
            sc.duration = 0.20
            sc.timingFunction = timing
            cursorLayer.transform = CATransform3DIdentity
            cursorLayer.add(sc, forKey: "popIn")
        }
        CATransaction.commit()
    }

    private func animatePressBounce(delay: CFTimeInterval) {
        guard let cursorLayer else { return }
        let press = CAKeyframeAnimation(keyPath: "transform.scale")
        press.values = [1.0, 0.82, 1.04, 1.0]
        press.keyTimes = [0, 0.35, 0.72, 1.0]
        press.duration = 0.22
        press.beginTime = CACurrentMediaTime() + delay
        press.timingFunction = CAMediaTimingFunction(name: .easeOut)
        cursorLayer.add(press, forKey: "pressBounce")
    }

    private func spawnRipple(at center: CGPoint, primaryColor: CGColor, secondaryColor: CGColor,
                             maxRadius: CGFloat, doubleRing: Bool) {
        guard let effectLayer else { return }

        // 1) 부드러운 물방울 채움 플래시
        addTransientCircle(
            to: effectLayer,
            center: center,
            startRadius: 3,
            endRadius: maxRadius * 0.55,
            fillColor: primaryColor.copy(alpha: 0.24),
            strokeColor: nil,
            startLineWidth: 0,
            endLineWidth: 0,
            startOpacity: 0.9,
            duration: 0.34,
            delay: 0
        )

        // 2) 첫 번째 메인 파동 링
        addTransientCircle(
            to: effectLayer,
            center: center,
            startRadius: 4,
            endRadius: maxRadius,
            fillColor: nil,
            strokeColor: primaryColor,
            startLineWidth: 2.4,
            endLineWidth: 0.7,
            startOpacity: 0.92,
            duration: 0.52,
            delay: 0
        )

        // 3) 두 번째 외곽 파동 링 (클릭/드래그 강조)
        if doubleRing {
            addTransientCircle(
                to: effectLayer,
                center: center,
                startRadius: 3,
                endRadius: maxRadius * 1.42,
                fillColor: nil,
                strokeColor: secondaryColor,
                startLineWidth: 1.8,
                endLineWidth: 0.4,
                startOpacity: 0.68,
                duration: 0.58,
                delay: 0.07
            )
        }
    }

    private func addTransientCircle(to parent: CALayer, center: CGPoint,
                                    startRadius: CGFloat, endRadius: CGFloat,
                                    fillColor: CGColor?, strokeColor: CGColor?,
                                    startLineWidth: CGFloat, endLineWidth: CGFloat,
                                    startOpacity: Float, duration: CFTimeInterval, delay: CFTimeInterval) {
        let ring = CAShapeLayer()
        ring.position = center
        let startPath = CGPath(ellipseIn: CGRect(x: -startRadius, y: -startRadius,
                                                 width: startRadius * 2, height: startRadius * 2), transform: nil)
        let endPath = CGPath(ellipseIn: CGRect(x: -endRadius, y: -endRadius,
                                               width: endRadius * 2, height: endRadius * 2), transform: nil)
        ring.path = startPath
        ring.fillColor = fillColor
        ring.strokeColor = strokeColor
        ring.lineWidth = startLineWidth
        ring.opacity = 0
        parent.addSublayer(ring)

        let ease = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.3, 1.0)
        let group = CAAnimationGroup()
        group.duration = duration
        group.beginTime = CACurrentMediaTime() + delay
        group.timingFunction = ease
        group.isRemovedOnCompletion = true

        let pathAnim = CABasicAnimation(keyPath: "path")
        pathAnim.fromValue = startPath
        pathAnim.toValue = endPath

        let opAnim = CABasicAnimation(keyPath: "opacity")
        opAnim.fromValue = startOpacity
        opAnim.toValue = Float(0)

        var anims: [CAAnimation] = [pathAnim, opAnim]
        if strokeColor != nil {
            let lwAnim = CABasicAnimation(keyPath: "lineWidth")
            lwAnim.fromValue = startLineWidth
            lwAnim.toValue = endLineWidth
            anims.append(lwAnim)
        }
        group.animations = anims

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak ring] in
            ring?.removeFromSuperlayer()
        }
        ring.add(group, forKey: "ripple")
        CATransaction.commit()
    }

    private func spawnRectHighlight(rect: CGRect, action: Action) {
        guard let effectLayer else { return }
        let radius = min(9, min(rect.width, rect.height) * 0.25)
        let box = CAShapeLayer()
        box.path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        let tint: CGColor = {
            switch action {
            case .type: return Self.violetColor
            case .scroll: return Self.tealColor
            case .click, .drag: return Self.tealColor
            }
        }()
        box.fillColor = tint.copy(alpha: 0.10)
        box.strokeColor = tint.copy(alpha: 0.85)
        box.lineWidth = 1.8
        box.opacity = 0
        effectLayer.addSublayer(box)

        let op = CAKeyframeAnimation(keyPath: "opacity")
        op.values = [0.0, 1.0, 0.78, 0.0]
        op.keyTimes = [0, 0.16, 0.55, 1.0]
        op.duration = 0.65
        op.timingFunction = CAMediaTimingFunction(name: .easeOut)
        op.isRemovedOnCompletion = true

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak box] in
            box?.removeFromSuperlayer()
        }
        box.add(op, forKey: "highlight")
        CATransaction.commit()
    }

    private func spawnDragTrail(from start: CGPoint, to end: CGPoint) {
        guard let effectLayer else { return }
        let line = CAShapeLayer()
        let p = CGMutablePath()
        p.move(to: start)
        p.addLine(to: end)
        line.path = p
        line.strokeColor = Self.violetColor.copy(alpha: 0.75)
        line.lineWidth = 2.2
        line.lineCap = .round
        line.lineDashPattern = [5, 4]
        line.strokeEnd = 0
        line.opacity = 0
        effectLayer.addSublayer(line)

        let draw = CABasicAnimation(keyPath: "strokeEnd")
        draw.fromValue = 0.0
        draw.toValue = 1.0
        draw.duration = 0.24
        draw.beginTime = 0.12

        let op = CAKeyframeAnimation(keyPath: "opacity")
        op.values = [0.0, 0.9, 0.7, 0.0]
        op.keyTimes = [0, 0.2, 0.65, 1.0]
        op.duration = 0.68

        let group = CAAnimationGroup()
        group.animations = [draw, op]
        group.duration = 0.68
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.isRemovedOnCompletion = true

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak line] in
            line?.removeFromSuperlayer()
        }
        line.add(group, forKey: "dragTrail")
        CATransaction.commit()
    }

    // MARK: - Coordinate Conversion

    private func localPoint(from cgPoint: CGPoint, screen: NSScreen, mainHeight: CGFloat) -> CGPoint {
        CGPoint(x: cgPoint.x - screen.frame.minX,
                y: (mainHeight - cgPoint.y) - screen.frame.minY)
    }

    private func localRect(from cgRect: AXFrame, screen: NSScreen, mainHeight: CGFloat) -> CGRect {
        CGRect(x: cgRect.x - screen.frame.minX,
               y: (mainHeight - (cgRect.y + cgRect.height)) - screen.frame.minY,
               width: cgRect.width,
               height: cgRect.height)
    }
}
