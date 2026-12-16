import Foundation
import AideCore
import COnnxRuntime

/// 내장 로컬 음성 (Supertonic 3). 앱 안의 모델을 ONNX Runtime 으로 직접 돌린다 — 파이썬·설치 불필요.
/// 무거운 계산은 전용 큐에서, 결과 콜백은 메인 스레드.
final class SupertonicService {
    private let queue = DispatchQueue(label: "aide.supertonic", qos: .userInitiated)
    private var engine: SupertonicEngine?          // queue 안에서만 만진다
    private var loadFailed = false                 // queue 안에서만 만진다
    private var generation = 0                     // 메인: cancelAll 때마다 올라감
    private let tmpDir: URL = {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("aide-tts", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    /// 문장 하나 → wav 파일 (실패하면 nil). 콜백은 메인 스레드.
    func synthesize(_ text: String, voice: String, completion: @escaping (URL?) -> Void) {
        guard LocalTTS.isInstalled else { completion(nil); return }
        let gen = generation
        let lang = AppLanguage.current.ttsLang
        let out = tmpDir.appendingPathComponent(UUID().uuidString + ".wav")
        queue.async { [weak self] in
            guard let self else { return }
            var url: URL?
            if self.isCurrent(gen), let e = self.loadedEngine() {
                let t = Date()
                do {
                    let wav = WAV.trimSilence(try e.synthesize(text, voice: voice, lang: lang), sampleRate: e.sampleRate)
                    try WAV.write(wav, sampleRate: e.sampleRate, to: out)
                    url = out
                    AideLog.write(String(format: "로컬 음성 %.0fms · %@", Date().timeIntervalSince(t) * 1000, String(text.prefix(20))))
                } catch {
                    NSLog("Aide: 로컬 음성 실패 \(error)")
                }
            }
            DispatchQueue.main.async {
                guard gen == self.generation else { if let url { try? FileManager.default.removeItem(at: url) }; completion(nil); return }
                completion(url)
            }
        }
    }

    /// 모델을 미리 불러 두고 한 번 돌려 본다 (첫 문장 지연 제거)
    func warm() {
        guard LocalTTS.isInstalled else { return }
        let voice: String
        if case .local(let v)? = SystemSpeaker.savedChoice { voice = v } else { voice = "F1" }
        queue.async { [weak self] in
            guard let e = self?.loadedEngine() else { return }
            _ = try? e.synthesize(L("준비됐어요.", "Ready."), voice: voice, lang: AppLanguage.current.ttsLang)
        }
    }

    /// 진행 중인 요청 결과는 버린다 (멈춤/새 답)
    func cancelAll() { generation += 1 }

    func stop() { cancelAll() }

    private func isCurrent(_ gen: Int) -> Bool { DispatchQueue.main.sync { gen == generation } }

    private func loadedEngine() -> SupertonicEngine? {
        if let engine { return engine }
        if loadFailed { return nil }
        guard let lib = LocalTTS.libraryURL, let dir = LocalTTS.modelDir else { loadFailed = true; return nil }
        let t = Date()
        do {
            engine = try SupertonicEngine(library: lib, modelDir: dir)
            AideLog.write(String(format: "로컬 음성 엔진 준비 %.1fs", Date().timeIntervalSince(t)))
        } catch {
            loadFailed = true
            NSLog("Aide: 로컬 음성 엔진을 불러오지 못했어요 \(error)")
        }
        return engine
    }
}

/// 개발 확인용: Aide --tts-test "글" 출력.wav [목소리]  (앱 번들 안의 실행 파일로 돌려야 한다)
enum SupertonicSelfTest {
    static func run(_ args: [String]) -> Never {
        guard let i = args.firstIndex(of: "--tts-test"), args.count > i + 2 else {
            print("사용법: Aide --tts-test \"글\" out.wav [F1] [ko|en]"); exit(2)
        }
        let text = args[i + 1], out = URL(fileURLWithPath: args[i + 2])
        let voice = args.count > i + 3 ? args[i + 3] : "F1"
        let lang = args.count > i + 4 ? args[i + 4] : AppLanguage.current.ttsLang
        guard LocalTTS.isInstalled, let lib = LocalTTS.libraryURL, let dir = LocalTTS.modelDir else {
            print("앱에 로컬 음성이 없어요"); exit(1)
        }
        do {
            var t = Date()
            let e = try SupertonicEngine(library: lib, modelDir: dir)
            print(String(format: "엔진 준비 %.2fs", Date().timeIntervalSince(t)))
            for round in 1...3 {
                t = Date()
                let wav = try e.synthesize(text, voice: voice, lang: lang)
                let ms = Date().timeIntervalSince(t) * 1000
                print(String(format: "%d회차 %.0fms → 소리 %.2fs", round, ms, Double(wav.count) / Double(e.sampleRate)))
                if round == 3 { try WAV.write(WAV.trimSilence(wav, sampleRate: e.sampleRate), sampleRate: e.sampleRate, to: out) }
            }
            exit(0)
        } catch { print("실패: \(error)"); exit(1) }
    }
}

