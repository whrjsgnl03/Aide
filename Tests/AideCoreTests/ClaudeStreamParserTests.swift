import Foundation
import Testing
@testable import AideCore

func fixtureLines(_ name: String) -> [String] {
    let url = Bundle.module.url(forResource: "Fixtures/\(name)", withExtension: nil)!
    return try! String(contentsOf: url, encoding: .utf8).split(whereSeparator: \.isNewline).map(String.init)   // CRLF 도
}

@Suite struct ClaudeStreamParserTests {
    let lines = fixtureLines("claude-stream.jsonl")
    @Test func initGivesSession() {
        #expect(ClaudeStreamParser.events(fromLine: lines[0]) == [.session("131062fe-da10-448e-9887-9e46c55e18d6")])
    }
    @Test func badResumeResultDoesNotGiveSession() {
        let l = #"{"type":"result","subtype":"error_during_execution","is_error":true,"session_id":"0000"}"#
        #expect(!ClaudeStreamParser.events(fromLine: l).contains(.session("0000")))
    }
    @Test func textDeltaLine() { #expect(ClaudeStreamParser.events(fromLine: lines[1]) == [.textDelta("현")]) }
    @Test func assistantToolUseLine() {
        #expect(ClaudeStreamParser.events(fromLine: lines[2]) == [.toolUse(name: "mcp__cua__list_apps")])
    }
    @Test func assistantTextLineIgnored() { #expect(ClaudeStreamParser.events(fromLine: lines[3]).isEmpty) }
    @Test func successResult() { #expect(ClaudeStreamParser.events(fromLine: lines[4]) == [.turnFinished]) }
    @Test func errorResult() {
        let l = #"{"type":"result","subtype":"error_during_execution","is_error":true,"result":"로그인이 필요해요"}"#
        #expect(ClaudeStreamParser.events(fromLine: l) == [.error("로그인이 필요해요")])
    }
    @Test func interruptedResultIsFinish() {
        // 중단 후 오는 결과는 오류가 아니라 턴 끝으로 본다
        let l = #"{"type":"result","subtype":"error_during_execution","is_error":true}"#
        #expect(ClaudeStreamParser.events(fromLine: l) == [.turnFinished])
    }
    @Test func garbageLine() { #expect(ClaudeStreamParser.events(fromLine: "not json").isEmpty) }
}

@Suite struct LineProcessTests {
    @MainActor @Test(.enabled(if: isMac)) func echoesLines() async throws {
        let p = LineProcess(executable: "/bin/cat", arguments: [], environment: [:], cwd: URL(fileURLWithPath: "/tmp"))
        var got: [String] = []
        var exited = false
        p.onLine = { got.append($0) }
        p.onExit = { _ in exited = true }
        try p.start()
        try p.write(line: "a")
        for _ in 0..<50 where got.isEmpty { try await Task.sleep(nanoseconds: 20_000_000) }
        #expect(got == ["a"])
        p.terminate()
        for _ in 0..<50 where !exited { try await Task.sleep(nanoseconds: 20_000_000) }
        #expect(exited)
    }
}
