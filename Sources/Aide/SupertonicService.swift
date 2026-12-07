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

enum WAV {
    /// 앞뒤 빈 소리 자르기 — Supertonic 은 문장마다 앞 0.58초·뒤 0.55초 무음이 붙어 문장 사이가 1초 넘게 끊겼다.
    /// 앞은 30ms, 뒤는 문장 사이 자연스러운 숨 정도(180ms)만 남긴다.
    static func trimSilence(_ s: [Float], sampleRate: Int, threshold: Float = 0.01,
                            keepLead: Double = 0.03, keepTrail: Double = 0.18) -> [Float] {
        guard let first = s.firstIndex(where: { abs($0) > threshold }),
              let last = s.lastIndex(where: { abs($0) > threshold }) else { return s }
        let a = max(0, first - Int(keepLead * Double(sampleRate)))
        let b = min(s.count, last + 1 + Int(keepTrail * Double(sampleRate)))
        return Array(s[a..<b])
    }

    /// 16bit 모노 PCM wav
    static func write(_ samples: [Float], sampleRate: Int, to url: URL) throws {
        var d = Data()
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        let size = UInt32(samples.count * 2)
        d.append(contentsOf: Array("RIFF".utf8)); u32(36 + size); d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8)); u32(16); u16(1); u16(1)
        u32(UInt32(sampleRate)); u32(UInt32(sampleRate * 2)); u16(2); u16(16)
        d.append(contentsOf: Array("data".utf8)); u32(size)
        let pcm = samples.map { Int16(max(-1, min(1, $0)) * 32767).littleEndian }
        pcm.withUnsafeBytes { d.append(contentsOf: $0) }
        try d.write(to: url)
    }
}

// MARK: - 엔진 (Supertonic 공식 Swift 예제의 추론 흐름을 C API 로 옮김)

struct OrtError: Error, CustomStringConvertible { let description: String }

/// ONNX Runtime C API 를 앱 안 dylib 에서 실행 중에 불러온다 (링크 의존 없음)
final class OrtRuntime {
    let api: OrtApi
    private let handle: UnsafeMutableRawPointer

    init(library: URL) throws {
        guard let h = dlopen(library.path, RTLD_NOW | RTLD_LOCAL) else {
            throw OrtError(description: "dlopen 실패: " + String(cString: dlerror()))
        }
        handle = h
        typealias GetBase = @convention(c) () -> UnsafePointer<OrtApiBase>?
        guard let sym = dlsym(h, "OrtGetApiBase"),
              let base = unsafeBitCast(sym, to: GetBase.self)(),
              let apiPtr = base.pointee.GetApi(UInt32(ORT_API_VERSION)) else {
            throw OrtError(description: "ONNX Runtime API \(ORT_API_VERSION) 를 못 얻었어요")
        }
        api = apiPtr.pointee
    }

    func check(_ status: OpaquePointer?) throws {
        guard let status else { return }
        let msg = api.GetErrorMessage(status).map { String(cString: $0) } ?? "알 수 없는 오류"
        api.ReleaseStatus(status)
        throw OrtError(description: msg)
    }
}

final class OrtTensor {
    let value: OpaquePointer
    private let rt: OrtRuntime
    init(_ value: OpaquePointer, _ rt: OrtRuntime) { self.value = value; self.rt = rt }
    deinit { rt.api.ReleaseValue(value) }

    func floats() throws -> [Float] {
        var info: OpaquePointer?
        try rt.check(rt.api.GetTensorTypeAndShape(value, &info))
        defer { rt.api.ReleaseTensorTypeAndShapeInfo(info) }
        var count = 0
        try rt.check(rt.api.GetTensorShapeElementCount(info, &count))
        var raw: UnsafeMutableRawPointer?
        try rt.check(rt.api.GetTensorMutableData(value, &raw))
        guard let raw else { return [] }
        return Array(UnsafeBufferPointer(start: raw.assumingMemoryBound(to: Float.self), count: count))
    }
}

final class OrtModel {
    private let rt: OrtRuntime
    private let session: OpaquePointer

    init(_ rt: OrtRuntime, env: OpaquePointer, path: URL, options: OpaquePointer) throws {
        self.rt = rt
        var s: OpaquePointer?
        try rt.check(rt.api.CreateSession(env, path.path, options, &s))
        guard let s else { throw OrtError(description: "세션 없음: \(path.lastPathComponent)") }
        session = s
    }
    deinit { rt.api.ReleaseSession(session) }

    func run(_ inputs: [(String, OrtTensor)], output: String) throws -> OrtTensor {
        let names = inputs.map { strdup($0.0) }
        defer { names.forEach { free($0) } }
        let outName = strdup(output)
        defer { free(outName) }
        var namePtrs = names.map { UnsafePointer<CChar>($0) }
        var values: [OpaquePointer?] = inputs.map { $0.1.value }
        var outNames: [UnsafePointer<CChar>?] = [UnsafePointer(outName)]
        var out: OpaquePointer?
        try rt.check(rt.api.Run(session, nil, &namePtrs, &values, inputs.count, &outNames, 1, &out))
        guard let out else { throw OrtError(description: "출력 없음: \(output)") }
        return OrtTensor(out, rt)
    }
}

final class SupertonicEngine {
    private struct Config: Decodable {
        struct AE: Decodable { let sample_rate: Int; let base_chunk_size: Int }
        struct TTL: Decodable { let chunk_compress_factor: Int; let latent_dim: Int }
        let ae: AE; let ttl: TTL
    }
    private struct StyleFile: Decodable {
        struct Part: Decodable { let data: [[[Float]]]; let dims: [Int] }
        let style_ttl: Part; let style_dp: Part
    }
    private struct Style { let ttl: [Float]; let ttlDims: [Int]; let dp: [Float]; let dpDims: [Int] }

    private let rt: OrtRuntime
    private let env: OpaquePointer
    private let allocator: UnsafeMutablePointer<OrtAllocator>
    private let dp, textEnc, vectorEst, vocoder: OrtModel
    private let indexer: [Int64]
    private let cfg: Config
    private let modelDir: URL
    private var styles: [String: Style] = [:]
    var sampleRate: Int { cfg.ae.sample_rate }

    init(library: URL, modelDir: URL) throws {
        rt = try OrtRuntime(library: library)
        self.modelDir = modelDir
        let onnx = modelDir.appendingPathComponent("onnx")
        cfg = try JSONDecoder().decode(Config.self, from: Data(contentsOf: onnx.appendingPathComponent("tts.json")))
        indexer = try JSONDecoder().decode([Int64].self, from: Data(contentsOf: onnx.appendingPathComponent("unicode_indexer.json")))

        var e: OpaquePointer?
        try rt.check(rt.api.CreateEnv(ORT_LOGGING_LEVEL_WARNING, "aide", &e))
        guard let e else { throw OrtError(description: "환경 없음") }
        env = e
        var alloc: UnsafeMutablePointer<OrtAllocator>?
        try rt.check(rt.api.GetAllocatorWithDefaultOptions(&alloc))
        guard let alloc else { throw OrtError(description: "할당자 없음") }
        allocator = alloc

        var opts: OpaquePointer?
        try rt.check(rt.api.CreateSessionOptions(&opts))
        guard let opts else { throw OrtError(description: "옵션 없음") }
        let runtime = rt
        defer { runtime.api.ReleaseSessionOptions(opts) }
        try runtime.check(runtime.api.SetSessionGraphOptimizationLevel(opts, ORT_ENABLE_ALL))
        let threads = max(1, min(4, ProcessInfo.processInfo.activeProcessorCount / 2))
        try runtime.check(runtime.api.SetIntraOpNumThreads(opts, Int32(threads)))

        dp = try OrtModel(runtime, env: e, path: onnx.appendingPathComponent("duration_predictor.onnx"), options: opts)
        textEnc = try OrtModel(runtime, env: e, path: onnx.appendingPathComponent("text_encoder.onnx"), options: opts)
        vectorEst = try OrtModel(runtime, env: e, path: onnx.appendingPathComponent("vector_estimator.onnx"), options: opts)
        vocoder = try OrtModel(runtime, env: e, path: onnx.appendingPathComponent("vocoder.onnx"), options: opts)
    }

    // env 는 일부러 놓지 않는다: 엔진은 앱이 끝날 때까지 하나만 쓴다 (세션보다 먼저 놓으면 위험)

    /// 글 → 소리(Float, -1…1). 긴 글은 나눠 만들고 사이에 0.3초 쉼.
    func synthesize(_ text: String, voice: String, lang: String = "ko",
                    steps: Int = LocalTTS.defaultSteps, speed: Float = LocalTTS.defaultSpeed) throws -> [Float] {
        let style = try loadStyle(voice)
        var wav: [Float] = []
        for (i, chunk) in SupertonicText.chunks(text, maxLength: (lang == "ko" || lang == "ja") ? 120 : 300).enumerated() {
            if i > 0 { wav += [Float](repeating: 0, count: Int(0.3 * Float(sampleRate))) }
            wav += try infer(chunk, lang: lang, style: style, steps: steps, speed: speed)
        }
        return wav
    }

    private func infer(_ text: String, lang: String, style: Style, steps: Int, speed: Float) throws -> [Float] {
        let processed = try SupertonicText.preprocess(text, lang: lang)
        let ids: [Int64] = processed.unicodeScalars.map { u in
            let v = Int(u.value); return v < indexer.count ? indexer[v] : -1
        }
        let n = ids.count
        let textIds = try tensor(ids, [1, n])
        let textMask = try tensor([Float](repeating: 1, count: n), [1, 1, n])
        let styleTTL = try tensor(style.ttl, style.ttlDims)
        let styleDP = try tensor(style.dp, style.dpDims)

        let dur = try dp.run([("text_ids", textIds), ("style_dp", styleDP), ("text_mask", textMask)], output: "duration").floats()
        let duration = (dur.first ?? 0) / speed
        let textEmb = try textEnc.run([("text_ids", textIds), ("style_ttl", styleTTL), ("text_mask", textMask)], output: "text_emb")

        // 처음 잡음 (가우스)
        let wavLen = Int(duration * Float(sampleRate))
        let chunk = cfg.ae.base_chunk_size * cfg.ttl.chunk_compress_factor
        let latentLen = max(1, (wavLen + chunk - 1) / chunk)
        let latentDim = cfg.ttl.latent_dim * cfg.ttl.chunk_compress_factor
        var xt = (0..<(latentDim * latentLen)).map { _ -> Float in
            let u1 = Float.random(in: 0.0001...1), u2 = Float.random(in: 0...1)
            return (-2 * log(u1)).squareRoot() * cos(2 * .pi * u2)
        }
        let latentMask = try tensor([Float](repeating: 1, count: latentLen), [1, 1, latentLen])
        let total = try tensor([Float(steps)], [1])

        for step in 0..<steps {
            let out = try vectorEst.run([
                ("noisy_latent", try tensor(xt, [1, latentDim, latentLen])),
                ("text_emb", textEmb), ("style_ttl", styleTTL), ("latent_mask", latentMask),
                ("text_mask", textMask), ("current_step", try tensor([Float(step)], [1])), ("total_step", total),
            ], output: "denoised_latent")
            xt = try out.floats()
        }
        let wav = try vocoder.run([("latent", try tensor(xt, [1, latentDim, latentLen]))], output: "wav_tts").floats()
        return Array(wav.prefix(wavLen))
    }

    private func loadStyle(_ voice: String) throws -> Style {
        if let s = styles[voice] { return s }
        let name = LocalTTS.voices.contains(voice) ? voice : "F1"
        let f = try JSONDecoder().decode(StyleFile.self, from: Data(contentsOf: modelDir.appendingPathComponent("voice_styles/\(name).json")))
        let s = Style(ttl: f.style_ttl.data.flatMap { $0.flatMap { $0 } }, ttlDims: f.style_ttl.dims,
                      dp: f.style_dp.data.flatMap { $0.flatMap { $0 } }, dpDims: f.style_dp.dims)
        styles[voice] = s
        return s
    }

    private func tensor<T>(_ data: [T], _ shape: [Int]) throws -> OrtTensor {
        let type: ONNXTensorElementDataType = T.self == Int64.self ? ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64 : ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT
        let dims = shape.map { Int64($0) }
        var v: OpaquePointer?
        try rt.check(rt.api.CreateTensorAsOrtValue(allocator, dims, dims.count, type, &v))
        guard let v else { throw OrtError(description: "텐서 없음") }
        let t = OrtTensor(v, rt)
        var raw: UnsafeMutableRawPointer?
        try rt.check(rt.api.GetTensorMutableData(v, &raw))
        data.withUnsafeBytes { src in raw?.copyMemory(from: src.baseAddress!, byteCount: src.count) }
        return t
    }
}
