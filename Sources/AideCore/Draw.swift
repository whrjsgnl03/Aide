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
        let shapes = (o["shapes"] as? [[String: Any]] ?? []).compactMap(shape)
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

    static func shape(_ s: [String: Any]) -> DrawShape? {
        let color = DrawColor(rawValue: s["color"] as? String ?? "") ?? .yellow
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

/// 스트리밍 중인 답에서 <draw> 블록을 빼고(보이거나 읽히지 않게), 완성된 블록은 한 번씩만 꺼낸다
public struct DrawExtractor {
    private var emitted = 0
    static let open = "<draw>", close = "</draw>"

    public init() {}
    public mutating func reset() { emitted = 0 }

    public mutating func process(_ text: String) -> (visible: String, newCommands: [DrawCommand]) {
        var visible = ""
        var commands: [DrawCommand] = []
        var rest = Substring(text)
        var index = 0
        while let o = rest.range(of: Self.open) {
            visible += rest[..<o.lowerBound]
            let after = rest[o.upperBound...]
            guard let c = after.range(of: Self.close) else { rest = ""; break }   // 아직 안 닫힘 → 숨김
            if index >= emitted, let cmd = try? DrawCommand.decode(String(after[..<c.lowerBound])) { commands.append(cmd) }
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
}
