import Foundation
import Testing
@testable import AideCore

@Suite struct GeminiTTSTests {
    @Test func choiceRoundTrip() {
        #expect(VoiceChoice(id: "gemini:Kore") == .gemini(voice: "Kore"))
        #expect(VoiceChoice.gemini(voice: "Leda").id == "gemini:Leda")
    }
    @Test func requestShape() throws {
        let r = GeminiTTS.request(text: "안녕", voice: "Kore", key: "k")
        #expect(r.url?.absoluteString == "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash-tts:streamGenerateContent?alt=sse")
        #expect(r.value(forHTTPHeaderField: "x-goog-api-key") == "k")
        let body = try JSONSerialization.jsonObject(with: r.httpBody!) as! [String: Any]
        let text = ((body["contents"] as! [[String: Any]])[0]["parts"] as! [[String: Any]])[0]["text"] as? String
        #expect(text == "안녕")                  // 지시문을 붙이면 그것까지 읽어 버린다
        #expect(body["systemInstruction"] == nil)  // TTS 모델은 지원 안 함 (400)
        let cfg = body["generationConfig"] as! [String: Any]
        #expect(cfg["responseModalities"] as? [String] == ["AUDIO"])
        let voice = (((cfg["speechConfig"] as! [String: Any])["voiceConfig"] as! [String: Any])["prebuiltVoiceConfig"] as! [String: Any])["voiceName"] as? String
        #expect(voice == "Kore")
    }
    @Test func decodesSSEAudioLine() {
        let pcm = Data([0x01, 0x00, 0xFF, 0x7F])
        let line = #"data: {"candidates":[{"content":{"parts":[{"inlineData":{"mimeType":"audio/l16; rate=24000; channels=1","data":""# + pcm.base64EncodedString() + #""}}]}}]}"#
        #expect(GeminiTTS.audio(fromSSELine: line) == pcm)
    }
    @Test func ignoresNonDataLines() {
        #expect(GeminiTTS.audio(fromSSELine: "") == nil)
        #expect(GeminiTTS.audio(fromSSELine: ": keepalive") == nil)
        #expect(GeminiTTS.audio(fromSSELine: #"data: {"candidates":[{"finishReason":"STOP"}]}"#) == nil)
    }
    @Test func sseErrorDetected() {
        #expect(GeminiTTS.error(fromSSELine: #"data: {"error":{"code":429,"message":"quota"}}"#) == "quota")
        #expect(GeminiTTS.error(fromSSELine: #"{"error":{"code":400,"message":"bad"}}"#) == "bad")
    }
    @Test func int16ToFloat() {
        let s = GeminiTTS.floatSamples(Data([0x00, 0x00, 0xFF, 0x7F, 0x00, 0x80]))
        #expect(s.count == 3)
        #expect(s[0] == 0)
        #expect(abs(s[1] - 1.0) < 0.001)
        #expect(s[2] == -1.0)
    }
    @Test func oddByteCarriedOver() {
        var carry = Data()
        let a = GeminiTTS.takeWholeSamples(Data([0x01, 0x02, 0x03]), carry: &carry)
        #expect(a == Data([0x01, 0x02]) && carry == Data([0x03]))
        let b = GeminiTTS.takeWholeSamples(Data([0x04]), carry: &carry)
        #expect(b == Data([0x03, 0x04]) && carry.isEmpty)
    }
}
