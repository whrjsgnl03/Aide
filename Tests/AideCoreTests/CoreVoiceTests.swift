import Foundation
import Testing
@testable import AideCore

/// 윈도우·리눅스판 말하기: aide-core 가 읽을 문장을 하나씩 보내고, 창이 OS 목소리로 읽는다
@MainActor @Suite struct CoreVoiceTests {
    typealias Rig = CoreAutomationTests.Rig

    func speaks(_ r: Rig) -> [String] { r.of("speak").compactMap { $0["text"] as? String } }

    @Test func sentencesAreSentOnceAsTheyComplete() {
        let r = Rig()
        r.server.handle(line: #"{"t":"ask","id":"q","text":"날씨"}"#)
        r.b.emit(.messageStarted)
        r.b.emit(.textDelta("오늘은 **맑아요**. 내일은"))
        #expect(speaks(r) == ["오늘은 맑아요."])
        r.b.emit(.textDelta(" 비가 와요"))
        r.b.emit(.turnFinished)
        #expect(speaks(r) == ["오늘은 맑아요.", "내일은 비가 와요"])
        #expect(r.of("speak").allSatisfy { $0["id"] as? String == "q" })
    }

    @Test func voiceQuestionGetsQuickAckFirst() {
        let r = Rig()
        r.server.handle(line: #"{"t":"ask","id":"v","text":"화면 설명해 줘","voice":true}"#)
        let first = r.of("speak").first
        #expect(first?["ack"] as? Bool == true)
        #expect(Ack.phrases.contains(first?["text"] as? String ?? ""))
        r.server.handle(line: #"{"t":"stop"}"#)
        r.server.handle(line: #"{"t":"ask","id":"t","text":"글로 물음"}"#)
        #expect(r.of("speak").filter { $0["id"] as? String == "t" }.isEmpty)
    }

    @Test func drawBlocksAreNotRead() {
        let r = Rig()
        r.server.handle(line: #"{"t":"ask","id":"d","text":"그려 줘"}"#)
        r.b.emit(.messageStarted)
        r.b.emit(.textDelta(#"<draw>{"target":"board","shapes":[]}</draw>그렸어요."#))
        r.b.emit(.turnFinished)
        #expect(speaks(r) == ["그렸어요."])
    }
}
