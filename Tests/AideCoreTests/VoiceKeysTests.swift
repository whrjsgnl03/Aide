import Foundation
import Testing
@testable import AideCore

@Suite struct VoiceKeysTests {
    let mono = MonoRouterEnv(key: "m", base: "https://mono.test/api")
    @Test func userOpenAIKeyWinsAndUsesOpenAIDirectly() {
        let cfg = VoiceKeys.openAIConfig(userKey: "sk-user", mono: mono)
        #expect(cfg == MonoRouterEnv(key: "sk-user", base: "https://api.openai.com"))
        #expect(OpenAITTS.request(text: "a", voice: "coral", env: cfg!).url?.absoluteString == "https://api.openai.com/v1/audio/speech")
    }
    @Test func fallsBackToMonoRouter() {
        #expect(VoiceKeys.openAIConfig(userKey: nil, mono: mono) == mono)
        #expect(VoiceKeys.openAIConfig(userKey: "  ", mono: mono) == mono)
    }
    @Test func noneAvailable() {
        #expect(VoiceKeys.openAIConfig(userKey: nil, mono: nil) == nil)
    }
    @Test func keyCleanup() {
        #expect(VoiceKeys.clean("  sk-abc\n") == "sk-abc")
        #expect(VoiceKeys.clean("   ") == nil)
    }
    @Test func checkRequests() {
        let g = VoiceKeys.checkRequest(.gemini, key: "g")
        #expect(g.url?.absoluteString == "https://generativelanguage.googleapis.com/v1beta/models?pageSize=1")
        #expect(g.value(forHTTPHeaderField: "x-goog-api-key") == "g")
        let o = VoiceKeys.checkRequest(.openAI, key: "o")
        #expect(o.url?.absoluteString == "https://api.openai.com/v1/models")
        #expect(o.value(forHTTPHeaderField: "Authorization") == "Bearer o")
    }
}
