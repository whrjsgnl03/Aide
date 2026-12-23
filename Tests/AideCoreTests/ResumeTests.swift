import Foundation
import Testing
@testable import AideCore

@Suite struct ResumeArgsTests {
    let ws = URL(fileURLWithPath: "/tmp")
    @Test func claudeResumes() {
        let a = ClaudeBackend(claudePath: "/x", model: nil, resumeId: "S1", env: [:], workspace: ws).arguments()
        #expect(zip(a, a.dropFirst()).contains { $0 == "--resume" && $1 == "S1" })
        let fresh = ClaudeBackend(claudePath: "/x", model: nil, env: [:], workspace: ws).arguments()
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
    /// thread/resume 은 -c 로 준 모델·effort 를 무시하고 예전 것을 쓴다(실제 확인) → 요청에 직접 넣는다
    @Test func codexResumeCarriesModelAndEffort() {
        let p = CodexBackend.threadRequest(resumeId: "T1", cwd: "/w", model: "gpt-a", effort: "high").params
        #expect(p["model"] as? String == "gpt-a")
        #expect((p["config"] as? [String: Any])?["model_reasoning_effort"] as? String == "high")
        #expect(CodexBackend.threadRequest(resumeId: "T1", cwd: "/w").params["model"] == nil)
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
    @Test(.enabled(if: isMac)) func resumedConversationStillGetsLatestInstructions() {
        // 예전 대화를 이어 붙여도, 지시문은 버전마다 바뀌므로 켜질 때 첫 질문에 다시 붙인다
        let b = AgyBackend(agyPath: "/x", model: nil, resumeId: "C1", env: [:], workspace: URL(fileURLWithPath: "/tmp"))
        #expect(b.needsInstructions)
        #expect(AgyBackend.firstTurn("질문").hasPrefix(AgyBackend.instructions))
        #expect(AgyBackend.instructions.contains("<draw>"))
    }
}
