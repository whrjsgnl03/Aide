/// ⌥⌘ 텍스트 모드 단축키.
/// - 둘만 함께 눌리는 순간 .pressed (창을 바로 띄운다)
/// - 다른 키·클릭·수정키가 섞이면 .cancelled (다른 앱의 ⌥⌘ 단축키였다 → 창을 닫는다)
/// - 섞이지 않고 모두 떼면 .released (입력칸에 키보드를 준다)
public enum ComboEvent: Equatable { case none, pressed, released, cancelled }

public struct ComboTapDetector {
    private enum State { case idle, held, spoiled }
    private var state: State = .idle

    public init() {}

    /// 예전 ⌥⌘ 전용 모양 (테스트가 씀)
    public mutating func flagsChanged(option: Bool, command: Bool, others: Bool) -> ComboEvent {
        flagsChanged(comboDown: option && command, anyComboKeyDown: option || command, others: others)
    }

    /// comboDown = 정한 키가 다 눌림, anyComboKeyDown = 그중 하나라도 눌림, others = 그 밖의 수정키
    public mutating func flagsChanged(comboDown: Bool, anyComboKeyDown: Bool, others: Bool) -> ComboEvent {
        let allUp = !anyComboKeyDown && !others
        switch state {
        case .idle:
            if comboDown && !others { state = .held; return .pressed }
            if others || comboDown { state = .spoiled }
            return .none
        case .held:
            if others { state = .spoiled; return .cancelled }
            if allUp { state = .idle; return .released }
            return .none
        case .spoiled:
            if allUp { state = .idle }
            return .none
        }
    }

    public mutating func keyDown() -> ComboEvent { spoil() }
    public mutating func mouseDown() -> ComboEvent { spoil() }

    private mutating func spoil() -> ComboEvent {
        if state == .held { state = .spoiled; return .cancelled }
        return .none
    }
}
