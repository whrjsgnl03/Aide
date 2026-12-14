import Foundation
import Testing
@testable import AideCore

/// 윈도우판: AI 가 쓰는 화면 조작 도구(aide-win.exe) 연결과 지시문
@Suite struct WindowsToolsTests {
    let exe = #"C:\Users\u\AppData\Local\Programs\Aide\resources\core\aide-win.exe"#

    @Test func claudeGetsAideWin() throws {
        let cfg = ClaudeBackend.mcpConfig(aideMCP: nil, winMCP: exe)
        let obj = try JSONSerialization.jsonObject(with: Data(cfg.utf8)) as! [String: Any]
        let servers = obj["mcpServers"] as! [String: Any]
        #expect((servers["aide-win"] as? [String: Any])?["command"] as? String == exe)
        #expect(servers["aide-mac"] == nil)
    }

    @Test func codexGetsAideWinAsTomlLiteral() {
        // TOML 기본 문자열("…")에서 \U, \A 는 잘못된 이스케이프 → 작은따옴표 리터럴로
        let a = CodexBackend.mcpArguments(aideMCP: nil, winMCP: exe)
        #expect(a.contains("mcp_servers.aide-win.command='\(exe)'"))
        #expect(!a.contains { $0.contains("aide-mac") })
    }

    @Test func agyConfigGetsAideWin() throws {
        let data = try AgyMCPConfigMerger.merge(existingJSON: Data(#"{"mcpServers":{"other":{"command":"x"}}}"#.utf8), aideExecutable: nil, winExecutable: exe)
        let servers = (try JSONSerialization.jsonObject(with: data) as! [String: Any])["mcpServers"] as! [String: Any]
        #expect((servers["aide-win"] as? [String: Any])?["command"] as? String == exe)
        #expect(servers["other"] != nil)
        #expect(servers["aide-mac"] == nil)
    }

    @Test func windowsPromptTalksAboutWinTools() {
        for lang in [AppLanguage.ko, .en] {
            let p = PromptBuilder.systemPrompt(lang: lang, windows: true)
            #expect(p.contains("win_read"))
            #expect(p.contains("win_set_value"))
            #expect(p.contains("chrome_read"))   // 웹페이지는 브라우저 확장 먼저
            #expect(!p.contains("mac_read"))
            #expect(!p.contains("Finder"))
        }
        #expect(PromptBuilder.systemPrompt(lang: .ko, windows: false).contains("mac_read"))
    }

    @Test func windowsUserTurnNamesHwnd() {
        let s = PromptBuilder.userTurnBody(transcript: "이거 저장해 줘", frontApp: "notepad", windowTitle: "메모.txt - 메모장",
                                           pid: 4242, windowId: 131072, hasScreenshot: false, windows: true)
        #expect(s.contains("hwnd 131072"))
        #expect(s.contains("win_read"))
        #expect(!s.contains("window_id"))
    }

    @MainActor @Test func coreServerPassesTargetWindow() {
        var backends: [FakeBackend] = []
        let server = CoreServer(makeBackend: { let b = FakeBackend(); backends.append(b); return b },
                                store: ConversationStore(), save: { _ in }, saveSession: { _ in }, output: { _ in })
        server.handle(line: #"{"t":"ask","id":"q1","text":"이거 저장해 줘","target":{"app":"notepad","title":"메모.txt - 메모장","pid":4242,"hwnd":131072}}"#)
        #expect(backends.last?.sent.first?.contains("메모.txt - 메모장") == true)
        #expect(backends.last?.sent.first?.contains("4242") == true)
    }
}
