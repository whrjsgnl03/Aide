import Foundation

/// AI 가 답 끝에 사용자에게 되물었는지 — 그러면 음성 모드에서 ⌥ 없이 바로 대답을 듣는다
public enum FollowUp {
    /// 마지막 문장이 물음표로 끝나면 되묻는 것으로 본다 (뒤에 붙은 따옴표·괄호·이모지·마크다운 기호는 무시)
    public static func asksBack(_ answer: String) -> Bool {
        var scalars = Array(answer.unicodeScalars)
        let ignorable = CharacterSet.whitespacesAndNewlines
            .union(CharacterSet(charactersIn: "\"'”’)」』]*_`~>"))
        while let last = scalars.last,
              ignorable.contains(last) || last.properties.isEmojiPresentation || last.value == 0xFE0F {
            scalars.removeLast()
        }
        guard let last = scalars.last else { return false }
        return last == "?" || last == "？"
    }
}
