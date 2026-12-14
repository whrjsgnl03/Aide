import Foundation
import Testing
@testable import AideCore

@Suite struct ScreenshotAttachTests {
    let img = FileManager.default.temporaryDirectory.appendingPathComponent("aide-test-shot.jpg")

    @Test(.enabled(if: isMac)) func userTurnMentionsAttachedShot() {
        let s = PromptBuilder.userTurn(transcript: "이거 뭐야", frontApp: "Safari", windowTitle: nil, hasScreenshot: true)
        #expect(s.contains("화면 사진"))
        #expect(!PromptBuilder.userTurn(transcript: "x", frontApp: nil, windowTitle: nil).contains("화면 사진"))
    }
    @Test func claudeLineCarriesImageBlock() throws {
        try Data([0xFF, 0xD8, 0xFF, 0xD9]).write(to: img)
        let line = try ClaudeBackend.userLine(text: "질문", image: img)
        let obj = try JSONSerialization.jsonObject(with: Data(line.utf8)) as! [String: Any]
        let content = (obj["message"] as! [String: Any])["content"] as! [[String: Any]]
        #expect(content.first?["type"] as? String == "image")
        #expect(((content.first?["source"] as? [String: Any])?["media_type"]) as? String == "image/jpeg")
        #expect(content.last?["text"] as? String == "질문")
    }
    @Test func claudeLineWithoutImage() throws {
        let line = try ClaudeBackend.userLine(text: "질문", image: nil)
        #expect(!line.contains("\"image\""))
    }
    @Test func codexTurnInputHasLocalImage() {
        let input = CodexBackend.turnInput(text: "질문", image: img)
        #expect(input.count == 2)
        #expect(input[1]["type"] as? String == "localImage")
        #expect(input[1]["path"] as? String == img.path)
    }
    @Test func agyTurnMentionsPath() {
        #expect(AgyBackend.withImage("질문", image: img).contains(img.path))
        #expect(AgyBackend.withImage("질문", image: nil) == "질문")
    }
}

@MainActor @Suite struct ScreenshotSessionTests {
    @Test(.enabled(if: isMac)) func screenshotPassedToBackend() {
        let h = Harness(); h.c.warmUp()
        let url = URL(fileURLWithPath: "/tmp/x.jpg")
        h.c.listeningStarted()
        h.c.finalTranscript("이거 뭐야", frontApp: nil, windowTitle: nil, screenshot: url)
        #expect(h.b.images.first == .some(url))
        #expect(h.b.sent.first?.contains("화면 사진") == true)
    }
}

@Suite struct AckTests {
    @Test func phrasesRotate() {
        #expect(Ack.phrases.count >= 3)
        #expect(Ack.phrase(0) != Ack.phrase(1))
        #expect(Ack.phrase(Ack.phrases.count) == Ack.phrase(0))
    }
    @Test func timingShortened() {
        #expect(Ack.releaseTail <= 0.3)
        #expect(Ack.finalWait <= 0.8)
    }
}
