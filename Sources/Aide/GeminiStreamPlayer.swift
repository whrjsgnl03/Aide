import AVFoundation
import AideCore

/// Gemini TTS 스트리밍 재생. 문장마다 바로 요청을 보내고(동시에), 들어온 순서대로 이어서 재생한다.
/// 앞 문장은 조각이 오는 대로 바로 소리를 낸다.
final class GeminiStreamPlayer {
    /// 맨 앞 문장이 소리 하나 없이 실패하면 호출 → 맥 목소리로 읽고 끝나면 fallbackFinished()
    var onFallback: ((String) -> Void)?

    private final class Item {
        let text: String
        var chunks: [Data] = []
        var scheduled = 0
        var finished = false
        var failed = false
        var carry = Data()
        var task: Task<Void, Never>?
        init(text: String) { self.text = text }
    }

    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: GeminiTTS.sampleRate, channels: 1)!
    private var items: [Item] = []
    private var pending = 0
    private var gen = 0
    private var waitingFallback = false
    /// 지금 나가는 소리 크기 0…1
    private(set) var level: CGFloat = 0
    private let session: URLSession

    init(session: URLSession) {
        self.session = session
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        // 나가는 소리 크기 (로고가 실제 목소리에 맞춰 출렁이게)
        engine.mainMixerNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self] buf, _ in
            guard let ch = buf.floatChannelData?[0] else { return }
            let n = Int(buf.frameLength); var sum: Float = 0
            for i in stride(from: 0, to: n, by: 2) { sum += ch[i] * ch[i] }
            let rms = sqrt(sum / Float(max(1, n / 2)))
            DispatchQueue.main.async { self?.level = self.map { $0.level * 0.5 + CGFloat(min(1, rms * 6)) * 0.5 } ?? 0 }
        }
    }

    func enqueue(_ text: String, voice: String, key: String) {
        let item = Item(text: text)
        items.append(item)
        let g = gen
        let req = GeminiTTS.request(text: text, voice: voice, key: key)
        let started = Date()
        item.task = Task { [weak self, session] in
            do {
                let (bytes, resp) = try await session.bytes(for: req)
                guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
                    throw NSError(domain: "Gemini", code: (resp as? HTTPURLResponse)?.statusCode ?? -1)
                }
                var first = true
                for try await line in bytes.lines {
                    if let msg = GeminiTTS.error(fromSSELine: line) { throw NSError(domain: "Gemini", code: 0, userInfo: [NSLocalizedDescriptionKey: msg]) }
                    guard let audio = GeminiTTS.audio(fromSSELine: line) else { continue }
                    if first { first = false; NSLog("Aide: Gemini 첫 소리 조각 (%.2fs)", Date().timeIntervalSince(started)) }
                    await MainActor.run { self?.append(audio, to: item, gen: g) }
                }
                await MainActor.run { item.finished = true; self?.pump(g) }
            } catch {
                if Task.isCancelled { return }
                NSLog("Aide: Gemini 음성 실패 (\(error.localizedDescription)) → 맥 목소리")
                await MainActor.run { item.failed = true; self?.pump(g) }
            }
        }
    }

    /// 받는 중이거나 재생 중인 문장이 남아 있음
    var isActive: Bool { !items.isEmpty || pending > 0 || waitingFallback }

    /// 이미 받아 둔 소리(짧은 대답 캐시)를 차례에 넣는다
    func enqueueReady(pcm: Data, text: String) {
        let item = Item(text: text)
        item.chunks = [pcm]
        item.finished = true
        items.append(item)
        pump(gen)
    }

    /// 한 문장의 소리를 통째로 받는다 (짧은 대답 미리 만들기용)
    func fetchAll(_ text: String, voice: String, key: String) async -> Data? {
        do {
            let (bytes, resp) = try await session.bytes(for: GeminiTTS.request(text: text, voice: voice, key: key))
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            var pcm = Data(), carry = Data()
            for try await line in bytes.lines {
                if let a = GeminiTTS.audio(fromSSELine: line) { pcm += GeminiTTS.takeWholeSamples(a, carry: &carry) }
            }
            return pcm.isEmpty ? nil : pcm
        } catch { return nil }
    }

    func fallbackFinished() {
        waitingFallback = false
        pump(gen)
    }

    func stop() {
        gen += 1
        items.forEach { $0.task?.cancel() }
        items.removeAll()
        pending = 0
        waitingFallback = false
        node.stop()
    }

    // MARK: - 내부

    private func append(_ data: Data, to item: Item, gen g: Int) {
        guard g == gen else { return }
        let whole = GeminiTTS.takeWholeSamples(data, carry: &item.carry)
        if !whole.isEmpty { item.chunks.append(whole) }
        pump(g)
    }

    private func pump(_ g: Int) {
        guard g == gen, !waitingFallback, let head = items.first else { return }

        if head.failed && head.scheduled == 0 && pending == 0 {
            items.removeFirst()
            waitingFallback = true
            onFallback?(head.text)
            return
        }

        while head.scheduled < head.chunks.count {
            let samples = GeminiTTS.floatSamples(head.chunks[head.scheduled])
            head.scheduled += 1
            guard !samples.isEmpty,
                  let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else { continue }
            buf.frameLength = AVAudioFrameCount(samples.count)
            samples.withUnsafeBufferPointer { src in buf.floatChannelData![0].update(from: src.baseAddress!, count: samples.count) }
            pending += 1
            node.scheduleBuffer(buf) { [weak self] in
                DispatchQueue.main.async {
                    guard let self, g == self.gen else { return }
                    self.pending -= 1
                    self.pump(g)
                }
            }
            if !engine.isRunning { engine.prepare(); try? engine.start() }
            if !node.isPlaying { node.play() }
        }

        if (head.finished || head.failed) && head.scheduled == head.chunks.count && pending == 0 {
            items.removeFirst()
            pump(g)
        }
    }
}
