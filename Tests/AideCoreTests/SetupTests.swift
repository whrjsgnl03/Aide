import Foundation
import Testing
@testable import AideCore

@Suite struct LocalTTSTests {
    @Test func choiceRoundTrip() {
        #expect(VoiceChoice(id: "local:F1") == .local(voice: "F1"))
        #expect(VoiceChoice.local(voice: "M2").id == "local:M2")
    }
    @Test func voices() {
        #expect(LocalTTS.voices == ["F1", "F2", "F3", "F4", "F5", "M1", "M2", "M3", "M4", "M5"])
    }
    @Test func preprocessWrapsKoreanAndDecomposesHangul() throws {
        let t = try SupertonicText.preprocess("안녕하세요", lang: "ko")
        #expect(t.hasPrefix("<ko>") && t.hasSuffix("</ko>"))
        #expect(t.contains("."))                       // 끝 문장부호가 없으면 마침표
        #expect(!t.unicodeScalars.contains { (0xAC00...0xD7A3).contains($0.value) })   // NFKD 로 자모 분해 (완성형 음절 없음)
        #expect(t.unicodeScalars.count > "<ko>안녕하세요.</ko>".unicodeScalars.count)
    }
    @Test func preprocessCleansSymbolsAndEmoji() throws {
        let t = try SupertonicText.preprocess("좋아요 😀  —  [테스트]   ok?", lang: "ko")
        #expect(!t.contains("😀") && !t.contains("[") && !t.contains("—") && !t.contains("  "))
        #expect(t.hasSuffix("?</ko>"))
    }
    @Test func unknownLanguageThrows() {
        #expect(throws: (any Error).self) { try SupertonicText.preprocess("hi", lang: "xx") }
    }
    @Test func chunksLongKoreanText() {
        let long = Array(repeating: "이것은 꽤 긴 문장입니다.", count: 20).joined(separator: " ")
        let chunks = SupertonicText.chunks(long, maxLength: 120)
        #expect(chunks.count > 1)
        #expect(chunks.allSatisfy { $0.count <= 120 })
        #expect(SupertonicText.chunks("짧아요.", maxLength: 120) == ["짧아요."])
    }
    @Test func bundledModelLayout() {
        #expect(LocalTTS.onnxFiles == ["duration_predictor.onnx", "text_encoder.onnx", "vector_estimator.onnx", "vocoder.onnx"])
        #expect(LocalTTS.defaultSteps == 8 && abs(LocalTTS.defaultSpeed - 1.05) < 0.0001)
    }
}

@Suite struct ConnectionSetupTests {
    @Test func customPathWinsOverPath() {
        let found = ExecutableLocator.find("claude", env: ["PATH": "/usr/bin"], home: "/Users/u", custom: "/opt/my/claude",
                                           isExecutable: { $0 == "/opt/my/claude" || $0 == "/Users/u/.local/bin/claude" })
        #expect(found == "/opt/my/claude")
    }
    @Test func brokenCustomPathFallsBack() {
        let found = ExecutableLocator.find("claude", env: ["PATH": "/usr/bin"], home: "/Users/u", custom: "/gone/claude",
                                           isExecutable: { $0 == "/Users/u/.local/bin/claude" })
        #expect(found == "/Users/u/.local/bin/claude")
    }
    @Test func cuaInstallCommand() {
        #expect(CuaDriverSetup.installCommand == "curl -fsSL https://cua.ai/driver/install.sh | bash")
    }
    @Test func testPromptIsShort() {
        #expect(ConnectionTest.prompt.contains("연결됨"))
        #expect(ConnectionTest.timeout == 60)
    }
}

@MainActor @Suite struct ShowMessageTests {
    @Test func showMessageDisplaysAnswer() {
        let h = Harness()
        h.c.showMessage("로컬 음성을 설치했어요.")
        #expect(h.c.phase == .answered)
        #expect(h.c.answerText == "로컬 음성을 설치했어요.")
    }
}

@Suite struct ClauseSplitTests {
    @Test func shortSentenceKept() {
        #expect(SpokenText.clauses("크롬이에요.", maxLength: 25) == ["크롬이에요."])
    }
    @Test func longSentenceSplitAtCommas() {
        let s = "이진 탐색은 크기순으로 정렬된 데이터에서, 한가운데 값을 먼저 보고, 범위를 반으로 줄여요."
        #expect(SpokenText.clauses(s, maxLength: 25) == ["이진 탐색은 크기순으로 정렬된 데이터에서,", "한가운데 값을 먼저 보고, 범위를 반으로 줄여요."])
    }
    @Test func longWithoutCommaKept() {
        let s = String(repeating: "가", count: 40) + "."
        #expect(SpokenText.clauses(s, maxLength: 25) == [s])
    }
    @Test func numbersWithCommaNotSplit() {
        #expect(SpokenText.clauses("가격은 1,200원이고 무게는 3,400그램인 아주 긴 문장이에요.", maxLength: 10).count == 1)
    }
}
