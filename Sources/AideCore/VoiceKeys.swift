import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking   // 윈도우·리눅스: URLSession·URLRequest 는 여기
#endif

/// 음성 API 키 (메뉴에서 넣은 키, 키체인 보관)
public enum VoiceKeys {
    public enum Kind: String, CaseIterable {
        case gemini, openAI
        /// 키체인 항목 이름 (account 는 "aide")
        public var service: String { self == .gemini ? "aide-gemini-key" : "aide-openai-key" }
        public var title: String { self == .gemini ? "Gemini" : "OpenAI" }
        public var helpURL: String {
            self == .gemini ? "https://aistudio.google.com/apikey" : "https://platform.openai.com/api-keys"
        }
    }

    public static func clean(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    /// OpenAI 음성: 직접 넣은 키가 있으면 OpenAI 로 바로, 없으면 MonoRouter
    public static func openAIConfig(userKey: String?, mono: MonoRouterEnv?) -> MonoRouterEnv? {
        if let k = userKey.flatMap(clean) { return MonoRouterEnv(key: k, base: "https://api.openai.com") }
        return mono
    }

    /// 키가 동작하는지 확인하는 가벼운 요청
    public static func checkRequest(_ kind: Kind, key: String) -> URLRequest {
        var r: URLRequest
        switch kind {
        case .gemini:
            r = URLRequest(url: URL(string: "https://generativelanguage.googleapis.com/v1beta/models?pageSize=1")!)
            r.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        case .openAI:
            r = URLRequest(url: URL(string: "https://api.openai.com/v1/models")!)
            r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        r.timeoutInterval = 10
        return r
    }
}
