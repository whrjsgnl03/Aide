import AppKit
import AideCore

/// 전역 키 이벤트 → 말하기 키 길게 누름 판정(기본 ⌥), 글로 묻기 조합(기본 ⌥⌘), Esc 감지. 키는 설정에서 바꿈. (손쉬운 사용 권한 필요)
final class HotkeyMonitor {
    var onHoldBegan: (() -> Void)?
    var onHoldEnded: (() -> Void)?
    /// 짧게 눌렀다 뗌 → 계속 듣기 시작 (끝은 onHoldEnded)
    var onLatched: (() -> Void)?
    var isLatched: Bool { detector.isLatched }
    func unlatch() { detector.unlatch() }
    var onHoldCancelled: (() -> Void)?
    var onEscape: (() -> Void)?
    /// ⌥⌘: 누르는 순간 / 섞이지 않고 뗌 / 다른 키와 섞임(다른 앱 단축키)
    var onComboPressed: (() -> Void)?
    var onComboReleased: (() -> Void)?
    var onComboCancelled: (() -> Void)?

    private var detector = OptionHoldDetector()
    private var combo = ComboTapDetector()
    private var monitors: [Any] = []
    /// 설정 화면이 단축키를 녹화하는 동안만: 수정키 상태를 여기로 보내고 말하기·창 열기는 안 함
    var recorder: ((ModifierState) -> Void)?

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
            let s = ModifierState(raw: e.modifierFlags.rawValue)
            if let r = recorder { r(s); return }   // 설정에서 새 단축키를 누르는 중 — Aide 는 반응하지 않음
            let hk = AideSettings.holdKey, ck = AideSettings.comboKeys
            emit(combo.flagsChanged(comboDown: ck.allDown(s), anyComboKeyDown: ck.anyDown(s), others: ck.othersDown(s)))
            detector.latchEnabled = AideSettings.tapToTalk
            signal = detector.flagsChanged(optionDown: hk.isDown(s), otherModifiersDown: hk.othersDown(s), at: t)
        case .keyDown:
            if recorder != nil { return }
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
        case .latched: onLatched?()
        case .cancelled: onHoldCancelled?()
        case .none: break
        }
    }
}
