import Foundation

/// Aide 가 따로 기억하는 작은 JSON 파일들 (루틴·예약·한 일 기록). 개발용은 -dev 로 나눈다.
public enum AideFiles {
    public static func url(_ base: String, dev: Bool = ChromeBridgeConfig.isDev) -> URL {
        ChromeBridgeConfig.supportDir.appendingPathComponent(dev ? "\(base)-dev.json" : "\(base).json")
    }

    static func decoder() -> JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }
    static func encoder() -> JSONEncoder {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]; return e
    }

    public static func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let d = try? Data(contentsOf: url) else { return nil }
        return try? decoder().decode(type, from: d)
    }

    public static func save<T: Encodable>(_ value: T, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder().encode(value).write(to: url, options: .atomic)
    }
}

/// 자주 시키는 일에 이름을 붙여 저장한 것. "아침 정리 해 줘" 한마디로 저장된 요청을 그대로 보낸다.
public struct Routine: Codable, Equatable, Sendable {
    public var name: String
    public var request: String
    public var created: Date
    public init(name: String, request: String, created: Date = Date()) {
        self.name = name; self.request = request; self.created = created
    }
}

public enum Routines {
    public static var defaultURL: URL { AideFiles.url("routines") }

    public static func load(_ url: URL = defaultURL) -> [Routine] { AideFiles.load([Routine].self, from: url) ?? [] }
    public static func save(_ list: [Routine], to url: URL = defaultURL) throws { try AideFiles.save(list, to: url) }

    /// 비교용: 소문자, 공백·문장부호 없앰
    public static func key(_ s: String) -> String {
        String(s.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }

    // "해 줘", "실행해", "run" 같은 앞뒤 말 (긴 것부터 벗긴다)
    static let suffixes = ["실행해주세요", "실행해줄래", "실행해줘", "실행해", "실행", "돌려주세요", "돌려줘", "돌려", "시작해줘", "시작해", "시작",
                           "해주세요", "해줄래", "해줘", "하자", "해", "please", "now", "루틴을", "루틴를", "루틴", "routine", "을", "를"]
    static let prefixes = ["루틴", "routine", "run", "start", "do", "the", "my"]

    /// 말한 것이 저장된 루틴 이름(+ "해 줘" 따위)뿐이면 그 루틴
    public static func match(_ transcript: String, in routines: [Routine]) -> Routine? {
        guard !routines.isEmpty else { return nil }
        let names = routines.map { (key($0.name), $0) }.filter { !$0.0.isEmpty }
        var k = key(transcript)
        if let r = names.first(where: { $0.0 == k }) { return r.1 }
        var changed = true
        while changed {
            changed = false
            for s in suffixes where k.hasSuffix(s) && k.count > s.count {
                k = String(k.dropLast(s.count)); changed = true
                if let r = names.first(where: { $0.0 == k }) { return r.1 }
                break
            }
            if changed { continue }
            for p in prefixes where k.hasPrefix(p) && k.count > p.count {
                k = String(k.dropFirst(p.count)); changed = true
                if let r = names.first(where: { $0.0 == k }) { return r.1 }
                break
            }
        }
        return nil
    }

    /// 루틴을 부르면 AI 에 보내는 글
    public static func prompt(for r: Routine) -> String {
        L("[저장된 루틴 \"\(r.name)\" 실행] \(r.request)", "[Running saved routine \"\(r.name)\"] \(r.request)")
    }
}
