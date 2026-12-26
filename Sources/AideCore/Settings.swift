import Foundation

public enum Provider: String, CaseIterable, Codable {
    case claude, codex, agy
    public var title: String { ["claude": "Claude", "codex": "Codex", "agy": "AGY"][rawValue]! }
    public var executable: String { rawValue }
    /// 모델 이름 (effort 제외). Codex 는 CLI 가 받아 둔 목록에서.
    public var models: [String] {
        switch self {
        case .claude: return ["haiku", "sonnet", "opus"]
        // agy models 로 확인. 실측(low): helium 6.3~6.6s(2026-12), hydrogen 7.1~8.9s, carbon 10.3s, neon 21s
        case .agy: return ["gemini-helium", "gemini-4-hydrogen", "gemini-4-carbon", "gemini-4-neon"]
        case .codex: return CodexCatalog.current.models
        }
    }

    public func efforts(for model: String?) -> [String] {
        switch self {
        case .claude: return ["low", "medium", "high", "xhigh", "max"]
        case .codex: return model.flatMap { CodexCatalog.current.efforts[$0] } ?? ["low", "medium", "high", "xhigh"]
        case .agy: return model == "gemini-4-carbon" ? ["low", "medium", "high"] : ["low", "medium", "high", "xhigh"]
        }
    }

    public var defaultModel: String? {
        switch self {
        case .claude: return "sonnet"
        case .agy: return "gemini-helium"
        case .codex: return CodexCatalog.current.defaultModel
        }
    }
    public var defaultEffort: String { "low" }

    static let effortOrder = ["low", "medium", "high", "xhigh", "max"]

    /// agy 는 모델 id 에 effort 가 붙는다. 없는 단계면 가장 가까운 단계로.
    public static func agyModelId(_ base: String, effort: String) -> String {
        let allowed = Provider.agy.efforts(for: base)
        if allowed.contains(effort) { return "\(base)-\(effort)" }
        let want = effortOrder.firstIndex(of: effort) ?? 0
        let best = allowed.min { abs((effortOrder.firstIndex(of: $0) ?? 0) - want) < abs((effortOrder.firstIndex(of: $1) ?? 0) - want) } ?? "low"
        return "\(base)-\(best)"
    }

    /// 이전 버전이 저장한 "gemini-4-hydrogen-low" → ("gemini-4-hydrogen", "low")
    public static func splitLegacy(_ id: String) -> (String, String)? {
        for e in effortOrder where id.hasSuffix("-" + e) {
            let base = String(id.dropLast(e.count + 1))
            if Provider.agy.models.contains(base) { return (base, e) }
        }
        return nil
    }

    public static func modelLabel(_ id: String) -> String {
        let names: [String: String] = [
            "haiku": L("Haiku (가장 빠름)", "Haiku (fastest)"), "sonnet": "Sonnet", "opus": L("Opus (가장 똑똑함·느림)", "Opus (smartest, slow)"),
            "gemini-helium": L("Gemini Helium (가장 빠름)", "Gemini Helium (fastest)"),
            "gemini-4-hydrogen": "Gemini 4 Hydrogen",
            "gemini-4-carbon": "Gemini 4 Carbon",
            "gemini-4-neon": L("Gemini 4 Neon (느림)", "Gemini 4 Neon (slow)"),
            "gemini-3.8-flash-tts": L("Gemini 3.8 Flash (음질 좋음)", "Gemini 3.8 Flash (better quality)"),
            "gemini-3.8-flash-lite-tts": L("Gemini 3.8 Flash Lite (더 저렴)", "Gemini 3.8 Flash Lite (cheaper)"),
        ]
        if let n = names[id] ?? CodexCatalog.current.labels[id] { return n }
        return id.prefix(1).uppercased() + id.dropFirst()
    }
}

public enum AideSettings {
    static var d: UserDefaults { .standard }

    public static var provider: Provider {
        get { Provider(rawValue: d.string(forKey: "provider") ?? "") ?? .claude }
        set { d.set(newValue.rawValue, forKey: "provider") }
    }
    public static var speakAnswers: Bool {
        get { d.object(forKey: "speakAnswers") as? Bool ?? true }
        set { d.set(newValue, forKey: "speakAnswers") }
    }
    /// "하이 에이드" 호출어로 자동 깨우기 (기본 켜짐)
    /// 기본은 꺼짐 — 켜 두면 마이크가 계속 듣고 있어서, 새 사용자는 설정 도우미에서 직접 고른다
    /// 블루투스 이어폰이 연결돼 있고 다른 앱이 소리를 안 낼 때 이어폰 마이크로 "하이 에이드"를 듣는다(멀리서도 부르기).
    /// 소리가 나면 바로 내장 마이크로 바꿔 음질을 지킨다. 끄면 항상 내장 마이크.
    public static var earbudsWake: Bool {
        get { d.object(forKey: "earbudsWake") as? Bool ?? false }
        set { d.set(newValue, forKey: "earbudsWake") }
    }
    /// 폰에서 쓰기: 밖에 있는 동안 맥이 잠들지 않게 (관리자 권한 없음)
    public static var awayMode: Bool {
        get { d.object(forKey: "awayMode") as? Bool ?? false }
        set { d.set(newValue, forKey: "awayMode") }
    }
    /// 뚜껑 닫아도 깨어 있기 (전원 연결 시, 처음 한 번 관리자 권한)
    public static var lidAwake: Bool {
        get { d.object(forKey: "lidAwake") as? Bool ?? false }
        set { d.set(newValue, forKey: "lidAwake") }
    }
    /// 말하기 키를 짧게 누르면 다시 누를 때까지 계속 듣기
    public static var tapToTalk: Bool {
        get { d.object(forKey: "tapToTalk") as? Bool ?? true }
        set { d.set(newValue, forKey: "tapToTalk") }
    }
    public static var wakeWordEnabled: Bool {
        get { d.object(forKey: "wakeWordEnabled") as? Bool ?? false }
        set { d.set(newValue, forKey: "wakeWordEnabled") }
    }
    /// 새 버전을 알아서 받아 쉬고 있을 때 설치 (기본 켜짐)
    public static var autoUpdate: Bool {
        get { d.object(forKey: "autoUpdate") as? Bool ?? true }
        set { d.set(newValue, forKey: "autoUpdate") }
    }
    /// 예전 버전(기본 켜짐)을 쓰던 사람은 따로 끈 적이 없으면 켜진 채로 둔다
    public static func migrateWakeWordDefault(existingUser: Bool) {
        if existingUser, d.object(forKey: "wakeWordEnabled") == nil { d.set(true, forKey: "wakeWordEnabled") }
    }
    /// 메뉴바(상단바)에 Aide 아이콘 보이기. 끄면 Dock 에 보이고, Dock 아이콘을 누르면 메인 창이 열린다.
    public static var showMenuBarIcon: Bool {
        get { d.object(forKey: "showMenuBarIcon") as? Bool ?? true }
        set { d.set(newValue, forKey: "showMenuBarIcon") }
    }
    /// 도구: true = 스킬·브라우저·웹·셸 등 전부, false = 빠르게(화면 조작만)
    public static var fullTools: Bool {
        get { d.object(forKey: "fullTools") as? Bool ?? true }
        set { d.set(newValue, forKey: "fullTools") }
    }

    public static func model(for p: Provider) -> String? {
        guard let saved = d.string(forKey: "model.\(p.rawValue)") else { return p.defaultModel }
        if let (base, _) = Provider.splitLegacy(saved) { return base }
        return p.models.contains(saved) ? saved : p.defaultModel
    }
    public static func effort(for p: Provider) -> String {
        let model = self.model(for: p)
        var saved = d.string(forKey: "effort.\(p.rawValue)")
        if saved == nil, let legacy = d.string(forKey: "model.\(p.rawValue)"), let (_, e) = Provider.splitLegacy(legacy) { saved = e }
        if let s = saved, p.efforts(for: model).contains(s) { return s }
        return p.defaultEffort
    }
    /// 사용자가 지정한 CLI 경로 (없으면 자동으로 찾는다)
    public static func customPath(for p: Provider) -> String? { d.string(forKey: "path.\(p.rawValue)") }
    public static func setCustomPath(_ path: String?, for p: Provider) {
        if let path { d.set(path, forKey: "path.\(p.rawValue)") } else { d.removeObject(forKey: "path.\(p.rawValue)") }
    }

    /// 이어 붙일 대화 ID (AI 별)
    public static func session(for p: Provider) -> String? { d.string(forKey: "session.\(p.rawValue)") }
    public static func setSession(_ id: String?, for p: Provider) {
        if let id { d.set(id, forKey: "session.\(p.rawValue)") } else { d.removeObject(forKey: "session.\(p.rawValue)") }
    }

    public static func setEffort(_ e: String, for p: Provider) {
        d.set(e, forKey: "effort.\(p.rawValue)")
    }
    public static func setModel(_ m: String?, for p: Provider) {
        d.set(m, forKey: "model.\(p.rawValue)")
    }
    public static var workspace: URL {
        let url = AidePaths.support.appendingPathComponent("workspace")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
