import Foundation

/// 빠른 반응: 질문을 보내자마자 하는 짧은 대답, 기다림 줄이기
public enum Ack {
    public static var phrases: [String] {
        AppLanguage.current == .ko ? ["네, 볼게요.", "잠깐만요.", "네, 알아볼게요."] : ["Sure, let me look.", "One moment.", "Okay, checking."]
    }
    public static func phrase(_ n: Int) -> String { phrases[((n % phrases.count) + phrases.count) % phrases.count] }

    /// Option 을 뗀 뒤 더 듣는 시간 (말끝 잘림 방지)
    public static let releaseTail: TimeInterval = 0.3
    /// 받아쓰기 최종 결과를 기다리는 최대 시간 (넘으면 지금까지 받아 적은 말로 보낸다)
    public static let finalWait: TimeInterval = 0.8
}
