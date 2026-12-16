import Foundation
import Testing
@testable import AideCore

/// 윈도우·리눅스판 내장 목소리(Supertonic): 창이 {"t":"tts"} 로 문장을 보내면 aide-core 가 wav 파일을 만들어 알려 준다
@MainActor @Suite struct CoreLocalVoiceTests {
    typealias Rig = CoreAutomationTests.Rig

    @Test func ttsLineReturnsWavFile() {
        let r = Rig()
        var asked: [(String, String, String)] = []
        r.server.localVoice = { text, voice, lang, done in asked.append((text, voice, lang)); done(.success("/tmp/a.wav")) }
        r.server.handle(line: #"{"t":"tts","id":"7","text":"안녕하세요.","voice":"M2","lang":"ko"}"#)
        #expect(asked.count == 1 && asked[0] == ("안녕하세요.", "M2", "ko"))
        let m = r.of("tts")
        #expect(m.count == 1)
        #expect(m.first?["id"] as? String == "7")
        #expect(m.first?["file"] as? String == "/tmp/a.wav")
    }

    @Test func ttsFailureIsReported() {
        let r = Rig()
        r.server.localVoice = { _, _, _, done in done(.failure(OrtError(description: "모델 없음"))) }
        r.server.handle(line: #"{"t":"tts","id":"8","text":"hi","voice":"F1","lang":"en"}"#)
        #expect(r.of("tts").first?["error"] as? String == "모델 없음")
        #expect(r.of("tts").first?["file"] == nil)
    }

    @Test func ttsWithoutEngineSaysSo() {
        let r = Rig()
        r.server.handle(line: #"{"t":"tts","id":"9","text":"hi"}"#)
        #expect((r.of("tts").first?["error"] as? String)?.isEmpty == false)
    }

    /// 맥에서 엔진·모델을 받아 둔 경우에만: 진짜로 한 문장을 만들어 본다 (CI 에선 건너뜀)
    @Test func realEngineSpeaksWhenModelIsPresent() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let vendor = root.appendingPathComponent("build.noindex/vendor")
        #if os(macOS)
        let lib = vendor.appendingPathComponent("libonnxruntime.dylib")
        #else
        let lib = vendor.appendingPathComponent("none")
        #endif
        let model = vendor.appendingPathComponent("Supertonic")
        guard FileManager.default.fileExists(atPath: lib.path),
              FileManager.default.fileExists(atPath: model.appendingPathComponent("onnx/vocoder.onnx").path) else { return }
        let e = try SupertonicEngine(library: lib, modelDir: model)
        let wav = try e.synthesize("안녕하세요.", voice: "F1", lang: "ko", steps: 2)
        #expect(wav.count > e.sampleRate / 4)
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("aide-tts-test-\(UUID().uuidString).wav")
        try WAV.write(wav, sampleRate: e.sampleRate, to: out)
        #expect(((try? FileManager.default.attributesOfItem(atPath: out.path)[.size] as? Int) ?? 0) > 44)
        try? FileManager.default.removeItem(at: out)
    }
}
