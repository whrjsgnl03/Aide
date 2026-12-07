import AppKit
import AideCore
import Vision

/// 그림의 "find" — 화면에 보이는 글자를 찾아 그 자리에 그린다.
/// AI 가 화면 사진을 보고 좌표를 눈대중하면 옆으로 밀리기 일쑤라(특히 AGY), 위치는 Aide 가 직접 찾는다.
/// 맨 앞 보통 창(Aide 자신 제외)을 cua-driver 로 찍고(우리 그림은 안 찍힘) macOS 글자 인식(Vision)으로 글자 상자를 얻는다.
@MainActor
final class TextAnchor {
    struct Line { let text: String; let candidate: VNRecognizedText; let box: CGRect }
    private struct Scan { let date: Date; let frame: CGRect; let lines: [Line] }
    private var scan: Scan?
    private var waiting: [([AnchoredShape], ([DrawShape]) -> Void)] = []
    private var scanning = false
    private var generation = 0

    /// 글자 인식 모델은 처음 한 번 불러오는 데 10초 넘게 걸린다 → 앱 켤 때 미리
    nonisolated static func warmUp() {
        DispatchQueue.global(qos: .utility).async {
            let ctx = CGContext(data: nil, width: 64, height: 32, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            if let img = ctx?.makeImage() { _ = recognize(img) }
        }
    }

    func cancel() { generation += 1; scan = nil; waiting.removeAll(); scanning = false }

    func resolve(_ shapes: [AnchoredShape], completion: @escaping ([DrawShape]) -> Void) {
        // 한 답 안의 도형들은 같은 화면 읽기를 함께 쓴다 (4초)
        if let s = scan, Date().timeIntervalSince(s.date) < 4 { completion(place(shapes, s)); return }
        waiting.append((shapes, completion))
        guard !scanning else { return }
        scanning = true
        let gen = generation
        let t0 = Date()
        // 창 하나만 찍으면(특히 Chrome) 사진이 창 자리와 1:1 로 안 맞는다 → 주 화면 전체를 찍는다 (사진 = 화면 좌표 그대로)
        guard let cua = Connections.cuaDriverPath, let main = NSScreen.screens.first else {
            AideLog.write("draw: 글자 찾기 실패 — cua-driver 없음")
            finish(nil, gen); return
        }
        let win = Win(pid: 0, id: 0, frame: CGRect(origin: .zero, size: main.frame.size))
        let mine = Self.ownWindowRects(screen: win.frame)
        DispatchQueue.global(qos: .userInitiated).async {
            // cua-driver 가 다른 일(질문 화면 찍기) 중이면 가끔 실패 → 한 번 더
            let img = Self.capture(win: win, cua: cua) ?? { Thread.sleep(forTimeInterval: 0.3); return Self.capture(win: win, cua: cua) }()
            // Aide 자신의 창(대화 창·그림판) 안 글자는 빼다 — AI 답이 같은 말을 되풀이해서 엉뚱하게 붙는다
            var raw = img.map(Self.recognize) ?? []
            if raw.isEmpty {   // 그래도 비었으면 한 번 더 찍는다
                Thread.sleep(forTimeInterval: 0.2)
                raw = Self.capture(win: win, cua: cua).map(Self.recognize) ?? []
            }
            let lines = raw.filter { l in
                let c = CGPoint(x: l.box.midX * win.frame.width, y: (1 - l.box.midY) * win.frame.height)
                return !mine.contains { $0.contains(c) }
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                AideLog.write(String(format: "draw: 화면 글자 읽기 %.2fs · 줄 %d개", Date().timeIntervalSince(t0), lines.count))
                self.finish(lines.isEmpty ? nil : Scan(date: Date(), frame: win.frame, lines: lines), gen)
            }
        }
    }

    private func finish(_ s: Scan?, _ gen: Int) {
        scanning = false
        guard gen == generation else { return }
        scan = s
        let w = waiting; waiting.removeAll()
        for (shapes, done) in w {
            if let s { done(place(shapes, s)) }
            else { done(shapes.compactMap { a in a.hint.map { a.resolve(DRect($0.x - 40, $0.y - 10, 80, 20)) } }) }   // 못 읽으면 AI 가 준 대략 위치
        }
    }

    private func place(_ shapes: [AnchoredShape], _ s: Scan) -> [DrawShape] {
        let screenRight = NSScreen.screens.map { $0.frame.maxX }.max() ?? .infinity
        return shapes.compactMap { a in
            if let r = Self.find(a.find, hint: a.hint, in: s) {
                AideLog.write("draw: 찾음 \"\(a.find)\" → \(Int(r.x)),\(Int(r.y)) \(Int(r.w))×\(Int(r.h))")
                return a.resolve(r, screenWidth: screenRight)
            }
            AideLog.write("draw: 화면에서 못 찾음 \"\(a.find)\"")
            return a.hint.map { a.resolve(DRect($0.x - 40, $0.y - 10, 80, 20), screenWidth: screenRight) }
        }
    }

    // MARK: 찾기

    /// 글자 → 화면 좌표 상자. 같은 글자가 여럿이면 hint 에 가까운 것, 없으면 위에서부터 첫째.
    /// 한 줄을 넘는 긴 글은 앞부분(짧아지며)으로 다시 찾는다.
    nonisolated private static func find(_ query: String, hint: Pt?, in s: Scan) -> DRect? {
        let q = TextMatch.normalize(query)
        guard !q.isEmpty else { return nil }
        var lengths = [q.count]
        var n = q.count
        let floor = max(4, (q.count + 1) / 2)   // 절반보다 짧게 줄이면 엉뚱한 곳에 붙는다
        while n > floor { n = max(floor, n * 2 / 3); lengths.append(n) }
        for len in lengths {
            let part = String(q.prefix(len))
            var hits: [DRect] = []
            for line in s.lines {
                guard let r = TextMatch.find(part, in: line.text) else { continue }
                let b = subBox(line, r)   // 0…1, 왼쪽 아래 기준
                hits.append(DRect(s.frame.minX + b.minX * s.frame.width,
                                  s.frame.minY + (1 - b.maxY) * s.frame.height,
                                  b.width * s.frame.width, b.height * s.frame.height))
            }
            guard !hits.isEmpty else { continue }
            if let h = hint {
                return hits.min { dist($0, h) < dist($1, h) }
            }
            return hits.min { ($0.y, $0.x) < ($1.y, $1.x) }
        }
        return nil
    }

    /// 줄 안 일부 글자의 상자. Vision 이 가끔 엉뚱한 값(음수·줄 밖)을 주면 글자 위치 비율로 어림한다.
    nonisolated private static func subBox(_ line: Line, _ r: Range<String.Index>) -> CGRect {
        let L = line.box
        if let b = (try? line.candidate.boundingBox(for: r))?.boundingBox,
           b.width > 0, b.minX >= L.minX - 0.02, b.maxX <= L.maxX + 0.02, b.midY >= L.minY - 0.02, b.midY <= L.maxY + 0.02 {
            return b
        }
        let t = line.text
        let n = Double(max(1, t.count))
        let a = Double(t.distance(from: t.startIndex, to: r.lowerBound)) / n
        let z = Double(t.distance(from: t.startIndex, to: r.upperBound)) / n
        return CGRect(x: L.minX + a * L.width, y: L.minY, width: (z - a) * L.width, height: L.height)
    }

    nonisolated private static func dist(_ r: DRect, _ p: Pt) -> Double {
        let dx = r.x + r.w / 2 - p.x, dy = r.y + r.h / 2 - p.y
        return dx * dx + dy * dy
    }

    // MARK: 화면 읽기

    struct Win { let pid: Int32; let id: Int; let frame: CGRect }

    /// Aide 자신의 보이는 창(화면 전체를 덮는 투명 그림 막은 빼고)
    static func ownWindowRects(screen: CGRect) -> [CGRect] {
        let me = ProcessInfo.processInfo.processIdentifier
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { w in
            guard (w[kCGWindowOwnerPID as String] as? Int32) == me,
                  let b = w[kCGWindowBounds as String] as? [String: Any],
                  let r = CGRect(dictionaryRepresentation: b as CFDictionary),
                  r.width < screen.width * 0.95 || r.height < screen.height * 0.9 else { return nil }
            return r
        }
    }

    /// 맨 앞 보통 창 (Aide 자신·작은 창 제외). 좌표는 그림과 같은 화면 좌표(왼쪽 위 0,0)
    static func frontWindow() -> Win? {
        let me = ProcessInfo.processInfo.processIdentifier
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        for w in list {
            guard (w[kCGWindowLayer as String] as? Int) == 0,
                  let pid = w[kCGWindowOwnerPID as String] as? Int32, pid != me,
                  let id = w[kCGWindowNumber as String] as? Int,
                  let b = w[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: b as CFDictionary),
                  rect.width > 200, rect.height > 150,
                  (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.1 else { continue }
            return Win(pid: pid, id: id, frame: rect)
        }
        return nil
    }

    nonisolated static func capture(win: Win, cua: String) -> CGImage? {
        let dir = AideSettings.workspace.appendingPathComponent("screens")   // 질문 화면 사진과 같은 곳 (cua-driver 가 쓸 수 있는 곳)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let out = dir.appendingPathComponent("anchor-\(Int(Date().timeIntervalSince1970 * 1000)).png")
        defer { if ProcessInfo.processInfo.environment["AIDE_KEEP_ANCHOR"] == nil { try? FileManager.default.removeItem(at: out) } }
        let args = #"{"screenshot_out_file":"\#(out.path)","max_image_dimension":2400}"#
        let p = Process()
        p.executableURL = URL(fileURLWithPath: cua)
        p.arguments = ["call", "get_desktop_state", args]
        // 출력은 버린다 (Pipe 를 안 읽으면 꽉 차서 멈출 수 있다)
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { AideLog.write("draw: 화면 찍기 실행 실패 \(error)"); return nil }
        p.waitUntilExit()
        // 파일이 다 써질 때까지 (덜 써진 PNG 를 읽으면 글자가 하나도 안 나온다)
        var lastSize = -1
        for _ in 0..<15 {
            let size = (try? FileManager.default.attributesOfItem(atPath: out.path)[.size] as? Int) ?? -1
            if size > 0, size == lastSize,
               let s = CGImageSourceCreateWithURL(out as CFURL, nil), CGImageSourceGetStatus(s) == .statusComplete { break }
            lastSize = size
            Thread.sleep(forTimeInterval: 0.06)
        }
        guard let src = CGImageSourceCreateWithURL(out as CFURL, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else {   // 바로 풀어 둔다 — 늦게 풀면 아래 defer 가 파일을 먼저 지워 글자가 0개
            let exists = FileManager.default.fileExists(atPath: out.path)
            DispatchQueue.main.async { AideLog.write("draw: 화면 찍기 실패 (종료 \(p.terminationStatus), 파일 \(exists ? "있음" : "없음"))") }
            return nil
        }
        return img
    }

    nonisolated static func recognize(_ img: CGImage) -> [Line] {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.recognitionLanguages = ["ko-KR", "en-US"]
        req.usesLanguageCorrection = false
        do { try VNImageRequestHandler(cgImage: img).perform([req]) }
        catch { NSLog("Aide: 글자 인식 실패 \(error)"); DispatchQueue.main.async { AideLog.write("draw: 글자 인식 실패 \(error.localizedDescription) (\(img.width)×\(img.height))") } }
        return (req.results ?? []).compactMap { o in
            guard let c = o.topCandidates(1).first else { return nil }
            return Line(text: c.string, candidate: c, box: o.boundingBox)
        }
    }
}
