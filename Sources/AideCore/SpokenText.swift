import Foundation

/// 두 문장 이하면 전부, 길면 첫 문장만 읽는다.
public enum SpokenText {
    public static func make(from answer: String) -> String {
        let clean = stripMarkdown(answer).trimmingCharacters(in: .whitespacesAndNewlines)
        let sentences = split(clean)
        if sentences.count <= 2 { return sentences.joined(separator: " ") }
        return sentences[0]
    }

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
