/// ⌥⌘ 를 함께 눌렀다가 (다른 키·클릭 없이) 모두 떼면 true
public struct ComboTapDetector {
    private var armed = false
    private var spoiled = false

    public init() {}

    public mutating func flagsChanged(option: Bool, command: Bool, others: Bool) -> Bool {
        if others { spoiled = true }
        if option && command && !spoiled { armed = true }
        if !option && !command {
            let fire = armed && !spoiled && !others
            armed = false; spoiled = false
            return fire
        }
        return false
    }

    public mutating func keyDown() { spoiled = true }
    public mutating func mouseDown() { spoiled = true }
}
