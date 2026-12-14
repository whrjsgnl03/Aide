import Testing
@testable import AideCore

@Suite struct TurnTrackerTests {
    // Review #1: 중단 확인 전에 새 질문을 보내도 타이머가 새 턴을 죽이면 안 된다
    @Test func killTimerSparesNewTurn() {
        var t = TurnTracker()
        _ = t.begin()
        let interrupted = t.interrupt()!
        _ = t.begin()                          // 확인 오기 전 새 질문
        #expect(t.shouldKill(interrupted))     // 아직 확인 안 됨 → 죽여야 맞다… 
        #expect(t.finishReceived() == false)   // 늦게 온 확인은 이전 턴 것
        #expect(!t.shouldKill(interrupted))    // 확인 후에는 죽이지 않는다
        #expect(t.inTurn)                      // 새 턴은 여전히 진행 중 (Esc 가능)
        #expect(t.finishReceived() == true)    // 새 턴의 끝
        #expect(!t.inTurn)
    }
    @Test func interruptWhenIdleIsNil() {
        var t = TurnTracker()
        #expect(t.interrupt() == nil)
    }
    @Test func timerSparesAcknowledgedTurn() {
        var t = TurnTracker()
        _ = t.begin()
        let s = t.interrupt()!
        _ = t.finishReceived()
        #expect(!t.shouldKill(s))
        #expect(!t.inTurn)
    }
}

@Suite struct ReviewEnvTests {
    // Review #5
    @Test func stripsClaudeSessionVars() {
        let env = ["CLAUDE_CODE_SESSION_ID": "x", "CLAUDE_CODE_CHILD_SESSION": "1", "CLAUDE_CODE_MESSAGING_SOCKET": "s",
                   "CLAUDE_CODE_EXECPATH": "p", "CLAUDE_PID": "1", "CLAUDE_EFFORT": "high",
                   "CLAUDE_CODE_OAUTH_TOKEN": "keep", "HOME": "/Users/u"]
        let out = CleanEnvironment.make(from: env, home: "/Users/u", windows: false)
        #expect(Set(out.keys) == ["CLAUDE_CODE_OAUTH_TOKEN", "HOME", "PATH"])
    }
    @Test func stripsCmuxVars() {
        // cmux 안에서 켜면 Aide 의 AI 가 cmux 알림으로 새어 나간다
        let out = CleanEnvironment.make(from: ["CMUX_SOCKET_PATH": "/x", "CMUX_SURFACE_ID": "1", "HOME": "/Users/u"], home: "/Users/u", windows: false)
        #expect(Set(out.keys) == ["HOME", "PATH"])
    }
}

@Suite struct ReviewHoldTests {
    // Review #6: 듣기 시작한 뒤 ⌥+화살표 등 다른 키 → 취소
    @Test func keyAfterBeginCancels() {
        var d = OptionHoldDetector()
        _ = d.flagsChanged(optionDown: true, otherModifiersDown: false, at: 0)
        _ = d.deadline(at: 0.4)
        #expect(d.keyDown(at: 0.6) == .cancelled)
        #expect(!d.isHolding)
        #expect(d.flagsChanged(optionDown: false, otherModifiersDown: false, at: 1) == .none)
    }
    @Test func clickAfterBeginCancels() {
        var d = OptionHoldDetector()
        _ = d.flagsChanged(optionDown: true, otherModifiersDown: false, at: 0)
        _ = d.deadline(at: 0.4)
        #expect(d.mouseDown(at: 0.6) == .cancelled)
    }
    @Test func otherModifierAfterBeginCancels() {
        var d = OptionHoldDetector()
        _ = d.flagsChanged(optionDown: true, otherModifiersDown: false, at: 0)
        _ = d.deadline(at: 0.4)
        #expect(d.flagsChanged(optionDown: true, otherModifiersDown: true, at: 0.6) == .cancelled)
    }
}

@MainActor @Suite struct ReviewSessionTests {
    // Review #4, #2: 권한/마이크 문제를 창에 보여준다
    @Test func showErrorDisplays() {
        let h = Harness()
        h.c.showError("권한이 필요해요: 마이크")
        #expect(h.c.phase == .error("권한이 필요해요: 마이크"))
    }
    @Test func cancelListeningHides() {
        let h = Harness(); h.c.warmUp()
        h.c.listeningStarted()
        h.c.cancelListening()
        #expect(h.c.phase == .hidden)
        #expect(h.b.sent.isEmpty)
    }
}
