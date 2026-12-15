import Foundation

public enum AgentEvent: Equatable {
    case session(String)         // 대화 ID (다시 켤 때 이어 붙이기용)
    case messageStarted          // 새 답 메시지 시작: 앞서 나온 중간 말을 다음 글로 갈아끼운다
    case textDelta(String)
    case toolUse(name: String, detail: String? = nil)   // detail: 무엇에 썼는지 짧게 (한 일 기록용)
    case turnFinished
    case error(String)
    case exited
}

/// 상주 CLI 하나. 계약:
/// - onEvent는 메인 스레드에서 호출한다.
/// - interrupt() 뒤에는 반드시 그 턴의 .turnFinished 또는 .error 또는 .exited 를 한 번 보낸다.
public protocol AgentBackend: AnyObject {
    var onEvent: ((AgentEvent) -> Void)? { get set }
    func start() throws
    func send(_ userTurn: String) throws
    /// 질문과 함께 화면 사진을 보낸다 (지원하지 않으면 글만)
    func send(_ userTurn: String, image: URL?) throws
    func interrupt()
    func stop()
    /// interrupt() 가 프로세스를 끝내는가 (AGY). 그렇다면 다음 질문은 새 프로세스에 보낸다
    var interruptEndsProcess: Bool { get }
}

public extension AgentBackend {
    var interruptEndsProcess: Bool { false }
    func send(_ userTurn: String, image: URL?) throws { try send(userTurn) }
}

public protocol Speaker: AnyObject {
    func speak(_ text: String)
    func stop()
}

public enum BubblePhase: Equatable {
    case hidden, listening, typing, thinking, looking, working, answered
    case error(String)
}
