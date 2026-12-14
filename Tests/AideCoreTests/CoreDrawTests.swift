import Foundation
import Testing
@testable import AideCore

/// 윈도우·리눅스판 그리기: aide-core 가 <draw> 를 꺼내 도형으로 보내고, find 는 화면 글자(OCR)로 자리를 잡는다
@MainActor @Suite struct CoreDrawTests {
    @MainActor final class Rig {
        var backends: [FakeBackend] = []
        var out: [String] = []
        var ocrCalls = 0
        var lines: [ScreenTextLine]? = []
        lazy var server = CoreServer(makeBackend: { [unowned self] in let b = FakeBackend(); self.backends.append(b); return b },
                                     store: ConversationStore(), save: { _ in }, saveSession: { _ in },
                                     output: { [unowned self] in self.out.append($0) },
                                     files: CoreAutomationTests.Rig().files,
                                     readScreen: { [unowned self] done in self.ocrCalls += 1; done(self.lines) })
        var b: FakeBackend { backends.last! }
        func draws() -> [[String: Any]] {
            out.compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }.filter { $0["t"] as? String == "draw" }
        }
        func answer(_ s: String) {
            server.handle(line: #"{"t":"ask","id":"q","text":"그려 줘"}"#)
            b.emit(.messageStarted); b.emit(.textDelta(s)); b.emit(.turnFinished)
        }
    }
    static func word(_ t: String, _ x: Double, _ y: Double, _ w: Double, _ h: Double = 20) -> ScreenTextWord { .init(text: t, rect: DRect(x, y, w, h)) }

    @Test func boardFlowIsSentAsShapes() throws {
        let r = Rig()
        r.answer(#"<draw>{"target":"board","clear":true,"shapes":[{"type":"flow","steps":["입력","처리"]}]}</draw>됐어요."#)
        let d = try #require(r.draws().first)
        #expect(d["target"] as? String == "board")
        #expect(d["clear"] as? Bool == true)
        let types = (d["shapes"] as? [[String: Any]] ?? []).compactMap { $0["type"] as? String }
        #expect(types.contains("box") && types.contains("arrow") && types.contains("text"))
        #expect(r.ocrCalls == 0)
    }

    @Test func findUsesScreenTextWordBox() throws {
        let r = Rig()
        r.lines = [ScreenTextLine(words: [Self.word("파일", 10, 5, 30), Self.word("편집", 50, 5, 30), Self.word("보기", 90, 5, 30)])]
        r.answer(#"<draw>{"target":"screen","shapes":[{"type":"box","find":"편집","color":"red"}]}</draw>여기요."#)
        let shapes = r.draws().flatMap { $0["shapes"] as? [[String: Any]] ?? [] }
        let box = try #require(shapes.first { $0["type"] as? String == "box" })
        let rect = box["rect"] as? [Double] ?? []
        #expect(rect == [44, 0, 42, 30])   // 편집(50,5,30,20) 둘레 6·5
        #expect(box["color"] as? String == "red")
    }

    @Test func missingTextFallsBackToHintAndScanIsReused() throws {
        let r = Rig()
        r.lines = [ScreenTextLine(words: [Self.word("다른", 0, 0, 20)])]
        r.answer(#"<draw>{"target":"screen","shapes":[{"type":"circle","find":"없는 글자","center":[300,200]},{"type":"circle","find":"또 없음"}]}</draw>"#)
        let shapes = r.draws().flatMap { $0["shapes"] as? [[String: Any]] ?? [] }
        #expect(shapes.count == 1)   // 힌트 있는 것만
        #expect((shapes.first?["center"] as? [Double]) == [300, 200])
        #expect(r.ocrCalls == 1)     // 한 답 안에서는 한 번만 읽는다
    }

    @Test func sameTextPrefersHint() {
        let lines = [ScreenTextLine(words: [Self.word("저장", 10, 10, 30)]), ScreenTextLine(words: [Self.word("저장", 400, 300, 30)])]
        #expect(ScreenText.find("저장", hint: Pt(390, 290), in: lines) == DRect(400, 300, 30, 20))
        #expect(ScreenText.find("저장", hint: nil, in: lines) == DRect(10, 10, 30, 20))
        #expect(ScreenText.find("파일 편집", hint: nil, in: [ScreenTextLine(words: [Self.word("파일", 0, 0, 20), Self.word("편집", 30, 0, 20)])]) == DRect(0, 0, 50, 20))
    }

    @Test func decodesHelperOutput() throws {
        let json = #"{"lines":[{"words":[{"t":"Save","x":1,"y":2,"w":30,"h":12}]}]}"#
        let lines = try #require(ScreenText.decode(json))
        #expect(lines.first?.text == "Save")
        #expect(lines.first?.words.first?.rect == DRect(1, 2, 30, 12))
    }

    @Test func windowsPromptTeachesDrawingInPixels() {
        for lang in [AppLanguage.ko, .en] {
            let p = PromptBuilder.systemPrompt(lang: lang, windows: true)
            #expect(p.contains("<draw>"))
            #expect(!p.contains("aide-mac") && !p.contains("Apple menu") && !p.contains("애플"))
            #expect(p.contains("win_click"))
        }
    }
}
