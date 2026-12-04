import Foundation

/// 두 문장 이하면 전부, 길면 첫 문장만 읽는다.
public enum SpokenText {
    public static func make(from answer: String) -> String {
        let clean = stripMarkdown(answer).trimmingCharacters(in: .whitespacesAndNewlines)
        let sentences = split(clean)
        if sentences.count <= 2 { return sentences.joined(separator: " ") }
        return sentences[0]
    }

    /// 스트리밍 중인 글에서 지금까지 완성된 문장들 (마지막 조각이 끝맺음으로 끝났을 때만 포함)
    static func completeSentences(_ text: String) -> [String] {
        let clean = stripMarkdown(text)
        var parts = split(clean)
        let trimmed = clean.trimmingCharacters(in: .whitespaces)
        let chars = Array(trimmed)
        let endsDone: Bool = {
            if clean.hasSuffix("\n") { return true }
            guard let last = chars.last, ".!?。".contains(last) else { return false }
            // "3." 처럼 숫자 뒤 마침표는 소수점일 수 있다
            if last == ".", chars.count >= 2, chars[chars.count - 2].isNumber { return false }
            return true
        }()
        if !endsDone, !parts.isEmpty { parts.removeLast() }
        return parts
    }

    /// 다 끝난 글의 모든 문장
    static func allSentences(_ text: String) -> [String] { split(stripMarkdown(text)) }

    static func stripMarkdown(_ s: String) -> String {
        var t = s
        for token in ["**", "__", "`", "#"] { t = t.replacingOccurrences(of: token, with: "") }
        return t
    }

    static func split(_ s: String) -> [String] {
        var result: [String] = []
        var current = ""
        let chars = Array(s)
        for (i, c) in chars.enumerated() {
            if c == "\n" {
                push(&current, into: &result); continue
            }
            current.append(c)
            if ".!?。".contains(c) {
                let next = i + 1 < chars.count ? chars[i + 1] : nil
                if next == nil || next!.isWhitespace { push(&current, into: &result) }
            }
        }
        push(&current, into: &result)
        return result
    }

    private static func push(_ current: inout String, into result: inout [String]) {
        let t = current.trimmingCharacters(in: .whitespaces)
        if !t.isEmpty { result.append(t) }
        current = ""
    }
}
