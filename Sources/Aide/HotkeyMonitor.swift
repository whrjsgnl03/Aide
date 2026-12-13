import AppKit
import AideCore

/// 전역 키 이벤트 → Option 길게 누름 판정, Esc 감지. (손쉬운 사용 권한 필요)
final class HotkeyMonitor {
    var onHoldBegan: (() -> Void)?
    var onHoldEnded: (() -> Void)?
    var onHoldCancelled: (() -> Void)?
    var onEscape: (() -> Void)?
    /// ⌥⌘: 누르는 순간 / 섞이지 않고 뗌 / 다른 키와 섞임(다른 앱 단축키)
    var onComboPressed: (() -> Void)?
    var onComboReleased: (() -> Void)?
    var onComboCancelled: (() -> Void)?

    private var detector = OptionHoldDetector()
    private var combo = ComboTapDetector()
    private var monitors: [Any] = []
    private static let otherMods: NSEvent.ModifierFlags = [.command, .control, .shift, .function]

    func start() {
        let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let g = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] e in self?.handle(e) }) {
            monitors.append(g)
        }
        if let l = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in self?.handle(e); return e }) {
            monitors.append(l)
        }
    }

    private func handle(_ e: NSEvent) {
        // AI 가 보낸 키·마우스는 사용자 입력이 아니다 (Esc 로 자기 작업을 멈추지 않게)
        if let cg = e.cgEvent, SyntheticInput.isOwn(userData: cg.getIntegerValueField(.eventSourceUserData)) { return }
        let t = e.timestamp
        let signal: HoldSignal
        switch e.type {
        case .flagsChanged:
            let f = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
            emit(combo.flagsChanged(option: f.contains(.option), command: f.contains(.command),
                                    others: !f.intersection([.control, .shift, .function]).isEmpty))
            signal = detector.flagsChanged(optionDown: f.contains(.option),
                                           otherModifiersDown: !f.intersection(Self.otherMods).isEmpty, at: t)
        case .keyDown:
            if e.keyCode == 53 { onEscape?() }
            emit(combo.keyDown())
            signal = detector.keyDown(at: t)
        default:
            emit(combo.mouseDown())
            signal = detector.mouseDown(at: t)
        }
        apply(signal)
    }

    private func emit(_ e: ComboEvent) {
        switch e {
        case .pressed: onComboPressed?()
        case .released: onComboReleased?()
        case .cancelled: onComboCancelled?()
        case .none: break
        }
    }

    private func apply(_ s: HoldSignal) {
        switch s {
        case .scheduleCheck(let at):
            let delay = max(0, at - ProcessInfo.processInfo.systemUptime)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                self.apply(self.detector.deadline(at: at))
            }
        case .began: onHoldBegan?()
        case .ended: onHoldEnded?()
        case .cancelled: onHoldCancelled?()
        case .none: break
        }
    }
}
