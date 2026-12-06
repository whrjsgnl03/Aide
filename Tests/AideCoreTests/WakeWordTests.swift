import Foundation
import Testing
@testable import AideCore

@Suite("WakeWordMatcherTests")
struct WakeWordMatcherTests {
    @Test("정확한 한국어 호출어와 변형 인식")
    func matchesKoreanVariants() {
        #expect(WakeWordMatcher.match("하이 에이드")?.remainder == "")
        #expect(WakeWordMatcher.match("하이에이드")?.remainder == "")
        #expect(WakeWordMatcher.match("하이 에이 드")?.remainder == "")
        #expect(WakeWordMatcher.match("하이 에이드야")?.remainder == "")
        #expect(WakeWordMatcher.match("하이 에이트")?.remainder == "")
        #expect(WakeWordMatcher.match("하이 에이든")?.remainder == "")
        #expect(WakeWordMatcher.match("하이 레이드")?.remainder == "")
        #expect(WakeWordMatcher.match("아이 에이드")?.remainder == "")
        #expect(WakeWordMatcher.match("헤이 에이드")?.remainder == "")
    }

    @Test("호출어 뒤 질문을 깔끔하게 분리")
    func extractsTrailingQuestion() {
        #expect(WakeWordMatcher.match("하이 에이드 지금 화면 설명해줘")?.remainder == "지금 화면 설명해줘")
        #expect(WakeWordMatcher.match("하이에이드야 오늘 날씨 어때?")?.remainder == "오늘 날씨 어때?")
        #expect(WakeWordMatcher.match("하이, 에이드! 이거 번역해줘")?.remainder == "이거 번역해줘")
        #expect(WakeWordMatcher.match("어 저기 하이 에이드 이거 뭐야")?.remainder == "이거 뭐야")
        #expect(WakeWordMatcher.match("Hi Aide, summarize this page")?.remainder == "summarize this page")
        #expect(WakeWordMatcher.match("Hey Aid what time is it")?.remainder == "what time is it")
    }

    @Test("호출어를 두 번 말하면 마지막 호출어 뒤만 질문으로 쓴다")
    func usesLastOccurrence() {
        #expect(WakeWordMatcher.match("하이 에이드 하이 에이드 지금 몇 시야")?.remainder == "지금 몇 시야")
        #expect(WakeWordMatcher.match("하이 에이드 잠깐 하이 에이드 번역해줘")?.remainder == "번역해줘")
    }

    @Test("일반 문장·불완전 입력·단어 경계 밖 오탐 방지")
    func rejectsFalsePositives() {
        #expect(WakeWordMatcher.match("") == nil)
        #expect(WakeWordMatcher.match("하이") == nil)
        #expect(WakeWordMatcher.match("에이드 마시고 싶어") == nil)
        #expect(WakeWordMatcher.match("레몬 에이드 하나 주세요") == nil)
        #expect(WakeWordMatcher.match("하이 에이") == nil)           // 말하는 중 조기 오탐 금지
        #expect(WakeWordMatcher.match("하이웨이 드라이브 가자") == nil) // 단어 경계 위반
        #expect(WakeWordMatcher.match("하이에이드가 뭔가요") == nil)    // 조사 '가'는 호격 아님
        #expect(WakeWordMatcher.match("하이 에이드야구 보러 가자") == nil) // '야구'의 '야'는 호격 아님
        #expect(WakeWordMatcher.match("highaiding something") == nil)
    }
}

@Suite("WakeSessionStateMachineTests")
struct WakeSessionStateMachineTests {
    @Test("한 호흡 호출: '하이 에이드 질문' → 침묵 후 자동 전송")
    func oneBreathFlow() {
        var sm = WakeSessionStateMachine()
        #expect(sm.transcriptUpdated("하이 에이드 지금 몇 시야", at: 10.0) == [.triggered(initialQuestion: "지금 몇 시야")])
        #expect(sm.isCapturing)

        // 1.2초 침묵은 아직 전송 안 함
        #expect(sm.tick(at: 11.2) == [])
        // 1.4초 침묵 도달 → 전송
        #expect(sm.tick(at: 11.4) == [.submit("지금 몇 시야")])
        #expect(!sm.isCapturing)
    }

    @Test("두 단계 호출: '하이 에이드' → 잠시 뒤 질문 → 자동 전송")
    func twoStepFlow() {
        var sm = WakeSessionStateMachine()
        #expect(sm.transcriptUpdated("하이 에이드", at: 1.0) == [.triggered(initialQuestion: "")])
        #expect(sm.tick(at: 3.0) == [])  // 6초 전까지는 기다린다

        #expect(sm.transcriptUpdated("하이 에이드 오늘 날씨", at: 3.2) == [.partialQuestion("오늘 날씨")])
        #expect(sm.transcriptUpdated("하이 에이드 오늘 날씨 어때", at: 3.8) == [.partialQuestion("오늘 날씨 어때")])
        #expect(sm.tick(at: 5.1) == [])
        #expect(sm.tick(at: 5.2) == [.submit("오늘 날씨 어때")])
    }

    @Test("2초 이상 침묵 뒤 인식기가 새 문장으로 초기화해도 질문을 온전히 받는다")
    func segmentResetAfterPauseCapturesQuestion() {
        var sm = WakeSessionStateMachine()
        #expect(sm.transcriptUpdated("하이에이드", at: 10.0) == [.triggered(initialQuestion: "")])
        // 2초 침묵 뒤 인식기가 "하이에이드" 없이 새 문장을 보내는 실제 macOS 동작
        #expect(sm.transcriptUpdated("지", at: 13.0) == [.partialQuestion("지")])
        #expect(sm.transcriptUpdated("지금 몇 시야", at: 13.8) == [.partialQuestion("지금 몇 시야")])
        #expect(sm.tick(at: 15.2) == [.submit("지금 몇 시야")])
    }

    @Test("세그먼트 초기화 뒤 '하'로 시작하는 질문도 정상 인식한다")
    func segmentResetStartingWithHa() {
        var sm = WakeSessionStateMachine()
        #expect(sm.transcriptUpdated("하이에이드", at: 10.0) == [.triggered(initialQuestion: "")])
        #expect(sm.transcriptUpdated("하나만 물어볼게", at: 13.0) == [.partialQuestion("하나만 물어볼게")])
        #expect(sm.tick(at: 14.4) == [.submit("하나만 물어볼게")])
    }

    @Test("호출어만 부르고 말이 없으면 6초 뒤 조용히 취소")
    func bareWakeWordTimesOut() {
        var sm = WakeSessionStateMachine()
        #expect(sm.transcriptUpdated("하이 에이드", at: 10.0) == [.triggered(initialQuestion: "")])
        #expect(sm.tick(at: 15.9) == [])
        #expect(sm.tick(at: 16.0) == [.timeoutCancelled])
        #expect(!sm.isCapturing)
    }

    @Test("말하는 중 오디오 레벨이 침묵 타이머를 연장한다 (단, 호출 직후 알림음은 무시)")
    func audioLevelExtendsSilenceAfterGrace() {
        var sm = WakeSessionStateMachine()
        _ = sm.transcriptUpdated("하이 에이드 지금", at: 10.0)
        // 호출 직후 0.1초(grace 0.3초 이내)의 알림음은 무시
        sm.audioLevel(rms: 0.1, at: 10.1)
        // 0.8초에 실제 말소리 → lastSpeechAt 이 10.8로 연장됨
        sm.audioLevel(rms: 0.05, at: 10.8)
        #expect(sm.tick(at: 12.1) == [])  // 10.8 + 1.4 = 12.2 이므로 아직 안 보냄
        #expect(sm.tick(at: 12.2) == [.submit("지금")])
    }

    @Test("전송 직후 쿨다운 동안 잔여 인식 결과로 재호출되지 않는다")
    func cooldownPreventsRetrigger() {
        var sm = WakeSessionStateMachine()
        _ = sm.transcriptUpdated("하이 에이드 안녕", at: 10.0)
        #expect(sm.tick(at: 11.4) == [.submit("안녕")])
        // 0.5초 뒤 잔여 문장이 와도 무시
        #expect(sm.transcriptUpdated("하이 에이드 안녕", at: 11.9) == [])
        // 1.0초 뒤에는 다시 호출 가능
        #expect(sm.transcriptUpdated("하이 에이드 다시", at: 12.4) == [.triggered(initialQuestion: "다시")])
    }

    @Test("호출 직후 인식 세션이 끊기면 호출어 없이 이어서 질문을 받는다")
    func restartsCaptureWithoutWakePrefix() {
        var sm = WakeSessionStateMachine()
        _ = sm.transcriptUpdated("하이 에이드", at: 10.0)
        #expect(sm.recognitionEnded(finalText: "하이 에이드", at: 11.0) == [.restartCaptureRecognition])
        #expect(sm.isCapturing)

        // 새 세션에서는 "하이 에이드" 없이 질문만 들어와도 바로 인식된다
        #expect(sm.transcriptUpdated("유튜브 틀어줘", at: 12.0) == [.partialQuestion("유튜브 틀어줘")])
        #expect(sm.tick(at: 13.4) == [.submit("유튜브 틀어줘")])
    }

    @Test("앞부분 호출어에 조사가 붙거나 '하의에이드'로 바뀌어도 질문만 깔끔하게 뽑는다")
    func handlesLoosePrefixRewrite() {
        var sm = WakeSessionStateMachine()
        _ = sm.transcriptUpdated("하이 에이드", at: 10.0)
        #expect(sm.transcriptUpdated("하이에이드가 오늘 날씨 어때", at: 10.6) == [.partialQuestion("오늘 날씨 어때")])
        #expect(sm.transcriptUpdated("하의에이드 오늘 날씨 어때", at: 10.8) == [])
        #expect(sm.currentQuestion == "오늘 날씨 어때")
        #expect(sm.tick(at: 12.0) == [.submit("오늘 날씨 어때")])
    }

    @Test("호출 직후 '하이에이' 같은 미완성 깜빡임은 질문으로 전송하지 않는다")
    func ignoresIncompleteWakeFlicker() {
        var sm = WakeSessionStateMachine()
        _ = sm.transcriptUpdated("하이에이드", at: 10.0)
        #expect(sm.transcriptUpdated("하이에이", at: 10.2) == [])
        #expect(sm.currentQuestion == "")
    }

    @Test("최대 수집 시간 초과 시 강제 전송")
    func maxCaptureDurationSubmits() {
        var sm = WakeSessionStateMachine()
        _ = sm.transcriptUpdated("하이 에이드 긴 질문", at: 0.0)
        // 계속 소음이 들어와도 25초에 전송
        sm.audioLevel(rms: 0.05, at: 24.5)
        #expect(sm.tick(at: 25.0) == [.submit("긴 질문")])
    }

    @Test("취소 시 대기 상태로 돌아가고 쿨다운이 적용된다")
    func cancelResetsState() {
        var sm = WakeSessionStateMachine()
        _ = sm.transcriptUpdated("하이 에이드", at: 1.0)
        sm.cancel(at: 1.5)
        #expect(!sm.isCapturing)
        #expect(sm.transcriptUpdated("하이 에이드", at: 2.0) == [])
        #expect(sm.transcriptUpdated("하이 에이드", at: 2.5) == [.triggered(initialQuestion: "")])
    }
}

@Suite("VoiceActivityGateTests")
struct VoiceActivityGateTests {
    @Test("무음에서는 인식기를 켜지 않고, 말소리가 들어오면 즉시 켠다")
    func startsOnSpeechAndStopsOnSilence() {
        var vad = VoiceActivityGate()
        #expect(vad.process(rms: 0.003, at: 0.0, muted: false, isCapturing: false) == .none)
        #expect(!vad.isActive)

        #expect(vad.process(rms: 0.03, at: 1.0, muted: false, isCapturing: false) == .startRecognition)
        #expect(vad.isActive)

        // 1.5초 침묵은 아직 유지
        #expect(vad.process(rms: 0.002, at: 2.5, muted: false, isCapturing: false) == .none)
        // 1.8초 침묵 도달 → 인식기 중지
        #expect(vad.process(rms: 0.002, at: 2.8, muted: false, isCapturing: false) == .stopRecognition)
        #expect(!vad.isActive)
    }

    @Test("장시간 연속 소리 시 60초 제한 전에 인식기를 재활용한다")
    func recyclesLongIdleSession() {
        var vad = VoiceActivityGate()
        #expect(vad.process(rms: 0.04, at: 0.0, muted: false, isCapturing: false) == .startRecognition)
        #expect(vad.process(rms: 0.04, at: 39.0, muted: false, isCapturing: false) == .none)
        #expect(vad.process(rms: 0.04, at: 40.0, muted: false, isCapturing: false) == .recycleRecognition)
    }

    @Test("음소거(TTS 재생 중)에는 인식기를 멈추고 새로 켜지 않는다")
    func muteStopsAndSuppressesIdle() {
        var vad = VoiceActivityGate()
        #expect(vad.process(rms: 0.05, at: 0.0, muted: true, isCapturing: false) == .none)
        #expect(vad.process(rms: 0.05, at: 1.0, muted: false, isCapturing: false) == .startRecognition)
        #expect(vad.process(rms: 0.05, at: 2.0, muted: true, isCapturing: false) == .stopRecognition)
        #expect(!vad.isActive)
    }

    @Test("질문 수집 중에는 VAD가 인식기를 끄거나 재활용하지 않는다")
    func capturingBypassedByVAD() {
        var vad = VoiceActivityGate()
        _ = vad.process(rms: 0.05, at: 0.0, muted: false, isCapturing: false)
        #expect(vad.process(rms: 0.001, at: 10.0, muted: false, isCapturing: true) == .none)
        #expect(vad.process(rms: 0.05, at: 50.0, muted: false, isCapturing: true) == .none)
    }
}
