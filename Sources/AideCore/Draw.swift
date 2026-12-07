import Foundation

/// AI 가 답 안에 넣는 <draw>{JSON}</draw> 그림 명령
public struct Pt: Equatable {
    public var x: Double, y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
}
public struct DRect: Equatable {
    public var x: Double, y: Double, w: Double, h: Double
    public init(_ x: Double, _ y: Double, _ w: Double, _ h: Double) { self.x = x; self.y = y; self.w = w; self.h = h }
}
public enum DrawColor: String { case red, yellow, blue, green, white, orange }
public enum DrawTarget: String { case screen, board }

public enum DrawShape: Equatable {
    case arrow(from: Pt, to: Pt, color: DrawColor)
    case circle(center: Pt, radius: Double, color: DrawColor)
    case box(rect: DRect, color: DrawColor)
    case highlight(rect: DRect, color: DrawColor)
    case text(at: Pt, text: String, size: Double, color: DrawColor)
    case number(at: Pt, n: Int, color: DrawColor)
    case line(points: [Pt], color: DrawColor)
    /// 화면 위 글자를 가리키는 도형 — Aide 가 그 글자 위치를 찾아(OCR) 실제 도형으로 바꾼다
    case anchored(AnchoredShape)
}

/// {"type":"highlight","find":"화면에 보이는 글자"} — 좌표 대신 글자로 가리킨다
public struct AnchoredShape: Equatable {
    public enum Kind: String { case highlight, box, circle, number, arrow, text }
    public var kind: Kind
    public var find: String
    public var color: DrawColor
    public var label: String?      // text 의 글
    public var n: Int?             // number
    public var hint: Pt?           // AI 가 같이 준 대략 위치(같은 글자가 여러 개면 가까운 것)
    public var size: Double

    /// 찾은 글자 상자(화면 좌표, 왼쪽 위 0,0) → 그릴 도형
    public func resolve(_ r: DRect, screenWidth: Double = .infinity) -> DrawShape {
        switch kind {
        case .highlight: return .highlight(rect: DRect(r.x - 3, r.y - 2, r.w + 6, r.h + 4), color: color)
        case .box: return .box(rect: DRect(r.x - 6, r.y - 5, r.w + 12, r.h + 10), color: color)
        case .circle: return .circle(center: Pt(r.x + r.w / 2, r.y + r.h / 2), radius: max(r.w, r.h) / 2 + 10, color: color)
        case .number: return .number(at: Pt(r.x - 18, r.y + r.h / 2), n: n ?? 1, color: color)
        case .arrow: return .arrow(from: Pt(r.x + r.w + 80, r.y + r.h / 2), to: Pt(r.x + r.w + 6, r.y + r.h / 2), color: color)
        case .text:
            let t = label ?? find
            let w = t.reduce(0.0) { $0 + ($1.isASCII ? 0.6 : 1.0) } * size
            let right = r.x + r.w + 16 + w / 2
            if right + w / 2 < screenWidth { return .text(at: Pt(right, r.y + r.h / 2), text: t, size: size, color: color) }
            return .text(at: Pt(r.x + r.w / 2, r.y + r.h + size), text: t, size: size, color: color)   // 오른쪽 자리가 없으면 아래
        }
    }
}

public struct DrawCommand: Equatable {
    public var target: DrawTarget
    public var clear: Bool
    public var shapes: [DrawShape]

    public struct DecodeError: Error {}

    public static func decode(_ json: String) throws -> DrawCommand {
        guard let d = json.data(using: .utf8),
              let o = try JSONSerialization.jsonObject(with: d) as? [String: Any] else { throw DecodeError() }
        let target = DrawTarget(rawValue: o["target"] as? String ?? "") ?? .screen
        let shapes = (o["shapes"] as? [[String: Any]] ?? []).flatMap(shapes)
        return DrawCommand(target: target, clear: o["clear"] as? Bool ?? false, shapes: shapes)
    }

    static func num(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }
    static func pt(_ v: Any?) -> Pt? {
        guard let a = v as? [Any], a.count >= 2, let x = num(a[0]), let y = num(a[1]) else { return nil }
        return Pt(x, y)
    }
    static func rect(_ v: Any?) -> DRect? {
        guard let a = v as? [Any], a.count >= 4, let x = num(a[0]), let y = num(a[1]), let w = num(a[2]), let h = num(a[3]) else { return nil }
        return DRect(x, y, w, h)
    }

    /// 도형 하나 — flow·seq 는 Aide 가 자리를 잡아 여러 도형으로 펼친다
    static func shapes(_ s: [String: Any]) -> [DrawShape] {
        switch s["type"] as? String {
        case "flow": return DrawLayout.flow(s)
        case "seq": return DrawLayout.seq(s)
        default: return shape(s).map { [$0] } ?? []
        }
    }

    static func shape(_ s: [String: Any]) -> DrawShape? {
        let color = DrawColor(rawValue: s["color"] as? String ?? "") ?? .yellow
        if let f = (s["find"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !f.isEmpty,
           let kind = AnchoredShape.Kind(rawValue: s["type"] as? String ?? "") {
            let hint: Pt? = pt(s["at"]) ?? pt(s["center"]) ?? rect(s["rect"]).map { Pt($0.x + $0.w / 2, $0.y + $0.h / 2) }
            return .anchored(AnchoredShape(kind: kind, find: f, color: color, label: s["text"] as? String,
                                           n: s["n"] as? Int, hint: hint, size: num(s["size"]) ?? 18))
        }
        switch s["type"] as? String {
        case "arrow": guard let f = pt(s["from"]), let t = pt(s["to"]) else { return nil }; return .arrow(from: f, to: t, color: color)
        case "circle": guard let c = pt(s["center"]), let r = num(s["radius"]) else { return nil }; return .circle(center: c, radius: r, color: color)
        case "box": guard let r = rect(s["rect"]) else { return nil }; return .box(rect: r, color: color)
        case "highlight": guard let r = rect(s["rect"]) else { return nil }; return .highlight(rect: r, color: color)
        case "text":
            guard let a = pt(s["at"]), let t = s["text"] as? String else { return nil }
            return .text(at: a, text: t, size: num(s["size"]) ?? 18, color: color)
        case "number": guard let a = pt(s["at"]), let n = s["n"] as? Int else { return nil }; return .number(at: a, n: n, color: color)
        case "line":
            let ps = (s["points"] as? [Any] ?? []).compactMap(pt)
            return ps.count >= 2 ? .line(points: ps, color: color) : nil
        default: return nil
        }
    }
}

/// 스트리밍 중인 답에서 <draw> 블록을 빼고(보이거나 읽히지 않게), 그림 명령을 꺼낸다.
/// 블록이 다 닫히길 기다리지 않고 도형 하나가 써질 때마다 바로 내보낸다(그림이 빨리 보이게).
public struct DrawExtractor {
    private var emitted = 0          // 다 내보낸 블록 수
    private var partialShapes = 0    // 쓰는 중인 블록에서 이미 내보낸 도형 수
    static let open = "<draw>", close = "</draw>"

    public init() {}
    public mutating func reset() { emitted = 0; partialShapes = 0 }

    public mutating func process(_ text: String) -> (visible: String, newCommands: [DrawCommand]) {
        var visible = ""
        var commands: [DrawCommand] = []
        var rest = Substring(text)
        var index = 0
        while let o = rest.range(of: Self.open) {
            visible += rest[..<o.lowerBound]
            let after = rest[o.upperBound...]
            guard let c = after.range(of: Self.close) else {
                // 아직 안 닫힘 → 숨기고, 다 써진 도형만 먼저 내보낸다
                if index >= emitted, let cmd = partial(String(after)) { commands.append(cmd) }
                rest = ""; break
            }
            if index >= emitted {
                let body = String(after[..<c.lowerBound])
                if partialShapes == 0 {
                    if let cmd = try? DrawCommand.decode(body) { commands.append(cmd) }
                } else if let d = body.data(using: .utf8),
                          let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] {
                    // 앞부분은 이미 그렸다 → 나머지만
                    let target = DrawTarget(rawValue: o["target"] as? String ?? "") ?? .screen
                    let more = (o["shapes"] as? [[String: Any]] ?? []).dropFirst(partialShapes).flatMap(DrawCommand.shapes)
                    if !more.isEmpty { commands.append(DrawCommand(target: target, clear: false, shapes: more)) }
                }
                partialShapes = 0
            }
            index += 1
            rest = after[c.upperBound...]
        }
        if !rest.isEmpty {
            // 끝이 "<dr" 처럼 여는 태그의 앞부분이면 숨긴다
            var tail = String(rest)
            for k in stride(from: Self.open.count - 1, through: 1, by: -1) where tail.hasSuffix(String(Self.open.prefix(k))) {
                tail.removeLast(k); break
            }
            visible += tail
        }
        emitted = max(emitted, index)
        return (visible, commands)
    }

    /// 쓰는 중인 블록: "target" 이 "shapes" 보다 먼저 나왔을 때만(어디에 그릴지 알아야 하니) 다 써진 도형 객체를 꺼낸다
    private mutating func partial(_ body: String) -> DrawCommand? {
        guard let sk = body.range(of: "\"shapes\""),
              let tk = body.range(of: "\"target\""), tk.lowerBound < sk.lowerBound else { return nil }
        let head = body[..<sk.lowerBound]
        let target: DrawTarget = head.contains("\"board\"") ? .board : .screen
        let clear = head.range(of: #""clear"\s*:\s*true"#, options: .regularExpression) != nil
        guard let lb = body[sk.upperBound...].firstIndex(of: "[") else { return nil }
        // 대괄호 안의 맨 바깥 { … } 들 (문자열 안의 괄호는 무시)
        var objects: [String] = []
        var depth = 0, inStr = false, esc = false
        var start: String.Index?
        var i = body.index(after: lb)
        while i < body.endIndex {
            let ch = body[i]
            if inStr {
                if esc { esc = false } else if ch == "\\" { esc = true } else if ch == "\"" { inStr = false }
            } else if ch == "\"" { inStr = true }
            else if ch == "{" { if depth == 0 { start = i }; depth += 1 }
            else if ch == "}" {
                depth -= 1
                if depth == 0, let s0 = start { objects.append(String(body[s0...i])); start = nil }
            } else if ch == "]", depth == 0 { break }
            i = body.index(after: i)
        }
        guard objects.count > partialShapes else { return nil }
        let first = partialShapes == 0
        let new = objects[partialShapes...].flatMap { o -> [DrawShape] in
            guard let d = o.data(using: .utf8), let dict = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return [] }
            return DrawCommand.shapes(dict)
        }
        partialShapes = objects.count
        guard !new.isEmpty || (first && clear) else { return nil }
        return DrawCommand(target: target, clear: first && clear, shapes: new)
    }
}

/// 그림판(720×440) 자동 배치 — AI 는 내용만 쓰고 좌표는 Aide 가 정한다 (빠르고 깔끔)
enum DrawLayout {
    static let W = 720.0, H = 440.0

    static func color(_ s: [String: Any], _ def: DrawColor) -> DrawColor { DrawColor(rawValue: s["color"] as? String ?? "") ?? def }
    static func textSize(_ t: String, width: Double) -> Double {
        // 한 글자 ≈ 글자 크기 × 0.62 (한글은 거의 1) 로 어림해서 상자에 들어가게
        let units = t.reduce(0.0) { $0 + ($1.isASCII ? 0.58 : 1.0) }
        return max(11, min(18, (width - 12) / max(1, units)))
    }

    /// {"type":"flow","steps":["A","B","C"]} → 왼쪽→오른쪽 상자와 화살표. 4개 넘으면 다음 줄은 오른쪽→왼쪽(지그재그)이라 화살표가 바로 아래로 내려간다.
    static func flow(_ s: [String: Any]) -> [DrawShape] {
        let steps = (s["steps"] as? [Any] ?? []).map { "\($0)" }.filter { !$0.isEmpty }
        guard !steps.isEmpty else { return [] }
        let c = color(s, .blue)
        let perRow = min(4, steps.count)
        let rows = Int((Double(steps.count) / Double(perRow)).rounded(.up))
        let margin = 30.0, gap = 44.0, boxH = 64.0
        let boxW = min(170, (W - 2 * margin - Double(perRow - 1) * gap) / Double(perRow))
        let rowGap = min(70, rows > 1 ? (H - 2 * 30 - Double(rows) * boxH) / Double(rows - 1) : 0)
        let blockH = Double(rows) * boxH + Double(rows - 1) * rowGap
        let top = (H - blockH) / 2
        let gridW = Double(perRow) * boxW + Double(perRow - 1) * gap
        let left = (W - gridW) / 2
        var rects: [DRect] = []
        for i in steps.indices {
            let r = i / perRow, k = i % perRow
            let col = r % 2 == 0 ? k : perRow - 1 - k
            rects.append(DRect(left + Double(col) * (boxW + gap), top + Double(r) * (boxH + rowGap), boxW, boxH))
        }
        var out: [DrawShape] = []
        for (i, t) in steps.enumerated() {
            let b = rects[i]
            out.append(.box(rect: b, color: c))
            out.append(.text(at: Pt(b.x + b.w / 2, b.y + b.h / 2), text: t, size: textSize(t, width: b.w), color: .white))
            guard i + 1 < steps.count else { continue }
            let n = rects[i + 1]
            if abs(n.y - b.y) < 1 {
                if n.x > b.x { out.append(.arrow(from: Pt(b.x + b.w + 4, b.y + b.h / 2), to: Pt(n.x - 4, n.y + n.h / 2), color: .white)) }
                else { out.append(.arrow(from: Pt(b.x - 4, b.y + b.h / 2), to: Pt(n.x + n.w + 4, n.y + n.h / 2), color: .white)) }
            } else {
                out.append(.arrow(from: Pt(b.x + b.w / 2, b.y + b.h + 4), to: Pt(n.x + n.w / 2, n.y - 4), color: .white))
            }
        }
        return out
    }

    /// {"type":"seq","actors":["Client","Server"],"messages":[["Client","Server","SYN"],…]} → 주고받기 그림
    static func seq(_ s: [String: Any]) -> [DrawShape] {
        let actors = (s["actors"] as? [Any] ?? []).map { "\($0)" }
        guard actors.count >= 1 else { return [] }
        let msgs: [(Int, Int, String)] = (s["messages"] as? [[Any]] ?? []).compactMap { m in
            guard m.count >= 2, let a = actors.firstIndex(of: "\(m[0])"), let b = actors.firstIndex(of: "\(m[1])") else { return nil }
            return (a, b, m.count >= 3 ? "\(m[2])" : "")
        }
        let c = color(s, .blue)
        let n = actors.count
        let margin = 90.0
        let xs: [Double] = n == 1 ? [W / 2] : (0..<n).map { margin + Double($0) * (W - 2 * margin) / Double(n - 1) }
        let boxW = min(140, n == 1 ? 140 : (W - 2 * margin) / Double(n - 1) - 16), boxH = 40.0, top = 18.0
        var out: [DrawShape] = []
        let y0 = top + boxH + 42
        let step = msgs.isEmpty ? 0 : min(62, (H - 30 - y0) / Double(max(1, msgs.count - 1)))
        let lifeEnd = min(H - 14, y0 + Double(max(0, msgs.count - 1)) * step + 46)   // 마지막 메시지 조금 아래까지만
        for (i, a) in actors.enumerated() {
            out.append(.box(rect: DRect(xs[i] - boxW / 2, top, boxW, boxH), color: c))
            out.append(.text(at: Pt(xs[i], top + boxH / 2), text: a, size: textSize(a, width: boxW), color: .white))
            out.append(.line(points: [Pt(xs[i], top + boxH), Pt(xs[i], lifeEnd)], color: .white))
        }
        for (k, m) in msgs.enumerated() {
            let y = y0 + Double(k) * step
            let mc = DrawColor.yellow
            if m.0 == m.1 {
                let x = xs[m.0]
                out.append(.line(points: [Pt(x, y), Pt(x + 40, y), Pt(x + 40, y + 18), Pt(x + 4, y + 18)], color: mc))
                if !m.2.isEmpty { out.append(.text(at: Pt(x + 46 + Double(m.2.count) * 4, y + 8), text: m.2, size: 14, color: .white)) }
            } else {
                let dir = m.1 > m.0 ? 1.0 : -1.0
                out.append(.arrow(from: Pt(xs[m.0] + dir * 3, y), to: Pt(xs[m.1] - dir * 3, y), color: mc))
                if !m.2.isEmpty {
                    let w = abs(xs[m.1] - xs[m.0])
                    out.append(.text(at: Pt((xs[m.0] + xs[m.1]) / 2, y - 13), text: m.2, size: min(16, textSize(m.2, width: w)), color: .white))
                }
            }
        }
        return out
    }
}
