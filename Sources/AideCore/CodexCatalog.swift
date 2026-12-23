import Foundation

/// Codex CLI 가 계정별로 받아 두는 모델 목록(~/.codex/models_cache.json). 새 모델이 나와도 Aide 를 고칠 필요가 없다.
public struct CodexCatalog: Equatable, Sendable {
    public var models: [String] = []
    public var labels: [String: String] = [:]
    public var efforts: [String: [String]] = [:]
    public var defaultModel: String?

    private struct Cache: Decodable {
        struct Level: Decodable { let effort: String }
        struct Model: Decodable {
            let slug: String
            let display_name: String?
            let visibility: String?
            let priority: Int?
            let supported_reasoning_levels: [Level]?
        }
        let models: [Model]
    }

    static func parse(cache: Data?, config: String?) -> CodexCatalog {
        var c = CodexCatalog()
        let all = cache.flatMap { try? JSONDecoder().decode(Cache.self, from: $0) }?.models ?? []
        for m in all.filter({ $0.visibility == "list" }).sorted(by: { ($0.priority ?? .max) < ($1.priority ?? .max) }) {
            c.models.append(m.slug)
            c.labels[m.slug] = m.display_name
            let levels = (m.supported_reasoning_levels ?? []).map(\.effort)
            let known = Provider.effortOrder.filter(levels.contains)
            if !known.isEmpty { c.efforts[m.slug] = known }
        }
        c.defaultModel = config.flatMap(configModel) ?? c.models.first
        if let d = c.defaultModel, !c.models.contains(d) { c.models.insert(d, at: 0) }
        return c
    }

    /// config.toml 맨 위의 model = "…" ([표] 안의 것은 프로필·다른 설정)
    private static func configModel(_ text: String) -> String? {
        for line in text.split(whereSeparator: \.isNewline) {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("[") { return nil }
            guard let eq = t.firstIndex(of: "="), t[..<eq].trimmingCharacters(in: .whitespaces) == "model" else { continue }
            let v = t[t.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            guard let q = v.first, q == "\"" || q == "'" else { return nil }
            let name = v.dropFirst().prefix { $0 != q }
            return name.isEmpty ? nil : String(name)
        }
        return nil
    }

    // 설정 화면이 그릴 때마다 부르므로 파일이 바뀌었을 때만 다시 읽는다
    private static let lock = NSLock()
    nonisolated(unsafe) private static var memo: (stamp: [Date?], value: CodexCatalog)?

    public static var current: CodexCatalog {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
        let files = [dir.appendingPathComponent("models_cache.json"), dir.appendingPathComponent("config.toml")]
        let stamp = files.map { (try? FileManager.default.attributesOfItem(atPath: $0.path))?[.modificationDate] as? Date }
        lock.lock(); defer { lock.unlock() }
        if let m = memo, m.stamp == stamp { return m.value }
        let v = parse(cache: try? Data(contentsOf: files[0]), config: try? String(contentsOf: files[1], encoding: .utf8))
        memo = (stamp, v)
        return v
    }
}
