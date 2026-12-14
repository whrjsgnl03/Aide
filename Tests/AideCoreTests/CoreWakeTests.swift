import Foundation
import Testing
@testable import AideCore

/// 윈도우·리눅스판 "하이 에이드": 창이 받아 적은 말 조각을 보내면 맥과 같은 규칙(WakeWordMatcher)으로 판단
@MainActor @Suite struct CoreWakeTests {
    typealias Rig = CoreAutomationTests.Rig
    func wake(_ r: Rig) -> [String: Any]? { r.of("wake").last }

    @Test func oneBreathAsksTheRest() {
        let r = Rig()
        r.server.handle(line: #"{"t":"wake","id":"w1","text":"하이 에이드, 지금 화면 설명해 줘"}"#)
        #expect(wake(r)?["result"] as? String == "ask")
        #expect(r.b.sent.last?.contains("지금 화면 설명해 줘") == true)
        #expect(r.b.sent.last?.contains("하이 에이드") == false)
        #expect(r.of("turn").last?["id"] as? String == "w1")
        #expect(r.of("speak").first?["ack"] as? Bool == true)
    }

    @Test func wakeWordAloneWaitsForQuestion() {
        let r = Rig()
        r.server.handle(line: #"{"t":"wake","id":"w2","text":"하이 에이드"}"#)
        #expect(wake(r)?["result"] as? String == "wakeup")
        #expect(r.backends.isEmpty)
        r.server.handle(line: #"{"t":"wake","id":"w3","text":"오늘 일정 알려 줘","awaiting":true}"#)
        #expect(wake(r)?["result"] as? String == "ask")
        #expect(r.b.sent.last?.contains("오늘 일정 알려 줘") == true)
    }

    @Test func ordinarySpeechIsIgnored() {
        let r = Rig()
        for t in ["하이웨이 드라이브 가자", "에이드 마시고 싶어", "감사합니다"] {
            r.server.handle(line: #"{"t":"wake","id":"x","text":"\#(t)"}"#)
            #expect(wake(r)?["result"] as? String == "none", "\(t)")
        }
        #expect(r.backends.isEmpty)
    }
}
