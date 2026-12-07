import Foundation

/// 화면 글자 인식(OCR) 결과에서 AI 가 말한 글자를 찾는다.
/// OCR 은 기호를 바꾸고(→ 를 -, · 를 •) 비슷한 글자를 헷갈린다(빛→빚) — 기호는 빼고, 다섯 글자에 하나 정도 틀려도 맞다고 본다.
public enum TextMatch {
    static func keep(_ c: Character) -> Bool { c.isLetter || c.isNumber }

    public static func normalize(_ s: String) -> String { String(s.lowercased().filter(keep)) }

    /// text 안에서 query 에 맞는 범위 (원래 글 기준). 없으면 nil
    public static func find(_ query: String, in text: String) -> Range<String.Index>? {
        let q = Array(normalize(query))
        guard !q.isEmpty else { return nil }
        var flat: [Character] = [], map: [String.Index] = []
        for i in text.indices where keep(text[i]) {
            let low = Array(String(text[i]).lowercased())
            guard low.count == 1 else { continue }
            flat.append(low[0]); map.append(i)
        }
        guard flat.count >= q.count else { return nil }
        let allowed = q.count >= 4 ? max(1, q.count / 5) : 0
        var best: (start: Int, miss: Int)?
        for s in 0...(flat.count - q.count) {
            var miss = 0
            for k in 0..<q.count where flat[s + k] != q[k] {
                miss += 1
                if miss > allowed { break }
            }
            if miss <= allowed, best == nil || miss < best!.miss { best = (s, miss); if miss == 0 { break } }
        }
        guard let b = best else { return nil }
        return map[b.start]..<text.index(after: map[b.start + q.count - 1])
    }
}
