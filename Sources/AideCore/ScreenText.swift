import Foundation

/// 윈도우·리눅스판 그리기의 "find": 화면 글자 인식 결과(낱말 상자)에서 AI 가 말한 글자를 찾는다.
/// 맥은 Vision(TextAnchor, 앱 쪽)이 같은 일을 한다 — 규칙(앞부분으로 줄여 다시 찾기, 같은 글자면 hint 가까운 것)은 같다.
public struct ScreenTextWord: Equatable, Sendable {
    public var text: String
    public var rect: DRect
    public init(text: String, rect: DRect) { self.text = text; self.rect = rect }
}

public struct ScreenTextLine: Equatable, Sendable {
    public var words: [ScreenTextWord]
    public init(words: [ScreenTextWord]) { self.words = words }
    public var text: String { words.map(\.text).joined(separator: " ") }
}

public enum ScreenText {
    /// aide-win --ocr 출력: {"lines":[{"words":[{"t","x","y","w","h"}]}]}
    public static func decode(_ json: String) -> [ScreenTextLine]? {
        guard let o = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any],
              let lines = o["lines"] as? [[String: Any]] else { return nil }
        let n = { (v: Any?) in (v as? NSNumber)?.doubleValue ?? 0 }
        return lines.map { l in
            ScreenTextLine(words: (l["words"] as? [[String: Any]] ?? []).map {
                ScreenTextWord(text: $0["t"] as? String ?? "", rect: DRect(n($0["x"]), n($0["y"]), n($0["w"]), n($0["h"])))
            })
        }
    }

    /// 글자 → 화면 상자(낱말 상자를 합침). 같은 글자가 여럿이면 hint 에 가까운 것, 없으면 위에서부터 첫째.
    public static func find(_ query: String, hint: Pt?, in lines: [ScreenTextLine]) -> DRect? {
        let q = TextMatch.normalize(query)
        guard !q.isEmpty else { return nil }
        var lengths = [q.count], n = q.count
        let floor = max(4, (q.count + 1) / 2)   // 절반보다 짧게 줄이면 엉뚱한 곳에 붙는다
        while n > floor { n = max(floor, n * 2 / 3); lengths.append(n) }
        for len in lengths {
            let part = String(q.prefix(len))
            let hits = lines.compactMap { box(of: part, in: $0) }
            guard !hits.isEmpty else { continue }
            if let h = hint { return hits.min { dist($0, h) < dist($1, h) } }
            return hits.min { ($0.y, $0.x) < ($1.y, $1.x) }
        }
        return nil
    }

    /// 줄 안에서 찾은 범위에 걸친 낱말들의 상자를 합친다
    static func box(of part: String, in line: ScreenTextLine) -> DRect? {
        let text = line.text
        guard let r = TextMatch.find(part, in: text) else { return nil }
        let a = text.distance(from: text.startIndex, to: r.lowerBound), z = text.distance(from: text.startIndex, to: r.upperBound)
        var start = 0, picked: [DRect] = []
        for w in line.words {
            let end = start + w.text.count
            if end > a && start < z { picked.append(w.rect) }
            start = end + 1
        }
        guard let f = picked.first else { return nil }
        return picked.dropFirst().reduce(f) { u, b in
            let x = min(u.x, b.x), y = min(u.y, b.y)
            return DRect(x, y, max(u.x + u.w, b.x + b.w) - x, max(u.y + u.h, b.y + b.h) - y)
        }
    }

    static func dist(_ r: DRect, _ p: Pt) -> Double {
        let dx = r.x + r.w / 2 - p.x, dy = r.y + r.h / 2 - p.y
        return dx * dx + dy * dy
    }
}

extension DrawShape {
    /// 창(Electron)으로 보낼 모양 — AI 가 쓰는 <draw> JSON 과 같은 꼴(좌표가 모두 정해진 것)
    public var json: [String: Any]? {
        func p(_ v: Pt) -> [Double] { [v.x, v.y] }
        func r(_ v: DRect) -> [Double] { [v.x, v.y, v.w, v.h] }
        switch self {
        case .arrow(let f, let t, let c): return ["type": "arrow", "from": p(f), "to": p(t), "color": c.rawValue]
        case .circle(let c0, let rad, let c): return ["type": "circle", "center": p(c0), "radius": rad, "color": c.rawValue]
        case .box(let v, let c): return ["type": "box", "rect": r(v), "color": c.rawValue]
        case .highlight(let v, let c): return ["type": "highlight", "rect": r(v), "color": c.rawValue]
        case .text(let a, let t, let s, let c): return ["type": "text", "at": p(a), "text": t, "size": s, "color": c.rawValue]
        case .number(let a, let n, let c): return ["type": "number", "at": p(a), "n": n, "color": c.rawValue]
        case .line(let pts, let c): return ["type": "line", "points": pts.map(p), "color": c.rawValue]
        case .anchored: return nil
        }
    }
}
