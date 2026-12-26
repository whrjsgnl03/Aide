import Foundation

public enum HoldSignal: Equatable {
    case none
    case scheduleCheck(at: TimeInterval)
    case began
    case latched       // 짧게 눌렀다 뗌 → 다시 누를 때까지 계속 듣기 (끝나면 .ended)
    case ended
    case cancelled     // 듣던 중 다른 키/클릭 → 타이핑으로 보고 취소
}

/// Option 단독 길게 누름 판정. 시간은 호출자가 넘겨준다(테스트 가능).
public struct OptionHoldDetector {
    private enum State: Equatable {
        case idle
        case pending(deadline: TimeInterval)
        case invalidated        // 이번 누름은 무효, Option 뗄 때까지 무시
        case holding
        case latched                        // 손을 떼고 계속 듣는 중
        case latchedPress(clean: Bool)      // 듣는 중에 다시 누름. 다른 키가 섞이면 단축키로 보고 계속 듣는다
    }

    public let threshold: TimeInterval
    private var state: State = .idle

    /// 짧게 눌러 계속 듣기 (설정)
    public var latchEnabled: Bool

    public init(threshold: TimeInterval = 0.4, latchEnabled: Bool = false) { self.threshold = threshold; self.latchEnabled = latchEnabled }

    public var isHolding: Bool { state == .holding }
    public var isLatched: Bool {
        switch state { case .latched, .latchedPress: return true; default: return false }
    }

    /// 밖에서 듣기를 끝냈을 때 (Esc, 대화 창 열기, 오류)
    public mutating func unlatch() {
        switch state {
        case .latched: state = .idle
        case .latchedPress: state = .invalidated
        default: break
        }
    }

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
            if otherModifiersDown { state = optionDown ? .invalidated : .idle; return .none }
            if !optionDown {
                state = latchEnabled ? .latched : .idle
                return latchEnabled ? .latched : .none
            }
            return .none
        case .latched:
            if optionDown { state = .latchedPress(clean: !otherModifiersDown) }
            return .none
        case .latchedPress(let clean):
            if !optionDown { state = clean && !otherModifiersDown ? .idle : .latched; return state == .idle ? .ended : .none }
            if otherModifiersDown { state = .latchedPress(clean: false) }
            return .none
        case .invalidated:
            if !optionDown { state = .idle }
            return .none
        case .holding:
            if !optionDown { state = .idle; return .ended }
            if otherModifiersDown { state = .invalidated; return .cancelled }
            return .none
        }
    }

    public mutating func keyDown(at t: TimeInterval) -> HoldSignal { interruptByInput() }

    public mutating func mouseDown(at t: TimeInterval) -> HoldSignal { interruptByInput() }

    private mutating func interruptByInput() -> HoldSignal {
        switch state {
        case .pending: state = .invalidated; return .none
        case .holding: state = .invalidated; return .cancelled
        case .latchedPress: state = .latchedPress(clean: false); return .none
        default: return .none
        }
    }

    public mutating func deadline(at t: TimeInterval) -> HoldSignal {
        if case .pending(let d) = state, abs(d - t) < 0.0001 {
            state = .holding
            return .began
        }
        return .none
    }
}

/// ⌥ 를 길게 눌렀다 뗐는데 받아쓴 말이 없을 때: 거의 소리가 없었거나 아주 짧았으면 실수로 누른 것 →
/// "못 알아들었어요" 를 띄우지 않고 조용히 닫는다. (실사용 로그: 실패 24번이 모두 짧거나 조용했고, 진짜 질문은 전부 길고 컸다)
public enum AccidentalHold {
    public static let quietPeak: Float = 0.08
    public static let shortBuffers = 15
    public static func isAccidental(transcript: String, peak: Float, buffers: Int) -> Bool {
        transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (peak < quietPeak || buffers < shortBuffers)
    }
}
