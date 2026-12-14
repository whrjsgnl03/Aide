import Foundation
import Testing
@testable import AideCore

@Suite struct EnvironmentTests {
    @Test func cleanEnvRemovesApiRouting() {
        let input = ["ANTHROPIC_BASE_URL": "x", "ANTHROPIC_AUTH_TOKEN": "x", "ANTHROPIC_API_KEY": "x",
                     "OPENAI_API_KEY": "x", "OPENAI_BASE_URL": "x", "GEMINI_API_KEY": "x", "GOOGLE_API_KEY": "x",
                     "GOOGLE_GEMINI_BASE_URL": "x", "MONOROUTER_KEY": "x", "LITELLM_MASTER_KEY": "x",
                     "CLAUDECODE": "1", "CLAUDE_CODE_ENTRYPOINT": "cli", "HOME": "/Users/u", "LANG": "ko_KR.UTF-8"]
        let out = CleanEnvironment.make(from: input, home: "/Users/u", windows: false)
        #expect(Set(out.keys) == ["HOME", "LANG", "PATH"])
    }
    @Test func cleanEnvExtendsMinimalPath() {
        let out = CleanEnvironment.make(from: ["PATH": "/usr/bin:/bin"], home: "/Users/u", windows: false)
        let parts = out["PATH"]!.split(separator: ":").map(String.init)
        for p in ["/Users/u/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"] {
            #expect(parts.contains(p))
        }
    }
    @Test func locatorFindsInLocalBin() {
        let path = ExecutableLocator.find("claude", env: ["PATH": "/usr/bin"], home: "/Users/u", windows: false,
                                          isExecutable: { $0 == "/Users/u/.local/bin/claude" })
        #expect(path == "/Users/u/.local/bin/claude")
    }
    @Test func locatorReturnsNilWhenMissing() {
        #expect(ExecutableLocator.find("claude", env: [:], home: "/Users/u", windows: false, isExecutable: { _ in false }) == nil)
    }
}

@Suite struct SpokenTextTests {
    @Test func spokenShortAnswerWhole() {
        #expect(SpokenText.make(from: "점화식이에요. 앞 두 항을 더해요.") == "점화식이에요. 앞 두 항을 더해요.")
    }
    @Test func spokenLongAnswerFirstSentence() {
        #expect(SpokenText.make(from: "첫째예요. 둘째예요! 셋째예요?") == "첫째예요.")
    }
    @Test func spokenStripsMarkdown() {
        #expect(SpokenText.make(from: "**중요**: `x`를 봐요.") == "중요: x를 봐요.")
    }
    @Test func spokenHandlesNewlinesAsBreaks() {
        #expect(SpokenText.make(from: "첫 줄\n둘째 줄\n셋째 줄") == "첫 줄")
    }
    @Test func decimalNotSplit() {
        #expect(SpokenText.make(from: "값은 3.14예요. 끝.") == "값은 3.14예요. 끝.")
    }
}

@Suite struct PromptBuilderTests {
    @Test func userTurnIncludesContext() {
        let s = PromptBuilder.userTurn(transcript: "이거 뭐야", frontApp: "Safari", windowTitle: "BST - 위키백과")
        #expect(s.contains("이거 뭐야") && s.contains("Safari") && s.contains("BST - 위키백과"))
    }
    @Test func userTurnOmitsMissing() {
        let s = PromptBuilder.userTurn(transcript: "이거 뭐야", frontApp: nil, windowTitle: nil)
        #expect(!s.contains("앱:") && !s.contains("창:"))
    }
    @Test(.enabled(if: isMac)) func userTurnPinsTargetWindow() {
        let s = PromptBuilder.userTurn(transcript: "눌러줘", frontApp: "Safari", windowTitle: "위키", pid: 123, windowId: 456)
        #expect(s.contains("pid 123") && s.contains("window_id 456"))
    }
    @Test(.enabled(if: isMac)) func promptPrefersAXAndWarnsBeforeFallback() {
        #expect(PromptBuilder.systemPrompt.contains("aide-mac"))
        #expect(PromptBuilder.systemPrompt.contains("mac_read"))
        #expect(PromptBuilder.systemPrompt.contains("mac_batch"))
        #expect(PromptBuilder.systemPrompt.contains("mac_screenshot"))
        #expect(PromptBuilder.systemPrompt.contains("mac_click"))
        #expect(!PromptBuilder.systemPrompt.contains("cua-driver"))
    }
    @Test(.enabled(if: isMac)) func userTurnIncludesWindowSnapshot() {
        let snap = "[snapshot: s1 | 메모 | pid=10]\ne1 btn \"저장\""
        let s = PromptBuilder.userTurn(transcript: "저장 눌러줘", frontApp: "메모", windowTitle: "문서",
                                       pid: 10, windowId: 20, windowSnapshot: snap)
        #expect(s.contains("기본 작업 대상 창 스냅샷"))
        #expect(s.contains("e1 btn \"저장\""))
    }
    @Test(.enabled(if: isMac)) func promptPrefersChromeExtensionForWebPages() {
        #expect(PromptBuilder.systemPrompt.contains("chrome_read"))
        #expect(!PromptBuilder.systemPrompt.contains("browser_prepare"))
    }
    @Test(.enabled(if: isMac)) func systemPromptExact() {
        #expect(PromptBuilder.systemPrompt.hasPrefix("사용자는 말로 묻고, 답은 짧고 쉬운 한국어로 하라."))
        #expect(PromptBuilder.systemPrompt.contains("자기소개"))
        #expect(PromptBuilder.systemPrompt.contains("바로"))
    }
}

@Suite struct ToolKindTests {
    @Test func toolKindClassify() {
        for n in ["mcp__aide-mac__mac_read", "mac_apps", "mac_windows", "mac_screenshot", "mcp__aide-chrome__chrome_read", "chrome_tabs"] {
            #expect(ToolKind.classify(n) == .look)
        }
        for n in ["ToolSearch", "Skill", "Task"] {   // Claude 내장 도구(대문자)는 조작이 아님
            #expect(ToolKind.classify(n) == .look)
        }
        for n in ["mac_press", "mac_set_value", "mac_batch", "mcp__aide-mac__mac_click", "mac_type", "mac_hotkey", "mcp__aide-chrome__chrome_click", "chrome_type"] {
            #expect(ToolKind.classify(n) == .act)
        }
    }
}

@Suite struct ReadingTimeTests {
    @Test func shortAnswersKeepSixSeconds() { #expect(ReadingTime.seconds(for: "네, 했어요.") == 6) }
    @Test func longAnswersStayLonger() {
        #expect(ReadingTime.seconds(for: String(repeating: "가", count: 180)) == 22)
        #expect(ReadingTime.seconds(for: String(repeating: "가", count: 2000)) == 30)
    }
}

@Suite struct RealLocatorTests {
    /// 실제 파일 시스템: 없는 프로그램은 못 찾아야 한다 (윈도우에서 없는 파일을 '실행 가능'으로 봐서 엉뚱한 오류가 난 적 있음)
    @Test func missingProgramIsNotFound() {
        let found = ExecutableLocator.find("aide-no-such-cli-7f3a", env: ProcessInfo.processInfo.environment,
                                           home: FileManager.default.homeDirectoryForCurrentUser.path)
        #expect(found == nil)
    }
}
