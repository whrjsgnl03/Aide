import Foundation

/// 로컬 TTS (Supertonic 3, 내 맥에서 직접). Resources/aide_supertonic.py 도우미와 JSON 줄로 대화한다.
public enum LocalTTS {
    public static let voices = ["F1", "F2", "F3", "F4", "F5", "M1", "M2", "M3", "M4", "M5"]
    public static let packageVersion = "1.3.1"

    /// ~/Library/Application Support/Aide/supertonic
    public static var baseDir: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Aide/supertonic")
    }
    public static var venvPython: URL { baseDir.appendingPathComponent("venv/bin/python") }
    public static var isInstalled: Bool {
        FileManager.default.fileExists(atPath: baseDir.appendingPathComponent("installed").path)
    }

    /// 설치: venv 만들기 → 패키지 설치 → 모델 미리 받기 → 완료 표시
    public static func setupScript(python: String, dir: String) -> String {
        let venv = "\(dir)/venv"
        return [
            "set -e",
            "mkdir -p '\(dir)'",
            "'\(python)' -m venv '\(venv)'",
            "'\(venv)/bin/pip' install -q supertonic==\(packageVersion)",
            "'\(venv)/bin/python' -I -c 'from supertonic import TTS; TTS()'",
            "touch '\(dir)/installed'",
        ].joined(separator: "\n")
    }

    public static func requestLine(id: Int, text: String, voice: String) -> String {
        let obj: [String: Any] = ["id": id, "text": text, "voice": voice]
        let data = try! JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])
        return String(data: data, encoding: .utf8)!
    }

    public enum Response: Equatable {
        case ready
        case audio(id: Int, path: String)
        case failed(id: Int, message: String)
        case other
    }

    public static func parse(_ line: String) -> Response {
        guard let d = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return .other }
        if obj["ready"] as? Bool == true { return .ready }
        guard let id = obj["id"] as? Int else { return .other }
        if let p = obj["path"] as? String { return .audio(id: id, path: p) }
        if let e = obj["error"] as? String { return .failed(id: id, message: e) }
        return .other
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
