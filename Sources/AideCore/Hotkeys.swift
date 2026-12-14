import Foundation

/// 사용자가 고르는 단축키 (수정키만): 말하기 = 키 하나 길게, 글로 묻기 = 둘 이상 함께.
/// 일반 글자 키는 쓰지 않는다 — 전역 감시는 키를 막을 수 없어서 앞 앱에 그 글자가 같이 들어가 버린다.
public enum ModKey: String, CaseIterable, Codable, Sendable {
    case fn, control, option, shift, command   // 표시 순서 (애플 표준 ⌃⌥⇧⌘, fn 은 맨 앞)

    public var symbol: String {
        switch self {
        case .fn: return "fn"
        case .control: return "⌃"
        case .option: return "⌥"
        case .shift: return "⇧"
        case .command: return "⌘"
        }
    }
    /// NSEvent.ModifierFlags 기기 독립 비트
    var flag: UInt {
        switch self {
        case .shift: return 1 << 17
        case .control: return 1 << 18
        case .option: return 1 << 19
        case .command: return 1 << 20
        case .fn: return 1 << 23
        }
    }
    /// 왼쪽/오른쪽 비트 (IOKit NX_DEVICE…KEYMASK). fn 은 하나뿐.
    var sideBits: (left: UInt, right: UInt)? {
        switch self {
        case .control: return (0x01, 0x2000)
        case .shift: return (0x02, 0x04)
        case .command: return (0x08, 0x10)
        case .option: return (0x20, 0x40)
        case .fn: return nil
        }
    }
}

public enum KeySide: String, Codable, Sendable { case either, right }

/// 지금 눌린 수정키들 (왼쪽·오른쪽 구분 포함)
public struct ModifierState: Equatable, Sendable {
    public var down: Set<ModKey>
    public var left: Set<ModKey>
    public var right: Set<ModKey>

    public init(raw: UInt) {
        down = []; left = []; right = []
        for k in ModKey.allCases where raw & k.flag != 0 {
            down.insert(k)
            if let b = k.sideBits {
                if raw & b.left != 0 { left.insert(k) }
                if raw & b.right != 0 { right.insert(k) }
            }
        }
    }
    public static let none = ModifierState(raw: 0)
}

/// 길게 눌러 말하기 키 (하나)
public struct HoldKey: Equatable, Codable, Sendable {
    public var key: ModKey
    public var side: KeySide
    public init(key: ModKey, side: KeySide) { self.key = key; self.side = key == .fn ? .either : side }

    public static let standard = HoldKey(key: .option, side: .either)

    public func isDown(_ s: ModifierState) -> Bool {
        side == .right ? s.right.contains(key) : s.down.contains(key)
    }
    /// 이 키 말고 다른 수정키가 눌렸는가 (오른쪽만 쓰는데 왼쪽 같은 키가 눌린 것도 포함)
    public func othersDown(_ s: ModifierState) -> Bool {
        if !s.down.subtracting([key]).isEmpty { return true }
        return side == .right && s.left.contains(key)
    }
    public var label: String { side == .right ? L("오른쪽 ", "Right ") + key.symbol : key.symbol }
    public var storage: String { side == .right ? key.rawValue + ".right" : key.rawValue }
    public init?(storage: String) {
        let p = storage.split(separator: ".").map(String.init)
        guard let k = p.first.flatMap(ModKey.init(rawValue:)) else { return nil }
        self.init(key: k, side: p.count > 1 && p[1] == "right" ? .right : .either)
    }
}

/// 눌렀다 떼면 글로 묻는 창 (둘 이상 함께, 왼쪽·오른쪽 상관없음)
public struct ComboKeys: Equatable, Codable, Sendable {
    public var keys: Set<ModKey>
    public init(keys: Set<ModKey>) { self.keys = keys }

    public static let standard = ComboKeys(keys: [.option, .command])

    public func allDown(_ s: ModifierState) -> Bool { keys.isSubset(of: s.down) }
    public func anyDown(_ s: ModifierState) -> Bool { !keys.isDisjoint(with: s.down) }
    public func othersDown(_ s: ModifierState) -> Bool { !s.down.subtracting(keys).isEmpty }

    public var label: String { ModKey.allCases.filter(keys.contains).map(\.symbol).joined() }
    public var storage: String { ModKey.allCases.filter(keys.contains).map(\.rawValue).joined(separator: "+") }
    public init?(storage: String) {
        let ks = storage.split(separator: "+").compactMap { ModKey(rawValue: String($0)) }
        guard ks.count >= 2 else { return nil }
        self.init(keys: Set(ks))
    }
}

/// 설정 화면에서 "눌러서 정하기": 한 번 눌렀다 다 뗄 때까지 함께 눌린 키를 모은다.
public struct HotkeyRecorder {
    public enum Result: Equatable { case single(HoldKey), multiple(ComboKeys) }
    private var keys: Set<ModKey> = []
    private var rightUsed: Set<ModKey> = []
    private var leftUsed: Set<ModKey> = []
    public init() {}

    public mutating func feed(_ s: ModifierState) -> Result? {
        keys.formUnion(s.down); rightUsed.formUnion(s.right); leftUsed.formUnion(s.left)
        guard s.down.isEmpty, !keys.isEmpty else { return nil }
        defer { keys = []; rightUsed = []; leftUsed = [] }
        if keys.count == 1, let k = keys.first {
            // 오른쪽 키만 눌렀으면 "오른쪽만" (왼쪽은 글자 입력용으로 남겨 두려는 것), 왼쪽이면 양쪽 다
            let right = rightUsed.contains(k) && !leftUsed.contains(k)
            return .single(HoldKey(key: k, side: right ? .right : .either))
        }
        return .multiple(ComboKeys(keys: keys))
    }
}

public extension AideSettings {
    static var holdKey: HoldKey {
        get { UserDefaults.standard.string(forKey: "holdKey").flatMap(HoldKey.init(storage:)) ?? .standard }
        set { UserDefaults.standard.set(newValue.storage, forKey: "holdKey") }
    }
    static var comboKeys: ComboKeys {
        get { UserDefaults.standard.string(forKey: "comboKeys").flatMap(ComboKeys.init(storage:)) ?? .standard }
        set { UserDefaults.standard.set(newValue.storage, forKey: "comboKeys") }
    }
    static func resetHotkeys() {
        UserDefaults.standard.removeObject(forKey: "holdKey")
        UserDefaults.standard.removeObject(forKey: "comboKeys")
    }
}
