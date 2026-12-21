import Foundation
import Testing
@testable import AideCore

@Suite struct ModelChoiceTests {
    @Test func modelsAreBaseNamesWithoutEffort() {
        #expect(Provider.claude.models == ["haiku", "sonnet", "opus"])
        #expect(Provider.agy.models == ["gemini-helium", "gemini-4-hydrogen", "gemini-4-carbon", "gemini-4-neon"])
        #expect(Provider.codex.models.isEmpty)   // Codex 는 기본 모델만
    }
    @Test func effortsPerModel() {
        #expect(Provider.claude.efforts(for: "sonnet") == ["low", "medium", "high", "xhigh", "max"])
        #expect(Provider.agy.efforts(for: "gemini-4-hydrogen") == ["low", "medium", "high", "xhigh"])
        #expect(Provider.agy.efforts(for: "gemini-helium") == ["low", "medium", "high", "xhigh"])
        #expect(Provider.agy.efforts(for: "gemini-4-carbon") == ["low", "medium", "high"])
        #expect(Provider.codex.efforts(for: nil) == ["low", "medium", "high", "xhigh"])
    }
    @Test func defaults() {
        #expect(Provider.claude.defaultModel == "sonnet")
        #expect(Provider.agy.defaultModel == "gemini-helium")
        #expect(Provider.agy.defaultEffort == "low")
    }
    @Test func agyModelIdCombinesAndClamps() {
        #expect(Provider.agyModelId("gemini-4-hydrogen", effort: "low") == "gemini-4-hydrogen-low")
        #expect(Provider.agyModelId("gemini-helium", effort: "max") == "gemini-helium-xhigh")
        #expect(Provider.agyModelId("gemini-4-carbon", effort: "xhigh") == "gemini-4-carbon-high")   // 없는 단계는 가장 가까운 것
        #expect(Provider.agyModelId("gemini-4-neon", effort: "max") == "gemini-4-neon-xhigh")
    }
    @Test func legacyAgyModelSplits() {
        // 이전 버전은 "gemini-4-hydrogen-low" 처럼 저장했다
        let s = Provider.splitLegacy("gemini-4-hydrogen-low")
        #expect(s?.0 == "gemini-4-hydrogen" && s?.1 == "low")
        let h = Provider.splitLegacy("gemini-helium-medium")
        #expect(h?.0 == "gemini-helium" && h?.1 == "medium")
        #expect(Provider.splitLegacy("sonnet") == nil)
    }
    @Test func labels() {
        #expect(Provider.modelLabel("gemini-helium") == "Gemini Helium (가장 빠름)")
        #expect(Provider.modelLabel("gemini-4-hydrogen") == "Gemini 4 Hydrogen")
        #expect(Provider.modelLabel("sonnet") == "Sonnet")
    }
    @Test func backendsPassEffort() {
        let ws = URL(fileURLWithPath: "/tmp")
        let agy = AgyBackend(agyPath: "/x", model: "gemini-4-carbon-medium", env: [:], workspace: ws).arguments()
        #expect(agy.contains("gemini-4-carbon-medium"))
        let claude = ClaudeBackend(claudePath: "/x", model: "opus", effort: "high", env: [:], workspace: ws).arguments()
        #expect(zip(claude, claude.dropFirst()).contains { $0 == "--effort" && $1 == "high" })
        let codex = CodexBackend(codexPath: "/x", model: nil, effort: "medium", env: [:], workspace: ws).arguments()
        #expect(codex.contains("model_reasoning_effort=\"medium\""))
    }
    @Test func geminiTTSModelChoice() {
        #expect(GeminiTTS.models == ["gemini-3.8-flash-tts", "gemini-3.8-flash-lite-tts"])
        let r = GeminiTTS.request(text: "a", voice: "Kore", key: "k", model: "gemini-3.8-flash-lite-tts")
        #expect(r.url?.absoluteString.contains("gemini-3.8-flash-lite-tts:streamGenerateContent") == true)
    }
}
