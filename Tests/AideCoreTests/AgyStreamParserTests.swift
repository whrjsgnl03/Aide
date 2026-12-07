import Testing
@testable import AideCore

@Suite struct AgyStreamParserTests {
    let lines = fixtureLines("agy-stream.jsonl")
    @Test func initGivesSession() {
        var p = AgyStreamParser()
        #expect(p.events(fromLine: lines[0]) == [.session("24e18335-1d83-4857-bcc8-ef15d90114de")])
    }
    @Test func mcpToolUsesInnerName() {
        var p = AgyStreamParser()
        #expect(p.events(fromLine: lines[1]) == [.toolUse(name: "list_windows")])
    }
    @Test func builtinToolIsLook() {
        var p = AgyStreamParser()
        let e = p.events(fromLine: lines[2])
        #expect(e.count == 1)
        if case .toolUse(let n, _) = e.first { #expect(ToolKind.classify(n) == .look) } else { Issue.record("no tool") }
    }
    @Test func firstTextOfStepStartsMessage() {
        var p = AgyStreamParser()
        #expect(p.events(fromLine: lines[3]) == [.messageStarted, .textDelta("현재")])
        #expect(p.events(fromLine: lines[3]) == [.textDelta("현재")])   // 같은 단계의 다음 조각
    }
    @Test func successResult() { var p = AgyStreamParser(); #expect(p.events(fromLine: lines[4]) == [.turnFinished]) }
    @Test func errorResult() {
        var p = AgyStreamParser()
        let l = #"{"event":"result","result":{"status":"ERROR","error":"로그인 필요"}}"#
        #expect(p.events(fromLine: l) == [.error("로그인 필요")])
    }
    @Test func userMessageLine() {
        #expect(AgyStreamParser.userLine("안녕") == #"{"event":"user","message":{"content":"안녕"}}"#)
    }
}
