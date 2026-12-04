import AppKit
import AideCore

/// 전역 키 이벤트 → Option 길게 누름 판정, Esc 감지. (손쉬운 사용 권한 필요)
final class HotkeyMonitor {
    var onHoldBegan: (() -> Void)?
    var onHoldEnded: (() -> Void)?
    var onHoldCancelled: (() -> Void)?
    var onEscape: (() -> Void)?
    var onComboTap: (() -> Void)?     // ⌥⌘ 눌렀다 떼기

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
        let t = e.timestamp
        let signal: HoldSignal
        switch e.type {
        case .flagsChanged:
            let f = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if combo.flagsChanged(option: f.contains(.option), command: f.contains(.command),
                                  others: !f.intersection([.control, .shift, .function]).isEmpty) {
                onComboTap?()
            }
            signal = detector.flagsChanged(optionDown: f.contains(.option),
                                           otherModifiersDown: !f.intersection(Self.otherMods).isEmpty, at: t)
        case .keyDown:
            if e.keyCode == 53 { onEscape?() }
            combo.keyDown()
            signal = detector.keyDown(at: t)
        default:
            combo.mouseDown()
            signal = detector.mouseDown(at: t)
        }
        apply(signal)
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
