import Foundation
import Testing
@testable import AideCore

@Suite struct RemoteVoiceTests {
    @Test func parsesMonoRouterEnv() {
        let text = "# comment\nMONOROUTER_KEY=abc123\nexport MONOROUTER_BASE=\"https://x.test/api\"\nOTHER=1\n"
        let env = MonoRouterEnv.parse(text)
        #expect(env?.key == "abc123")
        #expect(env?.base == "https://x.test/api")
    }
    @Test func missingKeyIsNil() {
        #expect(MonoRouterEnv.parse("MONOROUTER_BASE=https://x") == nil)
    }
    @Test func voiceChoiceRoundTrip() {
        #expect(VoiceChoice(id: "openai:coral") == .openAI(voice: "coral"))
        #expect(VoiceChoice(id: "com.apple.voice.compact.ko-KR.Yuna") == .apple(identifier: "com.apple.voice.compact.ko-KR.Yuna"))
        #expect(VoiceChoice.openAI(voice: "nova").id == "openai:nova")
    }
    @Test func openAIRequestShape() throws {
        let r = OpenAITTS.request(text: "안녕", voice: "coral", env: MonoRouterEnv(key: "k", base: "https://x.test/api"))
        #expect(r.url?.absoluteString == "https://x.test/api/v1/audio/speech")
        #expect(r.httpMethod == "POST")
        #expect(r.value(forHTTPHeaderField: "Authorization") == "Bearer k")
        let body = try JSONSerialization.jsonObject(with: r.httpBody!) as! [String: Any]
        #expect(body["model"] as? String == "gpt-4o-mini-tts")
        #expect(body["voice"] as? String == "coral")
        #expect(body["input"] as? String == "안녕")
        #expect(body["response_format"] as? String == "mp3")
        #expect((body["instructions"] as? String)?.isEmpty == false)
    }
    @Test func voiceList() {
        #expect(OpenAITTS.voices.contains("coral"))
    }
}
