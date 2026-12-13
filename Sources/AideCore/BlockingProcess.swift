import Foundation

/// 짧은 도구(`security` 등)를 끝날 때까지 기다려 돌린다.
/// `Process.waitUntilExit` 는 기다리는 동안 현재 스레드의 런루프를 돌린다. 메인 스레드(SwiftUI 버튼 동작·body)에서
/// 그러면 화면 갱신이 그 사이에 끼어들어 SwiftUI 잠금이 풀리지 않고 앱이 멈춘다 (2026-12-13 폰 연결하기 멈춤).
/// 그래서 런루프를 돌리지 않고 세마포어로만 기다린다.
public enum BlockingProcess {
    public static func run(_ exe: String, _ args: [String]) -> (status: Int32, out: Data) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        let done = DispatchSemaphore(value: 0)
        p.terminationHandler = { _ in done.signal() }
        do { try p.run() } catch { return (-1, Data()) }
        let d = out.fileHandleForReading.readDataToEndOfFile()
        done.wait()
        return (p.terminationStatus, d)
    }
}
