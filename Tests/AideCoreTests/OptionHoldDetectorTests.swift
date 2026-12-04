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
