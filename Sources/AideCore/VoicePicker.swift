public struct VoiceInfo: Equatable {
    public let identifier: String, name: String, language: String, quality: Int   // 1 기본, 2 고급, 3 프리미엄
    public init(identifier: String, name: String, language: String, quality: Int) {
        self.identifier = identifier; self.name = name; self.language = language; self.quality = quality
    }
    public var label: String { name + (quality >= 3 ? L(" (프리미엄)", " (Premium)") : quality == 2 ? L(" (고급)", " (Enhanced)") : "") }
}

public enum VoicePicker {
    /// 쓸 수 있는 한국어 목소리 (Siri 목소리는 다른 앱에서 소리가 안 나고, eloquence 는 장난감 목소리라 뺀다)
    public static func choices(_ all: [VoiceInfo], language: AppLanguage = .current) -> [VoiceInfo] {
        all.filter { $0.language.hasPrefix(language.voicePrefix) && !$0.identifier.contains(".siri.") && !$0.identifier.contains(".eloquence.") }
            .sorted { $0.quality > $1.quality }
    }

    public static func best(_ all: [VoiceInfo], saved: String?) -> VoiceInfo? {
        let c = choices(all)
        if let saved, let v = c.first(where: { $0.identifier == saved }) { return v }
        return c.first
    }

    public static func needsDownload(_ all: [VoiceInfo]) -> Bool {
        (choices(all).map(\.quality).max() ?? 0) < 2
    }
}
