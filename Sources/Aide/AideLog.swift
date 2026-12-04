import Foundation

/// 문제를 찾기 위한 간단한 기록 (~/Library/Logs/Aide/aide.log, 1MB 넘으면 새로 시작)
enum AideLog {
    private static let queue = DispatchQueue(label: "aide.log")
    static let url: URL = {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Aide")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dev = Bundle.main.bundleIdentifier?.hasSuffix(".dev") ?? false
        return dir.appendingPathComponent(dev ? "aide-dev.log" : "aide.log")
    }()

    static func write(_ s: String) {
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(s)\n"
        queue.async {
            if let size = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int, size > 1_000_000 {
                try? FileManager.default.removeItem(at: url)
            }
            if let h = try? FileHandle(forWritingTo: url) {
                h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close()
            } else {
                try? Data(line.utf8).write(to: url)
            }
        }
    }
}
