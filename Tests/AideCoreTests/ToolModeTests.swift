import Foundation
import Testing
@testable import AideCore

@Suite struct ToolModeTests {
    let ws = URL(fileURLWithPath: "/tmp")

    @Test func claudeFullToolsLoadsUserSetup() {
        let a = ClaudeBackend(claudePath: "/x", cuaDriverPath: "/c", model: nil, fullTools: true, env: [:], workspace: ws).arguments()
        #expect(!a.contains("--strict-mcp-config"))       // 사용자 MCP(Claude in Chrome 등)도 함께
        #expect(!a.contains("--disable-slash-commands"))  // 스킬 사용
        #expect(!a.contains("--setting-sources"))         // 사용자 플러그인
        #expect(a.contains("--mcp-config"))               // cua 는 계속 붙인다
    }
    @Test func claudeFastModeIsolated() {
        let a = ClaudeBackend(claudePath: "/x", cuaDriverPath: "/c", model: nil, fullTools: false, env: [:], workspace: ws).arguments()
        #expect(a.contains("--strict-mcp-config") && a.contains("--disable-slash-commands"))
    }
    @Test func codexFullDisablesOnlyCuaDuplicates() {
        let toml = """
        [mcp_servers.node_repl]
        command = "node"
        [mcp_servers.cua-computer-use]
        command = "/Users/u/.local/bin/cua-driver"
        args = ["mcp"]
        [mcp_servers.figma]
        url = "https://x"
        """
        #expect(CodexBackend.serversToDisable(configText: toml, fullTools: true) == ["cua-computer-use"])
        #expect(CodexBackend.serversToDisable(configText: toml, fullTools: false) == ["node_repl", "cua-computer-use", "figma"])
    }
    @Test func agyFullToolsInstructionsAllowTools() {
        #expect(!AgyBackend.instructions(fullTools: true).contains("명령도 실행하지 말고"))
        #expect(AgyBackend.instructions(fullTools: false).contains("명령도 실행하지 말고"))
    }
    @Test func promptGuidesToolChoice() {
        let p = PromptBuilder.systemPrompt
        #expect(p.contains("웹 검색"))
        #expect(p.contains("브라우저"))
        #expect(!p.hasPrefix("사용자는 말로 묻는다. 먼저 cua-driver"))
    }
    @Test func settingDefaultsToFull() {
        UserDefaults.standard.removeObject(forKey: "fullTools")
        #expect(AideSettings.fullTools)
    }
}
