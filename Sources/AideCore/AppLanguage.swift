import Foundation

/// 앱 언어 (한국어 / English). 메뉴에서 고르고, 안 골랐으면 맥 언어를 따른다.
/// 화면 글자·AI 지시문·음성 인식·호출어·읽어 주는 목소리가 모두 이걸 따른다.
public enum AppLanguage: String, CaseIterable, Sendable {
    case ko, en

    static let key = "appLanguage"

    /// 사용자가 고른 언어 (nil = 맥 언어 따르기)
    public static var chosen: AppLanguage? {
        get { UserDefaults.standard.string(forKey: key).flatMap(AppLanguage.init(rawValue:)) }
        set { UserDefaults.standard.set(newValue?.rawValue, forKey: key) }
    }

    /// 맥 언어가 한국어면 한국어, 아니면 English.
    /// 환경변수 `AIDE_LANG=ko|en` 이 있으면 그걸 따른다 (윈도우·리눅스 실행·CI 시험에서 OS 언어와 상관없이 고정).
    public static func system(_ preferred: [String] = Locale.preferredLanguages,
                              environment: [String: String] = ProcessInfo.processInfo.environment) -> AppLanguage {
        if let forced = environment["AIDE_LANG"].flatMap(AppLanguage.init(rawValue:)) { return forced }
        return (preferred.first ?? "").hasPrefix("ko") ? .ko : .en
    }

    public static var current: AppLanguage { chosen ?? system() }

    public var title: String { self == .ko ? "한국어" : "English" }
    /// 음성 인식 (SFSpeechRecognizer)
    public var speechLocale: String { self == .ko ? "ko-KR" : "en-US" }
    /// 맥 목소리 언어 접두사
    public var voicePrefix: String { rawValue }
    /// Supertonic 언어 태그
    public var ttsLang: String { rawValue }
}

/// 화면 글자 한 쌍 고르기: L("저장", "Save")
public func L(_ ko: String, _ en: String) -> String {
    AppLanguage.current == .ko ? ko : en
}
