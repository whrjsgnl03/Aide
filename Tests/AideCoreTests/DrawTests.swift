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
    @Test func newQuestionKeepsDrawings() {
        // 말을 걸어도 그림은 남는다 (사용자 요청)
        let h = Harness()
        var clears = 0
        h.c.onClearDrawings = { clears += 1 }
        h.ask(); h.b.emit(.turnFinished)
        h.c.startTyping()
        h.ask("또")
        #expect(clears == 0)
    }
    @Test(.enabled(if: isMac)) func systemPromptTeachesDrawing() {
        #expect(PromptBuilder.systemPrompt.contains("<draw>"))
    }
}

@Suite struct DrawStreamingTests {
    @Test func emitsEachShapeAsItIsWritten() {
        var x = DrawExtractor()
        let a = #"<draw>{"target":"board","clear":true,"shapes":[{"type":"box","rect":[1,2,3,4]},{"type":"ci"#
        let r1 = x.process(a)
        #expect(r1.visible.isEmpty)
        #expect(r1.newCommands == [DrawCommand(target: .board, clear: true, shapes: [.box(rect: DRect(1, 2, 3, 4), color: .yellow)])])
        let b = a + #"rcle","center":[5,6],"radius":7}"#
        let r2 = x.process(b)
        #expect(r2.newCommands == [DrawCommand(target: .board, clear: false, shapes: [.circle(center: Pt(5, 6), radius: 7, color: .yellow)])])
        let c = b + #",{"type":"number","at":[1,1],"n":3}]}</draw> 설명"#
        let r3 = x.process(c)
        #expect(r3.visible == " 설명")
        #expect(r3.newCommands == [DrawCommand(target: .board, clear: false, shapes: [.number(at: Pt(1, 1), n: 3, color: .yellow)])])
        #expect(x.process(c + " 끝.").newCommands.isEmpty)   // 다시 안 그림
    }
    @Test func waitsForTargetBeforeStreaming() {
        var x = DrawExtractor()
        #expect(x.process(#"<draw>{"shapes":[{"type":"box","rect":[1,2,3,4]},"#).newCommands.isEmpty)
        let r = x.process(#"<draw>{"shapes":[{"type":"box","rect":[1,2,3,4]}],"target":"board"}</draw>"#)
        #expect(r.newCommands.count == 1 && r.newCommands[0].target == .board)
    }
    @Test func bracesInsideStringsDontConfuse() {
        var x = DrawExtractor()
        let r = x.process(#"<draw>{"target":"screen","shapes":[{"type":"text","at":[1,1],"text":"a}b{"},{"type":"bo"#)
        #expect(r.newCommands.first?.shapes == [.text(at: Pt(1, 1), text: "a}b{", size: 18, color: .yellow)])
    }
}

@Suite struct DrawLayoutTests {
    @Test func flowPlacesBoxesAndArrows() throws {
        let c = try DrawCommand.decode(#"{"target":"board","shapes":[{"type":"flow","steps":["입력","처리","출력"]}]}"#)
        let boxes = c.shapes.compactMap { if case .box(let r, _) = $0 { return r } else { return nil } }
        let arrows = c.shapes.filter { if case .arrow = $0 { return true } else { return false } }
        #expect(boxes.count == 3 && arrows.count == 2)
        #expect(boxes[0].x < boxes[1].x && boxes[1].x < boxes[2].x)
        #expect(boxes.allSatisfy { $0.x >= 0 && $0.x + $0.w <= 720 && $0.y >= 0 && $0.y + $0.h <= 440 })
    }
    @Test func flowWrapsAfterFour() throws {
        let c = try DrawCommand.decode(#"{"target":"board","shapes":[{"type":"flow","steps":["1","2","3","4","5","6"]}]}"#)
        let boxes = c.shapes.compactMap { if case .box(let r, _) = $0 { return r } else { return nil } }
        #expect(boxes.count == 6 && boxes[4].y > boxes[0].y)
        #expect(abs(boxes[4].x - boxes[3].x) < 1)   // 지그재그: 5번째는 4번째 바로 아래
        #expect(boxes[5].x < boxes[4].x)
        #expect(boxes.allSatisfy { $0.y + $0.h <= 440 })
    }
    @Test func seqDrawsMessagesInOrder() throws {
        let c = try DrawCommand.decode(#"{"target":"board","shapes":[{"type":"seq","actors":["Client","Server"],"messages":[["Client","Server","SYN"],["Server","Client","SYN-ACK"],["Client","Server","ACK"]]}]}"#)
        let arrows = c.shapes.compactMap { if case .arrow(let f, let t, _) = $0 { return (f, t) } else { return nil } }
        #expect(arrows.count == 3)
        #expect(arrows[0].0.x < arrows[0].1.x && arrows[1].0.x > arrows[1].1.x)   // 오른쪽, 왼쪽, 오른쪽
        #expect(arrows[0].0.y < arrows[1].0.y && arrows[1].0.y < arrows[2].0.y)
        #expect(arrows.allSatisfy { $0.0.y <= 440 })
    }
}

@Suite struct DrawAnchorTests {
    @Test func decodesFindAsAnchored() throws {
        let c = try DrawCommand.decode(#"{"target":"screen","shapes":[{"type":"highlight","find":"강한 빛","color":"orange"},{"type":"text","find":"온도","text":"추울수록 몸집↑"},{"type":"number","find":"빛과 생물","n":2}]}"#)
        #expect(c.shapes.count == 3)
        guard case .anchored(let a) = c.shapes[0] else { Issue.record("not anchored"); return }
        #expect(a.kind == .highlight && a.find == "강한 빛" && a.color == .orange)
        guard case .anchored(let t) = c.shapes[1] else { Issue.record("not anchored"); return }
        #expect(t.label == "추울수록 몸집↑")
    }
    @Test func resolvesAroundFoundText() {
        let r = DRect(100, 200, 80, 20)
        let h = AnchoredShape(kind: .highlight, find: "x", color: .yellow, label: nil, n: nil, hint: nil, size: 18)
        #expect(h.resolve(r) == .highlight(rect: DRect(97, 198, 86, 24), color: .yellow))
        let a = AnchoredShape(kind: .arrow, find: "x", color: .red, label: nil, n: nil, hint: nil, size: 18)
        guard case .arrow(let from, let to, _) = a.resolve(r) else { Issue.record("not arrow"); return }
        #expect(to.x > 180 && from.x > to.x && to.y == 210)   // 오른쪽에서 글자를 가리킨다
        let t = AnchoredShape(kind: .text, find: "x", color: .white, label: "설명", n: nil, hint: nil, size: 18)
        guard case .text(let at, _, _, _) = t.resolve(r, screenWidth: 230) else { Issue.record("not text"); return }
        #expect(at.y > 220)   // 오른쪽에 자리가 없으면 아래로
    }
}

@Suite struct TextMatchTests {
    @Test func toleratesOCRMistakes() {
        let line = "강한 빚을 받는 잎은 울타리조직이 발달해 두껍고, 약한 빚을 받는 잎은 얇고 넓다."
        let r = TextMatch.find("강한 빛을 받는 잎은", in: line)
        #expect(r.map { String(line[$0]) } == "강한 빚을 받는 잎은")
        #expect(TextMatch.find("개체 → 개체군", in: "개체 - 개체군 - 군집 - 생태계") != nil)   // 기호는 무시
        #expect(TextMatch.find("잎·꽃의 털", in: "툰드라의 털송이풀은 잎•꽃의 털로 체온") != nil)
    }
    @Test func rejectsDifferentText() {
        #expect(TextMatch.find("사막여우", in: "북극여우(몸집 큼·귀 작음)") == nil)
        #expect(TextMatch.find("빛", in: "빚") == nil)   // 짧은 말은 정확히
    }
    @Test func prefersExactOverFuzzy() {
        let line = "약한 빚 그리고 약한 빛"
        let r = TextMatch.find("약한 빛", in: line)!
        #expect(line.distance(from: line.startIndex, to: r.lowerBound) > 3)
    }
}
