import Foundation
import Testing
@testable import AideCore

@Suite struct ChromeBridgeTests {
    private func json(_ s: String?) -> [String: Any] {
        guard let s, let d = s.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [:] }
        return o
    }
    private let noCall: (String, [String: Any]) -> ChromeMCP.CallResult = { _, _ in .init(text: "x", isError: false) }

    @Test func initializeAnswersWithToolsCapability() {
        let out = json(ChromeMCP.handle(line: #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}"#, call: noCall))
        #expect(out["id"] as? Int == 1)
        let r = out["result"] as? [String: Any]
        #expect(r?["protocolVersion"] as? String == "2025-06-18")
        #expect((r?["capabilities"] as? [String: Any])?["tools"] != nil)
    }

    @Test func notificationsGetNoReply() {
        #expect(ChromeMCP.handle(line: #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#, call: noCall) == nil)
    }

    @Test func toolsListHasChromeTools() {
        let out = json(ChromeMCP.handle(line: #"{"jsonrpc":"2.0","id":"a","method":"tools/list"}"#, call: noCall))
        let tools = ((out["result"] as? [String: Any])?["tools"] as? [[String: Any]]) ?? []
        let names = Set(tools.compactMap { $0["name"] as? String })
        #expect(names.isSuperset(of: ["chrome_tabs", "chrome_read", "chrome_click", "chrome_type", "chrome_open", "chrome_scroll", "chrome_batch"]))
        #expect(tools.allSatisfy { $0["inputSchema"] is [String: Any] && $0["description"] is String })
    }

    @Test func chromeBatchClassifiedAsAction() {
        #expect(ToolKind.classify("chrome_batch") == .act)
        #expect(ToolKind.classify("mcp__aide-chrome__chrome_batch") == .act)
        #expect(ActionLog.isAction("mcp__aide-chrome__chrome_batch") == true)
    }

    @Test func promptGuidesChromeBatchAndPreSnapshot() {
        #expect(PromptBuilder.koreanPrompt.contains("chrome_batch"))
        #expect(PromptBuilder.koreanPrompt.contains("Chrome 활성 탭 DOM"))
        #expect(PromptBuilder.englishPrompt.contains("chrome_batch"))
    }

    @Test func toolsCallForwardsNameAndArgs() {
        var got: (String, [String: Any])?
        let out = json(ChromeMCP.handle(line: #"{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"chrome_click","arguments":{"ref":12}}}"#) { n, a in
            got = (n, a); return .init(text: "눌렀어요", isError: false)
        })
        #expect(got?.0 == "chrome_click")
        #expect(got?.1["ref"] as? Int == 12)
        let r = out["result"] as? [String: Any]
        let content = r?["content"] as? [[String: Any]]
        #expect(content?.first?["text"] as? String == "눌렀어요")
        #expect(r?["isError"] as? Bool == false)
    }

    @Test func unknownToolIsError() {
        let out = json(ChromeMCP.handle(line: #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"rm_rf","arguments":{}}}"#, call: noCall))
        #expect((out["result"] as? [String: Any])?["isError"] as? Bool == true)
    }

    @Test func unknownMethodIsJsonRpcError() {
        let out = json(ChromeMCP.handle(line: #"{"jsonrpc":"2.0","id":3,"method":"resources/list"}"#, call: noCall))
        #expect((out["error"] as? [String: Any])?["code"] as? Int == -32601)
    }

    @Test func devAndReleaseUseDifferentPorts() {
        #expect(ChromeBridgeConfig.port(dev: false) != ChromeBridgeConfig.port(dev: true))
    }

    @Test func tokenIsCreatedOnceAndPrivate() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = dir.appendingPathComponent("chrome-token")
        let a = try ChromeBridgeConfig.loadOrCreateToken(at: url)
        let b = try ChromeBridgeConfig.loadOrCreateToken(at: url)
        #expect(a == b)
        #expect(a.count >= 32)
        let perm = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
        #expect(perm == 0o600)
    }

    @Test func buildIdChangesWithContent() {
        let a = ChromeBridgeConfig.buildId(of: [Data("x".utf8)]), b = ChromeBridgeConfig.buildId(of: [Data("y".utf8)])
        #expect(a != b && a == ChromeBridgeConfig.buildId(of: [Data("x".utf8)]))
        #expect(ChromeBridgeConfig.extensionConfigJS(port: 1, token: "t", build: a).contains(a))
    }
    @Test func extensionConfigCarriesPortAndToken() {
        let js = ChromeBridgeConfig.extensionConfigJS(port: 47821, token: "abc")
        #expect(js.contains("47821") && js.contains("\"abc\""))
    }
}

@Suite struct ChromeWiringTests {
    let ws = URL(fileURLWithPath: "/tmp")
    @Test func claudeGetsAideMacAndChromeWhenAvailable() {
        let cfg = ClaudeBackend.mcpConfig(aideMCP: "/A.app/Contents/MacOS/Aide")
        #expect(cfg.contains("aide-chrome") && cfg.contains("--chrome-mcp"))
        #expect(cfg.contains("aide-mac") && cfg.contains("--mac-mcp"))
        #expect(!cfg.contains("\"cua\""))
        #expect(!ClaudeBackend.mcpConfig(aideMCP: nil).contains("aide-chrome"))
    }
    @Test func codexGetsAideMacAndChromeWhenAvailable() {
        let a = CodexBackend(codexPath: "/x", model: nil, aideMCP: "/A.app/Contents/MacOS/Aide", env: [:], workspace: ws).arguments()
        #expect(a.contains("mcp_servers.aide-chrome.command=\"/A.app/Contents/MacOS/Aide\""))
        #expect(a.contains("mcp_servers.aide-chrome.args=[\"--chrome-mcp\"]"))
        #expect(a.contains("mcp_servers.aide-mac.command=\"/A.app/Contents/MacOS/Aide\""))
        #expect(a.contains("mcp_servers.aide-mac.args=[\"--mac-mcp\"]"))
        #expect(!a.contains { $0.contains("mcp_servers.cua.") })
    }
}
