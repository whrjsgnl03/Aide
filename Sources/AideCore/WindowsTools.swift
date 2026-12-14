import Foundation

/// 윈도우판 화면 조작 도구 aide-win.exe (desktop/win-tools, C#) — AI CLI 가 MCP 서버로 띄운다.
public enum WindowsTools {
    /// aide-core.exe 옆의 aide-win.exe (설치본은 resources/core/ 에 같이 있다). AIDE_WIN_MCP 로 바꿀 수 있다.
    public static var helperPath: String? {
        guard Platform.isWindows else { return nil }
        if let e = ProcessInfo.processInfo.environment["AIDE_WIN_MCP"], !e.isEmpty { return e }
        guard let exe = Bundle.main.executablePath else { return nil }
        let p = URL(fileURLWithPath: exe).deletingLastPathComponent().appendingPathComponent("aide-win.exe").path
        return FileManager.default.fileExists(atPath: p) ? p : nil
    }

    /// 그리기 find 용 화면 글자 읽기: aide-win.exe --ocr <창 프로그램 pid> (윈도우 OCR, Aide 자기 창 글자는 뺌). 윈도우가 아니면 nil.
    public static var screenReader: ((@escaping ([ScreenTextLine]?) -> Void) -> Void)? {
        guard let exe = helperPath else { return nil }
        let shellPid = ProcessInfo.processInfo.environment["AIDE_SHELL_PID"] ?? "0"
        return { done in
            DispatchQueue.global().async {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: exe)
                p.arguments = ["--ocr", shellPid]
                let out = Pipe()
                p.standardOutput = out
                p.standardError = FileHandle.nullDevice
                p.standardInput = FileHandle.nullDevice
                do { try p.run() } catch { return done(nil) }
                let data = out.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                done(ScreenText.decode(String(decoding: data, as: UTF8.self)))
            }
        }
    }

    /// 루틴·예약 도구 서버 = aide-core 자신(`--tools-mcp`). 맥은 aide-chrome 이 대신하므로 nil.
    public static var toolsServerPath: String? {
        #if os(macOS)
        return nil
        #else
        guard let exe = Bundle.main.executablePath,
              URL(fileURLWithPath: exe).lastPathComponent.lowercased().hasPrefix("aide-core") else { return nil }
        return exe
        #endif
    }
}
