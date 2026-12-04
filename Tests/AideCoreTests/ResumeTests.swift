import Foundation
import Testing
@testable import AideCore

@Suite struct ResumeArgsTests {
    let ws = URL(fileURLWithPath: "/tmp")
    @Test func claudeResumes() {
        let a = ClaudeBackend(claudePath: "/x", cuaDriverPath: "/c", model: nil, resumeId: "S1", env: [:], workspace: ws).arguments()
        #expect(zip(a, a.dropFirst()).contains { $0 == "--resume" && $1 == "S1" })
        let fresh = ClaudeBackend(claudePath: "/x", cuaDriverPath: "/c", model: nil, env: [:], workspace: ws).arguments()
        #expect(!fresh.contains("--resume"))
    }
    @Test func agyResumes() {
        let a = AgyBackend(agyPath: "/x", model: nil, resumeId: "C1", env: [:], workspace: ws).arguments()
        #expect(zip(a, a.dropFirst()).contains { $0 == "--conversation" && $1 == "C1" })
    }
    @Test func codexResumesThread() {
        let r = CodexBackend.threadRequest(resumeId: "T1", cwd: "/w")
        #expect(r.method == "thread/resume")
        #expect(r.params["threadId"] as? String == "T1")
        #expect(CodexBackend.threadRequest(resumeId: nil, cwd: "/w").method == "thread/start")
    }
}

@MainActor @Suite struct ResumeSessionTests {
    @Test func sessionEventIsSaved() {
        let h = Harness(); h.ask()
        h.b.emit(.session("abc"))
        #expect(h.saved.last == "abc")
    }
    @Test func newConversationClearsSaved() {
        let h = Harness(); h.ask(); h.b.emit(.session("abc"))
        h.c.newConversation()
        #expect(h.saved.last == .some(nil))
    }
    @Test func switchingModelKeepsSaved() {
        let h = Harness(); h.ask(); h.b.emit(.session("abc"))
        h.c.replaceBackendFactory { FakeBackend() }
        #expect(h.saved.last == "abc")
    }
    @Test func failedResumeClearsSaved() {
        // 이어 붙이기가 실패해 세션 신호 없이 꺼지면 저장된 ID 를 지워 다음엔 새로 시작
        let h = Harness(); h.ask()
        h.b.emit(.exited)
        #expect(h.saved.last == .some(nil))
    }
    @Test func exitAfterSessionKeepsSaved() {
        let h = Harness(); h.ask(); h.b.emit(.session("abc")); h.b.emit(.turnFinished)
        h.b.emit(.exited)
        #expect(h.saved.last == "abc")
    }
}

@Suite struct AgyInstructionTests {
    @Test func resumedConversationStillGetsLatestInstructions() {
        // 예전 대화를 이어 붙여도, 지시문은 버전마다 바뀌므로 켜질 때 첫 질문에 다시 붙인다
        let b = AgyBackend(agyPath: "/x", model: nil, resumeId: "C1", env: [:], workspace: URL(fileURLWithPath: "/tmp"))
        #expect(b.needsInstructions)
        #expect(AgyBackend.firstTurn("질문").hasPrefix(AgyBackend.instructions))
        #expect(AgyBackend.instructions.contains("<draw>"))
    }
}
