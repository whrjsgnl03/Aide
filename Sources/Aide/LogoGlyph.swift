import AppKit
import AideCore

/// 설치된 앱(Claude.app, Gemini.app, ChatGPT.app)의 실제 아이콘에서 로고 모양만 오려 낸다.
/// 바탕 네모를 빼고 로고만 남겨, 어두운 구슬 위에 띄워 움직이게 한다.
enum LogoGlyph {
    private static var cache: [Provider: NSImage] = [:]

    static func image(for p: Provider) -> NSImage? {
        if let c = cache[p] { return c }
        guard let app = appPath(p) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: app)
        guard let glyph = extract(icon, mode: mode(p)) else { return nil }
        cache[p] = glyph
        return glyph
    }

    private static func appPath(_ p: Provider) -> String? {
        let candidates: [String]
        switch p {
        case .claude: candidates = ["/Applications/Claude.app"]
        case .agy: candidates = ["/Applications/Gemini.app", "/Applications/Antigravity.app"]
        case .codex: candidates = ["/Applications/ChatGPT.app", "/Applications/Codex.app"]
        }
        return candidates.first { FileManager.default.fileExists(atPath: $0) }
    }

    enum Mode {
        case lightOnColor(NSColor)   // 색 바탕 위 흰 로고 → 로고만 남기고 이 색으로 칠한다 (Claude)
        case colorOnLight            // 흰 바탕 위 색 로고 → 색 그대로 (Gemini)
        case darkOnLight             // 흰 바탕 위 검은 로고 → 흰색으로 뒤집는다 (OpenAI, 어두운 구슬용)
    }

    private static func mode(_ p: Provider) -> Mode {
        switch p {
        case .claude: return .lightOnColor(NSColor(red: 0.85, green: 0.47, blue: 0.34, alpha: 1))
        case .agy: return .colorOnLight
        case .codex: return .darkOnLight
        }
    }

    /// 아이콘을 512px 로 그려 가운데(로고가 있는 부분)를 잘라 픽셀 단위로 로고만 남긴다
    static func extract(_ icon: NSImage, mode: Mode) -> NSImage? {
        let size = 512
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: size * 4, bitsPerPixel: 32) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        icon.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
        NSGraphicsContext.restoreGraphicsState()
        guard let data = rep.bitmapData else { return nil }

        // 아이콘 네모 안쪽 72% 만 본다 (모서리 그림자·바탕 테두리 제외)
        let inset = Int(Double(size) * 0.16), inner = size - inset * 2
        guard let out = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: inner, pixelsHigh: inner, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: inner * 4, bitsPerPixel: 32), let o = out.bitmapData else { return nil }
        var tint: (CGFloat, CGFloat, CGFloat) = (1, 1, 1)
        if case .lightOnColor(let c) = mode, let rgb = c.usingColorSpace(.deviceRGB) {
            tint = (rgb.redComponent, rgb.greenComponent, rgb.blueComponent)
        }
        for y in 0..<inner {
            for x in 0..<inner {
                let si = ((y + inset) * size + (x + inset)) * 4, di = (y * inner + x) * 4
                let a0 = CGFloat(data[si + 3]) / 255
                guard a0 > 0 else { o[di] = 0; o[di + 1] = 0; o[di + 2] = 0; o[di + 3] = 0; continue }
                // 미리 곱해진 알파를 풀어 원래 색으로
                let r = min(1, CGFloat(data[si]) / 255 / a0), g = min(1, CGFloat(data[si + 1]) / 255 / a0), b = min(1, CGFloat(data[si + 2]) / 255 / a0)
                var alpha: CGFloat, cr: CGFloat, cg: CGFloat, cb: CGFloat
                switch mode {
                case .lightOnColor:
                    // 흰 로고: 가장 낮은 채널이 높을수록 흰색 (주황 바탕은 파랑 채널이 낮다)
                    alpha = max(0, min(1, (min(r, g, b) - 0.45) / 0.45))
                    (cr, cg, cb) = tint
                case .colorOnLight:
                    // 흰 바탕에서 멀수록 로고. 색은 흰색을 걷어 낸 원래 색
                    let dist = 1 - min(r, g, b)
                    alpha = max(0, min(1, (dist - 0.08) / 0.5))
                    if alpha > 0 {
                        cr = max(0, min(1, 1 - (1 - r) / max(alpha, 0.01)))
                        cg = max(0, min(1, 1 - (1 - g) / max(alpha, 0.01)))
                        cb = max(0, min(1, 1 - (1 - b) / max(alpha, 0.01)))
                    } else { (cr, cg, cb) = (0, 0, 0) }
                case .darkOnLight:
                    let lum = 0.299 * r + 0.587 * g + 0.114 * b
                    alpha = max(0, min(1, (0.85 - lum) / 0.6))
                    (cr, cg, cb) = (0.96, 0.96, 0.97)
                }
                alpha *= a0
                o[di] = UInt8(cr * alpha * 255); o[di + 1] = UInt8(cg * alpha * 255); o[di + 2] = UInt8(cb * alpha * 255)
                o[di + 3] = UInt8(alpha * 255)
            }
        }
        let img = NSImage(size: NSSize(width: inner, height: inner))
        img.addRepresentation(out)
        return img
    }
}
