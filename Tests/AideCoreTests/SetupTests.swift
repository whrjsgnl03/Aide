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
    @Test func requestLine() throws {
        let line = LocalTTS.requestLine(id: 7, text: "안녕", voice: "F1")
        let obj = try JSONSerialization.jsonObject(with: Data(line.utf8)) as! [String: Any]
        #expect(obj["id"] as? Int == 7 && obj["text"] as? String == "안녕" && obj["voice"] as? String == "F1")
        #expect(!line.contains("\n"))
    }
    @Test func parsesResponses() {
        #expect(LocalTTS.parse(#"{"ready": true, "voices": ["F1"]}"#) == .ready)
        #expect(LocalTTS.parse(#"{"id": 3, "path": "/tmp/3.wav", "ms": 400}"#) == .audio(id: 3, path: "/tmp/3.wav"))
        #expect(LocalTTS.parse(#"{"id": 4, "error": "boom"}"#) == .failed(id: 4, message: "boom"))
        #expect(LocalTTS.parse("Fetching 26 files") == .other)
    }
    @Test func setupCommandPinsVersionAndDownloadsModel() {
        let cmd = LocalTTS.setupScript(python: "/usr/bin/python3", dir: "/A/supertonic")
        #expect(cmd.contains("-m venv '/A/supertonic/venv'"))
        #expect(cmd.contains("supertonic==1.3.1"))
        #expect(cmd.contains("TTS()"))   // 모델을 미리 받아 둔다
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
