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

/// 짧게 누르면 계속 듣고, 다시 눌렀다 떼면 끝
@Suite struct OptionLatchTests {
    typealias D = OptionHoldDetector
    private func down(_ d: inout D, _ t: Double) -> HoldSignal { d.flagsChanged(optionDown: true, otherModifiersDown: false, at: t) }
    private func up(_ d: inout D, _ t: Double) -> HoldSignal { d.flagsChanged(optionDown: false, otherModifiersDown: false, at: t) }
    private func latched() -> D {
        var d = D(latchEnabled: true)
        _ = down(&d, 0); _ = up(&d, 0.15)
        return d
    }

    @Test func tapStartsAndNextTapEnds() {
        var d = D(latchEnabled: true)
        #expect(down(&d, 0) == .scheduleCheck(at: 0.4))
        #expect(up(&d, 0.15) == .latched)
        #expect(d.isLatched)
        #expect(d.deadline(at: 0.4) == .none)
        #expect(down(&d, 20) == .none)
        #expect(up(&d, 20.1) == .ended)
        #expect(!d.isLatched)
    }
    @Test func offMeansTapDoesNothing() {
        var d = D()
        _ = down(&d, 0)
        #expect(up(&d, 0.15) == .none)
    }
    @Test func holdStillWorks() {
        var d = D(latchEnabled: true)
        _ = down(&d, 0)
        #expect(d.deadline(at: 0.4) == .began)
        #expect(up(&d, 1) == .ended)
    }
    @Test func typingAndClickingWhileListeningDoesNotStop() {
        var d = latched()
        #expect(d.keyDown(at: 1) == .none)
        #expect(d.mouseDown(at: 2) == .none)
        #expect(d.isLatched)
    }
    /// 듣는 중에 ⌥+글자·⌥⇧ 단축키를 써도 끝나지 않는다
    @Test func shortcutWhileListeningDoesNotStop() {
        var d = latched()
        _ = down(&d, 1); _ = d.keyDown(at: 1.1)
        #expect(up(&d, 1.2) == .none)
        _ = down(&d, 2); _ = d.flagsChanged(optionDown: true, otherModifiersDown: true, at: 2.1)
        #expect(up(&d, 2.2) == .none)
        #expect(d.isLatched)
        _ = down(&d, 3)
        #expect(up(&d, 3.1) == .ended)
    }
    @Test func optionLetterAndComboDoNotStart() {
        var d = D(latchEnabled: true)
        _ = down(&d, 0); _ = d.keyDown(at: 0.1)
        #expect(up(&d, 0.2) == .none)
        _ = down(&d, 1); _ = d.flagsChanged(optionDown: true, otherModifiersDown: true, at: 1.1)
        #expect(up(&d, 1.2) == .none)
        #expect(!d.isLatched)
    }
    /// Esc 등으로 밖에서 끝냈으면 다음 짧게 누르기는 새로 시작이다 (누르고 있던 키를 떼는 것은 무시)
    @Test func unlatchFromOutside() {
        var d = latched()
        d.unlatch()
        _ = down(&d, 5)
        #expect(up(&d, 5.1) == .latched)
        _ = down(&d, 6); d.unlatch()
        #expect(up(&d, 6.1) == .none)
        #expect(!d.isLatched)
    }
}

/// 받아쓰기는 쉬었다 말하면 앞말을 버리고 새로 쓰기 시작할 수 있다 → 이어 붙인다
@Suite struct TranscriptJoinerTests {
    @Test func resetAfterPauseKeepsEarlierWords() {
        var j = TranscriptJoiner()
        #expect(j.feed("오늘 날씨", segmentEnded: false) == "오늘 날씨")
        #expect(j.feed("오늘 날씨 어때", segmentEnded: true) == "오늘 날씨 어때")
        #expect(j.feed("그리고", segmentEnded: false) == "오늘 날씨 어때 그리고")
        #expect(j.feed("그리고 내일은", segmentEnded: true) == "오늘 날씨 어때 그리고 내일은")
        #expect(j.feed("모레", segmentEnded: false) == "오늘 날씨 어때 그리고 내일은 모레")
    }
    @Test func cumulativeRecognizerIsNotDoubled() {
        var j = TranscriptJoiner()
        _ = j.feed("오늘 날씨 어때", segmentEnded: true)
        #expect(j.feed("오늘 날씨 어때 그리고", segmentEnded: false) == "오늘 날씨 어때 그리고")
        #expect(j.feed("오늘 날씨 어때 그리고 내일은", segmentEnded: true) == "오늘 날씨 어때 그리고 내일은")
    }
    @Test func revisionInsideSegmentReplaces() {
        var j = TranscriptJoiner()
        _ = j.feed("구글 들어갈", segmentEnded: false)
        #expect(j.feed("Google 들어가", segmentEnded: false) == "Google 들어가")
    }
    @Test func emptyResultKeepsText() {
        var j = TranscriptJoiner()
        _ = j.feed("안녕", segmentEnded: true)
        #expect(j.feed("", segmentEnded: true) == "안녕")
    }
}
