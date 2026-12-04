import Foundation
import Testing
@testable import AideCore

@Suite struct ModelChoiceTests {
    @Test func agyHasGeminiModelsFastestFirst() {
        #expect(Provider.agy.modelChoices.first == "gemini-4-hydrogen-low")
        #expect(Provider.agy.defaultModel == "gemini-4-hydrogen-low")
        #expect(Provider.agy.modelChoices.contains("gemini-4-carbon-low"))
    }
    @Test func friendlyNames() {
        #expect(Provider.modelLabel("gemini-4-hydrogen-low") == "Gemini 4 Hydrogen · Low (가장 빠름)")
        #expect(Provider.modelLabel("sonnet") == "sonnet")
    }
    @Test func agyPassesModelFlag() {
        let b = AgyBackend(agyPath: "/x", model: "gemini-4-hydrogen-low", env: [:], workspace: URL(fileURLWithPath: "/tmp"))
        let a = b.arguments()
        #expect(a.contains("--model") && a.contains("gemini-4-hydrogen-low"))
    }
    @Test func geminiTTSModelChoice() {
        #expect(GeminiTTS.models == ["gemini-3.8-flash-tts", "gemini-3.8-flash-lite-tts"])
        let r = GeminiTTS.request(text: "a", voice: "Kore", key: "k", model: "gemini-3.8-flash-lite-tts")
        #expect(r.url?.absoluteString.contains("gemini-3.8-flash-lite-tts:streamGenerateContent") == true)
    }
}
