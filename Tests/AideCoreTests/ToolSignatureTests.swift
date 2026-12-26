import Foundation
import Testing
@testable import AideCore

@Suite struct ToolSignatureTests {
    let tool: [String: Any] = ["name": "do_it", "description": "x", "inputSchema": [
        "type": "object", "required": ["ref"],
        "properties": ["zeta": ["type": "integer"], "ref": ["type": "string"], "mode": ["type": "string", "enum": ["a", "b"]],
                       "steps": ["type": "array", "items": ["type": "object", "properties": ["tool": ["type": "string"], "args": ["type": "object"]]]]]
    ] as [String: Any]]

    @Test func requiredFirstThenSortedSoPromptCacheStaysStable() {
        #expect(ToolSignature.line(server: "aide-mac", tool: tool)
                == "mcp__aide_mac__do_it({ref: string, mode?: a|b, steps?: [{args?: object, tool?: string}], zeta?: integer})")
    }
    @Test func codexGetsEveryAideToolUpFront() {
        let s = CodexBackend.toolGuide
        for t in MacMCP.tools { #expect(s.contains("mcp__aide_mac__\(t["name"] as! String)(")) }
        for t in ChromeMCP.tools { #expect(s.contains("mcp__aide_chrome__\(t["name"] as! String)(")) }
        #expect(s == CodexBackend.toolGuide)
    }
    @Test func guideOnlyWhenAideToolsAreAttached() {
        let on = CodexBackend.threadRequest(resumeId: nil, cwd: "/w", aideTools: true).params["developerInstructions"] as! String
        let off = CodexBackend.threadRequest(resumeId: nil, cwd: "/w").params["developerInstructions"] as! String
        #expect(on.contains("mcp__aide_mac__mac_read(") && !off.contains("mcp__aide_mac__mac_read("))
    }
}

@Suite struct ClaudeAlwaysLoadTests {
    /// Claude 도 MCP 도구를 숨겨 두고 ToolSearch 로 찾는다 → Aide 도구만 처음부터 싣는다
    @Test func aideServersAreAlwaysLoaded() throws {
        let cfg = ClaudeBackend.mcpConfig(aideMCP: "/A", winMCP: "w", toolsMCP: "t")
        let o = try #require(try JSONSerialization.jsonObject(with: Data(cfg.utf8)) as? [String: [String: [String: Any]]])
        let servers = try #require(o["mcpServers"])
        #expect(servers.count == 4)
        for (_, s) in servers { #expect(s["alwaysLoad"] as? Bool == true) }
    }
}

@Suite struct AppMatchTests {
    let apps = [AppMatch.App(name: "활성 상태 보기", bundleId: "com.apple.ActivityMonitor", file: "Activity Monitor"),
                AppMatch.App(name: "메모", bundleId: "com.apple.Notes", file: "Notes"),
                AppMatch.App(name: "Linked Notes", bundleId: "x.linked", file: "Linked")]
    @Test func findsByLocalizedEnglishAndBundleName() {
        #expect(AppMatch.find("Activity Monitor", in: apps) == 0)     // 한국어 맥에서 AI 가 영어 이름으로 부름
        #expect(AppMatch.find("활성 상태 보기", in: apps) == 0)
        #expect(AppMatch.find(" notes ", in: apps) == 1)              // 정확한 이름이 부분 일치보다 먼저
        #expect(AppMatch.find("com.apple.notes", in: apps) == 1)
        #expect(AppMatch.find("Safari", in: apps) == nil)
        #expect(AppMatch.find("  ", in: apps) == nil)
    }
    @Test func helperProcessMatchesOnlyByExactName() {
        // Safari 가 꺼져 있을 때 "com.apple.Safari…" 도우미를 Safari 로 착각하면 안 된다
        let helper = [AppMatch.App(name: "자동 완성", bundleId: "com.apple.SafariPlatformSupport.Helper", file: "Helper", regular: false)]
        #expect(AppMatch.find("Safari", in: helper) == nil)
        #expect(AppMatch.find("자동 완성", in: helper) == 0)
    }
    @Test func emptyWindowAnswerIsConclusive() {
        #expect(AppMatch.noWindows(query: "Finder", running: "Finder").contains("열린 창이 없"))
        #expect(AppMatch.noWindows(query: "Safari", running: nil).contains("실행 중이 아니"))
        #expect(AppMatch.noWindows(query: nil, running: nil) == "(조건에 맞는 창 없음)")
    }
}

@Suite struct AgyToolGuideTests {
    /// AGY 는 첫 작업 때 도구 사용법 파일부터 읽느라 왕복을 버린다 → 맥에서는 첫 지시에 미리 적어 준다
    @Test func firstInstructionsCarryEveryMacTool() {
        let text = AgyBackend.instructions(fullTools: true, macTools: true)
        for t in MacMCP.tools + ChromeMCP.allTools { #expect(text.contains("\(t["name"] as! String)(")) }
        #expect(!text.contains("mcp__"))
        #expect(!text.contains("ALL_TOOLS"))
    }
    /// 윈도우 도구 정의는 C# 에 있다 → 없는 맥 도구를 알려 주면 안 된다
    @Test func windowsGetsNoMacGuide() {
        #expect(!AgyBackend.instructions(fullTools: true, macTools: false).contains("mac_batch({"))
    }
}
