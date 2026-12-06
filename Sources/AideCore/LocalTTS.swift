import Foundation

/// 로컬 TTS (Supertonic 3) — 앱 안에 모델과 ONNX Runtime 을 넣어 파이썬 없이 직접 돌린다.
/// 모델: Contents/Resources/Supertonic (onnx/ + voice_styles/), 엔진: Contents/Frameworks/libonnxruntime.dylib
public enum LocalTTS {
    public static let voices = ["F1", "F2", "F3", "F4", "F5", "M1", "M2", "M3", "M4", "M5"]
    public static let onnxFiles = ["duration_predictor.onnx", "text_encoder.onnx", "vector_estimator.onnx", "vocoder.onnx"]
    /// supertonic 1.3.1 파이썬 패키지 기본값과 같다
    public static let defaultSteps = 8
    public static let defaultSpeed: Float = 1.05

    public static var modelDir: URL? { Bundle.main.resourceURL?.appendingPathComponent("Supertonic") }
    public static var libraryURL: URL? {
        Bundle.main.privateFrameworksURL?.appendingPathComponent("libonnxruntime.dylib")
    }
    /// 앱에 모델과 엔진이 다 들어 있나
    public static var isInstalled: Bool {
        guard let m = modelDir, let lib = libraryURL else { return false }
        let fm = FileManager.default
        return fm.fileExists(atPath: lib.path)
            && onnxFiles.allSatisfy { fm.fileExists(atPath: m.appendingPathComponent("onnx/" + $0).path) }
    }
}

/// Supertonic 입력 글 다듬기 (공식 Swift 예제 Helper.swift 를 옮김, MIT)
public enum SupertonicText {
    public static let languages: Set<String> = ["en", "ko", "ja", "ar", "bg", "cs", "da", "de", "el", "es", "et", "fi", "fr", "hi", "hr", "hu", "id", "it", "lt", "lv", "nl", "pl", "pt", "ro", "ru", "sk", "sl", "sv", "tr", "uk", "vi", "na"]

    public struct BadLanguage: Error { public let lang: String }

    private static let emojiRanges: [ClosedRange<UInt32>] = [
        0x1F600...0x1F64F, 0x1F300...0x1F5FF, 0x1F680...0x1F6FF, 0x1F700...0x1F77F, 0x1F780...0x1F7FF,
        0x1F800...0x1F8FF, 0x1F900...0x1F9FF, 0x1FA00...0x1FA6F, 0x1FA70...0x1FAFF, 0x2600...0x26FF,
        0x2700...0x27BF, 0x1F1E6...0x1F1FF,
    ]
    private static let replacements: [(String, String)] = [
        ("–", "-"), ("‑", "-"), ("—", "-"), ("_", " "), ("\u{201C}", "\""), ("\u{201D}", "\""),
        ("\u{2018}", "'"), ("\u{2019}", "'"), ("´", "'"), ("`", "'"), ("[", " "), ("]", " "),
        ("|", " "), ("/", " "), ("#", " "), ("→", " "), ("←", " "),
        ("♥", ""), ("☆", ""), ("♡", ""), ("©", ""), ("\\", ""),
        ("@", " at "), ("e.g.,", "for example, "), ("i.e.,", "that is, "),
        (" ,", ","), (" .", "."), (" !", "!"), (" ?", "?"), (" ;", ";"), (" :", ":"), (" '", "'"),
    ]
    private static let whitespace = try! NSRegularExpression(pattern: "\\s+")
    private static let endPunct = try! NSRegularExpression(pattern: "[.!?;:,'\"\\u201C\\u201D\\u2018\\u2019)\\]}…。」』】〉》›»]$")

    /// NFKD 분해(한글 → 자모) · 이모지/기호 정리 · 끝 마침표 · <lang> 태그
    public static func preprocess(_ input: String, lang: String) throws -> String {
        guard languages.contains(lang) else { throw BadLanguage(lang: lang) }
        var scalars = String.UnicodeScalarView()
        for u in input.decomposedStringWithCompatibilityMapping.unicodeScalars
        where !emojiRanges.contains(where: { $0.contains(u.value) }) { scalars.append(u) }
        var text = String(scalars)
        for (a, b) in replacements { text = text.replacingOccurrences(of: a, with: b) }
        while text.contains("\"\"") { text = text.replacingOccurrences(of: "\"\"", with: "\"") }
        while text.contains("''") { text = text.replacingOccurrences(of: "''", with: "'") }
        text = whitespace.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty, endPunct.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) == nil { text += "." }
        return "<\(lang)>\(text)</\(lang)>"
    }

    /// 긴 글을 문장(→쉼표→단어) 단위로 maxLength 이하 조각으로 나눈다
    public static func chunks(_ text: String, maxLength: Int) -> [String] {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count > maxLength else { return [t] }
        var out: [String] = []
        var cur = ""
        func flush() { if !cur.isEmpty { out.append(cur); cur = "" } }
        func add(_ piece: String, sep: String) {
            if cur.isEmpty { cur = piece }
            else if cur.count + sep.count + piece.count <= maxLength { cur += sep + piece }
            else { flush(); cur = piece }
        }
        for sentence in sentences(t) {
            if sentence.count <= maxLength { add(sentence, sep: " "); continue }
            flush()
            for part in sentence.components(separatedBy: ",").map({ $0.trimmingCharacters(in: .whitespaces) }) where !part.isEmpty {
                if part.count <= maxLength { add(part, sep: ", "); continue }
                flush()
                for w in part.split(whereSeparator: { $0 == " " }) {
                    let word = String(w)
                    if word.count > maxLength {   // 띄어쓰기 없는 아주 긴 덩어리
                        flush()
                        var rest = Substring(word)
                        while !rest.isEmpty { out.append(String(rest.prefix(maxLength))); rest = rest.dropFirst(maxLength) }
                    } else { add(word, sep: " ") }
                }
                flush()
            }
            flush()
        }
        flush()
        return out.isEmpty ? [t] : out
    }

    private static func sentences(_ text: String) -> [String] {
        var out: [String] = []
        var cur = ""
        var prevEnd = false
        for ch in text {
            if prevEnd, ch.isWhitespace {
                out.append(cur.trimmingCharacters(in: .whitespaces)); cur = ""; prevEnd = false; continue
            }
            cur.append(ch)
            prevEnd = ".!?".contains(ch)
        }
        let last = cur.trimmingCharacters(in: .whitespaces)
        if !last.isEmpty { out.append(last) }
        return out.filter { !$0.isEmpty }
    }
}

public enum CuaDriverSetup {
    /// cua-driver 공식 설치 스크립트 (cua-driver 바이너리에 박혀 있는 주소)
    public static let installCommand = "curl -fsSL https://cua.ai/driver/install.sh | bash"
}

public enum ConnectionTest {
    public static let prompt = "연결 테스트예요. 도구를 쓰지 말고 '연결됨'이라고만 답하세요."
    public static let timeout: TimeInterval = 60
}
