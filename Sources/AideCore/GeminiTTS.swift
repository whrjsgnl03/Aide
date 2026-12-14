import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking   // 윈도우·리눅스: URLSession·URLRequest 는 여기
#endif

/// Gemini TTS (Google, 사용자 키, 스트리밍 SSE). 오디오는 16-bit PCM, 24kHz, 모노.
public enum GeminiTTS {
    public static let models = ["gemini-3.8-flash-tts", "gemini-3.8-flash-lite-tts"]
    public static var model: String {
        let saved = UserDefaults.standard.string(forKey: "geminiTTSModel")
        return saved.flatMap { models.contains($0) ? $0 : nil } ?? models[0]
    }
    public static let sampleRate: Double = 24000
    public static let voices = ["Kore", "Leda", "Aoede", "Zephyr", "Puck", "Charon", "Fenrir"]

    /// 글만 보낸다. 말투 지시를 앞에 붙이면 그 지시까지 소리 내어 읽는다 (실측).
    public static func request(text: String, voice: String, key: String, model: String = GeminiTTS.model) -> URLRequest {
        let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):streamGenerateContent?alt=sse")!
        var r = URLRequest(url: url)
        r.httpMethod = "POST"
        r.timeoutInterval = 10
        r.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "contents": [["parts": [["text": text]]]],
            "generationConfig": [
                "responseModalities": ["AUDIO"],
                "speechConfig": ["voiceConfig": ["prebuiltVoiceConfig": ["voiceName": voice]]],
            ],
        ]
        r.httpBody = try? JSONSerialization.data(withJSONObject: body)
        return r
    }

    static func json(_ line: String) -> [String: Any]? {
        var s = line.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("data:") { s = String(s.dropFirst(5)).trimmingCharacters(in: .whitespaces) }
        guard s.hasPrefix("{"), let d = s.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: d) as? [String: Any]
    }

    /// SSE 한 줄에서 오디오 바이트
    public static func audio(fromSSELine line: String) -> Data? {
        guard line.hasPrefix("data:"), let obj = json(line),
              let cands = obj["candidates"] as? [[String: Any]] else { return nil }
        var out = Data()
        for c in cands {
            let parts = (c["content"] as? [String: Any])?["parts"] as? [[String: Any]] ?? []
            for p in parts {
                if let b64 = (p["inlineData"] as? [String: Any])?["data"] as? String, let d = Data(base64Encoded: b64) {
                    out.append(d)
                }
            }
        }
        return out.isEmpty ? nil : out
    }

    public static func error(fromSSELine line: String) -> String? {
        (json(line)?["error"] as? [String: Any])?["message"] as? String
    }

    /// 조각이 홀수 바이트로 잘려 와도 샘플(2바이트) 단위로 맞춘다
    public static func takeWholeSamples(_ data: Data, carry: inout Data) -> Data {
        var all = carry + data
        if all.count % 2 == 1 { carry = all.suffix(1); all = all.dropLast(1) } else { carry = Data() }
        return Data(all)
    }

    public static func floatSamples(_ pcm: Data) -> [Float] {
        var out = [Float](repeating: 0, count: pcm.count / 2)
        pcm.withUnsafeBytes { raw in
            for i in 0..<out.count {
                let v = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: i * 2, as: Int16.self))
                out[i] = max(-1, Float(v) / 32767)
            }
        }
        return out
    }
}
