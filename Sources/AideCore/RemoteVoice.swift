import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking   // 윈도우·리눅스: URLSession·URLRequest 는 여기
#endif

/// ~/.monorouter.env 의 키/주소
public struct MonoRouterEnv: Equatable {
    public let key: String, base: String
    public init(key: String, base: String) { self.key = key; self.base = base }

    public static func parse(_ text: String) -> MonoRouterEnv? {
        var vals: [String: String] = [:]
        for raw in text.split(separator: "\n") {
            var line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#") || line.isEmpty { continue }
            if line.hasPrefix("export ") { line = String(line.dropFirst(7)) }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let k = String(line[..<eq])
            var v = String(line[line.index(after: eq)...])
            v = v.trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
            vals[k] = v
        }
        guard let key = vals["MONOROUTER_KEY"], !key.isEmpty else { return nil }
        return MonoRouterEnv(key: key, base: vals["MONOROUTER_BASE"] ?? "https://monogpt.kr/api/monorouter")
    }

    public static func load() -> MonoRouterEnv? {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".monorouter.env")
        return (try? String(contentsOf: url, encoding: .utf8)).flatMap(parse)
    }
}

/// 메뉴에서 고른 목소리 (UserDefaults "voice" 값)
public enum VoiceChoice: Equatable {
    case apple(identifier: String)
    case openAI(voice: String)
    case gemini(voice: String)
    case local(voice: String)

    public init(id: String) {
        if id.hasPrefix("openai:") { self = .openAI(voice: String(id.dropFirst(7))) }
        else if id.hasPrefix("gemini:") { self = .gemini(voice: String(id.dropFirst(7))) }
        else if id.hasPrefix("local:") { self = .local(voice: String(id.dropFirst(6))) }
        else { self = .apple(identifier: id) }
    }
    public var id: String {
        switch self {
        case .apple(let i): return i
        case .openAI(let v): return "openai:" + v
        case .gemini(let v): return "gemini:" + v
        case .local(let v): return "local:" + v
        }
    }
}

/// OpenAI gpt-4o-mini-tts (MonoRouter 경유, API 과금)
public enum OpenAITTS {
    public static let voices = ["coral", "nova", "sage", "shimmer", "alloy", "ash", "onyx"]
    static var instructions: String { L("자연스럽고 차분한 한국어로, 친절하게 설명하듯 말해.", "Speak in natural, calm English, kindly, like explaining to a friend.") }

    public static func request(text: String, voice: String, env: MonoRouterEnv) -> URLRequest {
        var r = URLRequest(url: URL(string: env.base + "/v1/audio/speech")!)
        r.httpMethod = "POST"
        r.timeoutInterval = 12
        r.setValue("Bearer \(env.key)", forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["model": "gpt-4o-mini-tts", "voice": voice, "input": text,
                                   "instructions": instructions, "response_format": "mp3"]
        r.httpBody = try? JSONSerialization.data(withJSONObject: body)
        return r
    }
}
