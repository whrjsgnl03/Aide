import Foundation

// 윈도우·리눅스에는 Combine 이 없다. AideCore 는 ObservableObject/@Published 의 "변화 알림"을 직접 쓰지 않고
// (맥 SwiftUI 화면만 씀) 이름만 필요하므로, 그 OS 에선 값만 담는 작은 대역을 둔다.
// 윈도우·리눅스 화면이 변화를 알아야 할 때는 SessionController 의 콜백(onPhase 등)을 쓴다.
#if !canImport(Combine)
public protocol ObservableObject: AnyObject {}

@propertyWrapper
public struct Published<Value> {
    public var wrappedValue: Value
    public init(wrappedValue: Value) { self.wrappedValue = wrappedValue }
}
#endif

/// 보안 난수 (맥 SecRandomCopyBytes 대신 OS 상관없는 표준 생성기 — 각 OS 의 보안 난수원을 씀)
public func secureRandomBytes(_ count: Int) -> [UInt8] {
    var g = SystemRandomNumberGenerator()
    return (0..<count).map { _ in UInt8.random(in: .min ... .max, using: &g) }
}
