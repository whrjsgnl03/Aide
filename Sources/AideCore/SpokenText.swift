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

    /// 긴 문장을 쉼표에서 나눠 앞부분을 먼저 읽게 한다 (로컬 음성용).
    /// 조각은 maxLength 근처가 되도록 쉼표 단위로 묶는다. 숫자 사이 쉼표(1,200)는 자르지 않는다.
    public static func clauses(_ sentence: String, maxLength: Int) -> [String] {
        guard sentence.count > maxLength else { return [sentence] }
        var parts: [String] = []
        var cur = ""
        let chars = Array(sentence)
        for (i, c) in chars.enumerated() {
            cur.append(c)
            let next: Character? = i + 1 < chars.count ? chars[i + 1] : nil
            let prev: Character? = i > 0 ? chars[i - 1] : nil
            let numberComma = c == "," && (prev?.isNumber ?? false) && (next?.isNumber ?? false)
            if c == ",", !numberComma, next?.isWhitespace ?? false {
                parts.append(cur.trimmingCharacters(in: .whitespaces)); cur = ""
            }
        }
        if !cur.trimmingCharacters(in: .whitespaces).isEmpty { parts.append(cur.trimmingCharacters(in: .whitespaces)) }
        guard parts.count > 1 else { return [sentence] }
        // 첫 조각은 그대로(빨리 읽기 시작), 나머지는 합쳐서 요청 수를 줄인다
        return [parts[0], parts.dropFirst().joined(separator: " ")]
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

/// 답 말풍선을 자동으로 닫기 전 기다릴 시간 — 소리로 안 읽을 때 긴 답이 읽기도 전에 사라지지 않게 (1초에 약 9글자)
public enum ReadingTime {
    public static func seconds(for text: String) -> TimeInterval {
        min(30, max(6, Double(text.count) / 9 + 2))
    }
}
