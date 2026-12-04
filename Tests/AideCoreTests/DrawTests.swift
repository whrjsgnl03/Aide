import Foundation
import Testing
@testable import AideCore

@Suite struct DrawCommandTests {
    @Test func decodesScreenShapes() throws {
        let json = #"{"target":"screen","shapes":[{"type":"arrow","from":[100,200],"to":[300,400],"color":"red"},{"type":"circle","center":[50,60],"radius":20},{"type":"box","rect":[10,20,30,40]},{"type":"highlight","rect":[1,2,3,4]},{"type":"text","at":[5,6],"text":"여기"},{"type":"number","at":[7,8],"n":2},{"type":"line","points":[[0,0],[10,10],[20,0]]}]}"#
        let c = try DrawCommand.decode(json)
        #expect(c.target == .screen)
        #expect(c.shapes.count == 7)
        #expect(c.shapes[0] == .arrow(from: Pt(100, 200), to: Pt(300, 400), color: .red))
        #expect(c.shapes[1] == .circle(center: Pt(50, 60), radius: 20, color: .yellow))   // 기본 색은 노랑
        #expect(c.shapes[4] == .text(at: Pt(5, 6), text: "여기", size: 18, color: .yellow))
        #expect(c.shapes[5] == .number(at: Pt(7, 8), n: 2, color: .yellow))
    }
    @Test func boardTargetAndClear() throws {
        let c = try DrawCommand.decode(#"{"target":"board","clear":true,"shapes":[]}"#)
        #expect(c.target == .board && c.clear)
    }
    @Test func unknownShapesSkipped() throws {
        let c = try DrawCommand.decode(#"{"shapes":[{"type":"sparkle"},{"type":"box","rect":[1,1,2,2]}]}"#)
        #expect(c.target == .screen && c.shapes.count == 1)
    }
}

@Suite struct DrawExtractorTests {
    @Test func stripsCompleteBlockAndEmitsOnce() {
        var x = DrawExtractor()
        let r1 = x.process(#"크롬이에요. <draw>{"shapes":[{"type":"box","rect":[1,2,3,4]}]}</draw> 여기를 보세요."#)
        #expect(r1.visible == "크롬이에요.  여기를 보세요.")
        #expect(r1.newCommands.count == 1)
        let r2 = x.process(#"크롬이에요. <draw>{"shapes":[{"type":"box","rect":[1,2,3,4]}]}</draw> 여기를 보세요. 끝."#)
        #expect(r2.newCommands.isEmpty)   // 같은 블록은 한 번만
    }
    @Test func hidesPartialBlockWhileStreaming() {
        var x = DrawExtractor()
        let r = x.process(#"보세요. <draw>{"shapes":[{"ty"#)
        #expect(r.visible == "보세요. ")
        #expect(r.newCommands.isEmpty)
    }
    @Test func hidesPartialOpeningTag() {
        var x = DrawExtractor()
        #expect(x.process("보세요. <dr").visible == "보세요. ")
    }
    @Test func badJsonIgnored() {
        var x = DrawExtractor()
        let r = x.process("a <draw>not json</draw> b")
        #expect(r.visible == "a  b")
        #expect(r.newCommands.isEmpty)
    }
    @Test func resetForNewMessage() {
        var x = DrawExtractor()
        _ = x.process(#"<draw>{"shapes":[]}</draw>"#)
        x.reset()
        #expect(x.process(#"<draw>{"shapes":[]}</draw>"#).newCommands.count == 1)
    }
}

@MainActor @Suite struct DrawSessionTests {
    @Test func drawBlockNotShownNotSpokenButDrawn() {
        let h = Harness()
        var drawn: [DrawCommand] = []
        h.c.onDraw = { drawn.append($0) }
        h.ask()
        h.b.emit(.textDelta(#"여기예요. <draw>{"shapes":[{"type":"circle","center":[10,10],"radius":5}]}</draw> 크롬 탭이에요."#))
        h.b.emit(.turnFinished)
        #expect(!h.c.answerText.contains("draw"))
        #expect(h.speaker.spoken.allSatisfy { !$0.contains("draw") && !$0.contains("{") })
        #expect(drawn.count == 1)
    }
    @Test func newQuestionClearsDrawings() {
        let h = Harness()
        var clears = 0
        h.c.onClearDrawings = { clears += 1 }
        h.ask(); h.b.emit(.turnFinished)
        h.ask("또")
        #expect(clears >= 2)
    }
    @Test func systemPromptTeachesDrawing() {
        #expect(PromptBuilder.systemPrompt.contains("<draw>"))
    }
}
