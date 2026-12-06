import Foundation

/// "새 대화" 처럼 말/입력 전체가 새 대화 요청인지 (질문 속에 단어가 들어간 경우는 제외)
public enum NewConversationCommand {
    static let phrases = ["새대화", "새대화시작", "새대화시작해", "새대화시작해줘", "새대화해", "새대화해줘",
                          "대화초기화", "대화초기화해줘", "처음부터다시", "새로시작", "새로시작해줘",
                          "newconversation", "newchat", "startover", "startanewconversation", "startanewchat",
                          "resetconversation", "resetthechat", "clearconversation"]

    public static func matches(_ text: String) -> Bool {
        let squashed = text.lowercased().filter { !$0.isWhitespace && !".,!?~。".contains($0) }
        return phrases.contains(squashed)
    }
}
