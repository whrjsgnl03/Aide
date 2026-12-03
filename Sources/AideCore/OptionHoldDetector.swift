import Foundation

public enum HoldSignal: Equatable {
    case none
    case scheduleCheck(at: TimeInterval)
    case began
    case ended
}

/// Option 단독 길게 누름 판정. 시간은 호출자가 넘겨준다(테스트 가능).
public struct OptionHoldDetector {
    private enum State: Equatable {
        case idle
        case pending(deadline: TimeInterval)
        case invalidated        // 이번 누름은 무효, Option 뗄 때까지 무시
        case holding
    }

    public let threshold: TimeInterval
    private var state: State = .idle

    public init(threshold: TimeInterval = 0.4) { self.threshold = threshold }

    public var isHolding: Bool { state == .holding }

    public mutating func flagsChanged(optionDown: Bool, otherModifiersDown: Bool, at t: TimeInterval) -> HoldSignal {
        switch state {
        case .idle:
            if optionDown && !otherModifiersDown {
                let d = t + threshold
                state = .pending(deadline: d)
                return .scheduleCheck(at: d)
            }
            if optionDown { state = .invalidated }
            return .none
        case .pending:
            if !optionDown { state = .idle } else if otherModifiersDown { state = .invalidated }
            return .none
        case .invalidated:
            if !optionDown { state = .idle }
            return .none
        case .holding:
            if !optionDown { state = .idle; return .ended }
            return .none
        }
    }

    public mutating func keyDown(at t: TimeInterval) -> HoldSignal {
        if case .pending = state { state = .invalidated }
        return .none
    }

    public mutating func mouseDown(at t: TimeInterval) -> HoldSignal {
        if case .pending = state { state = .invalidated }
        return .none
    }

    public mutating func deadline(at t: TimeInterval) -> HoldSignal {
        if case .pending(let d) = state, abs(d - t) < 0.0001 {
            state = .holding
            return .began
        }
        return .none
    }
}
