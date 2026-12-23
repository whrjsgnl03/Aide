import Foundation
import Testing
@testable import AideCore

@Suite struct ModelChoiceTests {
    @Test func modelsAreBaseNamesWithoutEffort() {
        #expect(Provider.claude.models == ["haiku", "sonnet", "opus"])
        #expect(Provider.agy.models == ["gemini-helium", "gemini-4-hydrogen", "gemini-4-carbon", "gemini-4-neon"])
    }
    static let codexCache = Data("""
    {"models":[
     {"slug":"gpt-b","display_name":"GPT-B","visibility":"list","priority":2,"supported_reasoning_levels":[{"effort":"low"},{"effort":"high"},{"effort":"max"},{"effort":"ultra"}]},
     {"slug":"gpt-hidden","display_name":"H","visibility":"hide","priority":3},
     {"slug":"gpt-a","display_name":"GPT-A","visibility":"list","priority":1,"supported_reasoning_levels":[{"effort":"medium"}]}
    ]}
    """.utf8)
    @Test func codexCatalogListsVisibleModelsByPriority() {
        let c = CodexCatalog.parse(cache: Self.codexCache, config: "model = \"gpt-b\"\n[profiles.x]\nmodel = \"gpt-a\"\n")
        #expect(c.models == ["gpt-a", "gpt-b"])
        #expect(c.defaultModel == "gpt-b")          // 사용자가 Codex 에 정해 둔 것
        #expect(c.labels["gpt-b"] == "GPT-B")
        #expect(c.efforts["gpt-b"] == ["low", "high", "max"])   // Aide 가 아는 단계만
    }
    @Test func codexCatalogDefaults() {
        #expect(CodexCatalog.parse(cache: Self.codexCache, config: nil).defaultModel == "gpt-a")
        // 목록에 없는 모델을 쓰는 사람: 그 모델을 맨 앞에
        #expect(CodexCatalog.parse(cache: Self.codexCache, config: "model = 'mine'").models == ["mine", "gpt-a", "gpt-b"])
        // [표] 안의 model 은 기본 모델이 아니다
        #expect(CodexCatalog.parse(cache: Self.codexCache, config: "[p]\nmodel = \"gpt-b\"").defaultModel == "gpt-a")
        let none = CodexCatalog.parse(cache: Data("깨짐".utf8), config: nil)
        #expect(none.models.isEmpty && none.defaultModel == nil)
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
