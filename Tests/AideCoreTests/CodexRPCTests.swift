import Testing
@testable import AideCore

@Suite struct CodexRPCTests {
    let lines = fixtureLines("codex-appserver.jsonl")
    @Test func requestLineShape() {
        let s = CodexRPC.request(id: 1, method: "turn/start", params: ["threadId": "t"])
        #expect(s.contains(#""jsonrpc":"2.0""#) && s.contains(#""id":1"#) && s.contains(#""method":"turn\/start""#) && !s.contains("\n"))
    }
    @Test func deltaNotification() { #expect(CodexRPC.parse(line: lines[0]) == .event(.textDelta("c"))) }
    @Test func mcpToolStarted() { #expect(CodexRPC.parse(line: lines[1]) == .event(.toolUse(name: "list_windows"))) }
    @Test func agentMessageStarted() { #expect(CodexRPC.parse(line: lines[2]) == .event(.messageStarted)) }
    @Test func turnCompleted() { #expect(CodexRPC.parse(line: lines[3]) == .event(.turnFinished)) }
    @Test func responseWithResult() {
        guard case .response(let id, let result, let err) = CodexRPC.parse(line: lines[4]) else { Issue.record("not response"); return }
        #expect(id == 2 && err == nil)
        #expect(CodexRPC.threadId(fromThreadStart: result) == "01a23e4d-3ca4-7711-ba0a-4653ce387e38")
    }
    @Test func unrelatedNotification() { #expect(CodexRPC.parse(line: lines[5]) == .ignored) }
    @Test func readOnlyCommandIsNotAnAction() {
        guard case .event(.toolUse(let n, let d)) = CodexRPC.parse(line: lines[6]) else { Issue.record("not tool"); return }
        #expect(n == "Read" && !ActionLog.isAction(n))
        #expect(d?.contains("SKILL.md") == true)
    }
    @Test func failedTurnIsError() {
        let l = #"{"method":"turn/completed","params":{"threadId":"t","turn":{"id":"u","status":"failed","error":{"message":"로그인 필요"}}}}"#
        #expect(CodexRPC.parse(line: l) == .event(.error("로그인 필요")))
    }
    @Test func errorNotification() {
        let l = #"{"method":"error","params":{"error":{"message":"한도 초과"},"willRetry":false}}"#
        #expect(CodexRPC.parse(line: l) == .event(.error("한도 초과")))
    }
    @Test func retryingErrorIgnored() {
        let l = #"{"method":"error","params":{"error":{"message":"재시도"},"willRetry":true}}"#
        #expect(CodexRPC.parse(line: l) == .ignored)
    }
    @Test func errorResponse() {
        let l = #"{"id":3,"error":{"code":-1,"message":"없는 스레드"}}"#
        #expect(CodexRPC.parse(line: l) == .response(id: 3, result: nil, error: "없는 스레드"))
    }
}

@Suite struct MessageStartedTests {
    @Test func claudeMessageStart() {
        let l = #"{"type":"stream_event","event":{"type":"message_start","message":{}},"parent_tool_use_id":null}"#
        #expect(ClaudeStreamParser.events(fromLine: l) == [.messageStarted])
    }
    @MainActor @Test func newMessageReplacesInterimText() {
        let h = Harness(); h.ask()
        h.b.emit(.messageStarted); h.b.emit(.textDelta("확인해 볼게요."))
        h.b.emit(.toolUse(name: "list_windows"))
        h.b.emit(.messageStarted); h.b.emit(.textDelta("맨 앞은 크롬이에요."))
        #expect(h.c.answerText == "맨 앞은 크롬이에요.")
    }
    @MainActor @Test func emptyMessageDoesNotWipe() {
        let h = Harness(); h.ask()
        h.b.emit(.messageStarted); h.b.emit(.textDelta("답이에요."))
        h.b.emit(.messageStarted)           // 도구만 쓰고 글이 없는 메시지
        #expect(h.c.answerText == "답이에요.")
    }
}

@Suite struct CodexConfigTests {
    @Test func otherServersFromConfig() {
        let toml = "[mcp_servers.node_repl]\ncommand=\"x\"\n[mcp_servers.node_repl.env]\nA=1\n[mcp_servers.aide-mac]\n[mcp_servers.aide-chrome]\n[mcp_servers.cua]\n[mcp_servers.computer-use]\n"
        #expect(CodexBackend.otherMcpServers(configText: toml) == ["node_repl", "cua", "computer-use"])
    }
}
