import AVFoundation
import Speech
import AideCore

/// 개발용: 소리 파일을 마이크처럼 실제 속도로 받아쓰기에 넣어 본다 (쉬었다 말할 때 앞말이 남는지)
/// open -n -g Aide.app --args --stt-test in.wav out.txt
enum SpeechFileTest {
    static func run(_ args: [String]) -> Never {
        guard let i = args.firstIndex(of: "--stt-test"), args.count > i + 2,
              let file = try? AVAudioFile(forReading: URL(fileURLWithPath: args[i + 1])) else { print("사용법: --stt-test in.wav out.txt"); exit(2) }
        let out = URL(fileURLWithPath: args[i + 2])
        var log = "", joiner = TranscriptJoiner()
        func finish(_ s: String) -> Never { try? (log + s + "\n").write(to: out, atomically: true, encoding: .utf8); exit(0) }
        guard SFSpeechRecognizer.authorizationStatus() == .authorized,
              let r = SFSpeechRecognizer(locale: Locale(identifier: "ko-KR")), r.isAvailable else { finish("권한 없음") }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        if r.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true }
        let task = r.recognitionTask(with: req) { res, err in
            if let res {
                let t = res.bestTranscription.formattedString, end = res.speechRecognitionMetadata != nil
                log += "\(end ? "끝" : "  ") [\(t)] → \(joiner.feed(t, segmentEnded: end))\n"
                if res.isFinal { finish("최종: \(joiner.text)") }
            }
            if let err { finish("오류 \(err.localizedDescription) · 최종: \(joiner.text)") }
        }
        let n: AVAudioFrameCount = 4096
        Timer.scheduledTimer(withTimeInterval: Double(n) / file.processingFormat.sampleRate, repeats: true) { t in
            guard let b = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: n),
                  (try? file.read(into: b, frameCount: n)) != nil, b.frameLength > 0 else { t.invalidate(); req.endAudio(); return }
            req.append(b)
        }
        withExtendedLifetime(task) { RunLoop.main.run() }
        exit(0)
    }
}
