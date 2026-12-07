import Testing
@testable import AideCore

@Suite struct OptionHoldDetectorTests {
    @Test func holdBeyondThresholdBegins() {
        var d = OptionHoldDetector()
        #expect(d.flagsChanged(optionDown: true, otherModifiersDown: false, at: 0) == .scheduleCheck(at: 0.4))
        #expect(d.deadline(at: 0.4) == .began)
        #expect(d.flagsChanged(optionDown: false, otherModifiersDown: false, at: 1.0) == .ended)
    }
    @Test func shortTapNeverBegins() {
        var d = OptionHoldDetector()
        _ = d.flagsChanged(optionDown: true, otherModifiersDown: false, at: 0)
        #expect(d.flagsChanged(optionDown: false, otherModifiersDown: false, at: 0.2) == .none)
        #expect(d.deadline(at: 0.4) == .none)
    }
    @Test func optionPlusLetterCancels() {
        var d = OptionHoldDetector()
        _ = d.flagsChanged(optionDown: true, otherModifiersDown: false, at: 0)
        #expect(d.keyDown(at: 0.1) == .none)
        #expect(d.deadline(at: 0.4) == .none)
    }
    @Test func optionCommandCancels() {
        var d = OptionHoldDetector()
        _ = d.flagsChanged(optionDown: true, otherModifiersDown: false, at: 0)
        _ = d.flagsChanged(optionDown: true, otherModifiersDown: true, at: 0.1)
        #expect(d.deadline(at: 0.4) == .none)
    }
    @Test func optionClickCancels() {
        var d = OptionHoldDetector()
        _ = d.flagsChanged(optionDown: true, otherModifiersDown: false, at: 0)
        _ = d.mouseDown(at: 0.2)
        #expect(d.deadline(at: 0.4) == .none)
    }
    @Test func staleDeadlineIgnored() {
        var d = OptionHoldDetector()
        _ = d.flagsChanged(optionDown: true, otherModifiersDown: false, at: 0)
        _ = d.flagsChanged(optionDown: false, otherModifiersDown: false, at: 0.1)
        #expect(d.flagsChanged(optionDown: true, otherModifiersDown: false, at: 0.3) == .scheduleCheck(at: 0.7))
        #expect(d.deadline(at: 0.4) == .none)
        #expect(d.deadline(at: 0.7) == .began)
    }
    @Test(.disabled("Review #6: keys after begin now cancel")) func keysAfterBeginDoNotEnd() {
        var d = OptionHoldDetector()
        _ = d.flagsChanged(optionDown: true, otherModifiersDown: false, at: 0)
        _ = d.deadline(at: 0.4)
        #expect(d.keyDown(at: 0.6) == .none)
        #expect(d.isHolding)
    }
}

@Suite struct AccidentalHoldTests {
    // 실사용 로그에서 뽑은 값
    @Test func quietOrShortEmptyIsAccidental() {
        #expect(AccidentalHold.isAccidental(transcript: "", peak: 0.003, buffers: 4))
        #expect(AccidentalHold.isAccidental(transcript: "", peak: 0.024, buffers: 20))   // 길지만 조용함
        #expect(AccidentalHold.isAccidental(transcript: "", peak: 0.224, buffers: 11))   // 크지만 아주 짧음
        #expect(AccidentalHold.isAccidental(transcript: "  ", peak: 0.01, buffers: 30))
    }
    @Test func realSpeechIsNot() {
        #expect(!AccidentalHold.isAccidental(transcript: "", peak: 0.33, buffers: 40))   // 말했는데 못 알아들음 → 안내
        #expect(!AccidentalHold.isAccidental(transcript: "이거 뭐야", peak: 0.01, buffers: 3))
    }
}
