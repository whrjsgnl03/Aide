import Foundation

/// 상주 프로세스와 JSON 줄 단위로 대화한다. 콜백은 메인 스레드.
public final class LineProcess {
    public var onLine: ((String) -> Void)?
    public var onExit: ((Int32) -> Void)?

    private let process = Process()
    private let stdin = Pipe(), stdout = Pipe(), stderr = Pipe()
    private var buffer = Data()
    private var errTail: [String] = []
    private let lock = NSLock()

    public init(executable: String, arguments: [String], environment: [String: String], cwd: URL) {
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = cwd
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = stderr
    }

    public var isRunning: Bool { process.isRunning }

    /// 마지막 stderr 몇 줄 (비정상 종료 메시지용)
    public var stderrTail: String { lock.lock(); defer { lock.unlock() }; return errTail.joined(separator: "\n") }

    public func start() throws {
        stdout.fileHandleForReading.readabilityHandler = { [weak self] h in
            let data = h.availableData
            guard let self, !data.isEmpty else { return }
            self.consume(data)
        }
        stderr.fileHandleForReading.readabilityHandler = { [weak self] h in
            let data = h.availableData
            guard let self, !data.isEmpty, let s = String(data: data, encoding: .utf8) else { return }
            self.lock.lock()
            self.errTail.append(contentsOf: s.split(separator: "\n").map(String.init))
            self.errTail = Array(self.errTail.suffix(5))
            self.lock.unlock()
        }
        process.terminationHandler = { [weak self] p in
            let code = p.terminationStatus
            DispatchQueue.main.async {
                self?.stdout.fileHandleForReading.readabilityHandler = nil
                self?.stderr.fileHandleForReading.readabilityHandler = nil
                self?.onExit?(code)
            }
        }
        try process.run()
    }

    public func write(line: String) throws {
        guard process.isRunning else { throw LineProcessError.notRunning }
        try stdin.fileHandleForWriting.write(contentsOf: Data((line + "\n").utf8))
    }

    public func terminate() {
        if process.isRunning { process.terminate() }
    }

    private func consume(_ data: Data) {
        var lines: [String] = []
        lock.lock()
        buffer.append(data)
        while let nl = buffer.firstIndex(of: 0x0A) {
            let lineData = buffer[buffer.startIndex..<nl]
            buffer.removeSubrange(buffer.startIndex...nl)
            if var s = String(data: lineData, encoding: .utf8) {
                if s.hasSuffix("\r") { s.removeLast() }   // 윈도우 프로그램의 \r\n
                if !s.isEmpty { lines.append(s) }
            }
        }
        lock.unlock()
        guard !lines.isEmpty else { return }
        DispatchQueue.main.async { [weak self] in lines.forEach { self?.onLine?($0) } }
    }
}

public enum LineProcessError: LocalizedError {
    case notRunning
    public var errorDescription: String? { L("AI 프로그램이 실행 중이 아니에요.", "The AI program isn't running.") }
}
