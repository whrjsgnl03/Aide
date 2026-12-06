import AppKit
import AideCore

/// AI CLI 연결 상태 확인과 cua-driver 설치
@MainActor
final class Connections {
    enum Status: Equatable {
        case unknown, testing
        case ok(seconds: Double)
        case failed(String)
    }

    private(set) var status: [Provider: Status] = [:]
    var onFinished: ((Provider, Status) -> Void)?
    private var running: [Provider: AgentBackend] = [:]

    static var home: String { FileManager.default.homeDirectoryForCurrentUser.path }
    static var env: [String: String] { ProcessInfo.processInfo.environment }

    static func path(_ p: Provider) -> String? {
        ExecutableLocator.find(p.executable, env: env, home: home, custom: AideSettings.customPath(for: p))
    }
    static var cuaDriverPath: String? { ExecutableLocator.find("cua-driver", env: env, home: home) }

    /// 짧은 질문 하나를 보내 실제로 답이 오는지 본다 (로그인·구독까지 확인)
    func test(_ p: Provider) {
        guard running[p] == nil else { return }
        status[p] = .testing
        let started = Date()
        let b = BackendFactory.make(p, resume: false)
        running[p] = b
        var text = ""
        var done = false
        let finish: (Status) -> Void = { [weak self] s in
            guard let self, !done else { return }
            done = true
            b.stop()
            self.running[p] = nil
            self.status[p] = s
            self.onFinished?(p, s)
        }
        b.onEvent = { e in
            switch e {
            case .textDelta(let t): text += t
            case .turnFinished: finish(text.isEmpty ? .failed(L("빈 답", "Empty answer")) : .ok(seconds: Date().timeIntervalSince(started)))
            case .error(let m): finish(.failed(m))
            case .exited: finish(.failed(L("프로그램이 꺼졌어요 (로그인 확인)", "The program quit (check login)")))
            default: break
            }
        }
        do {
            try b.start()
            try b.send(ConnectionTest.prompt)
        } catch {
            finish(.failed(error.localizedDescription))
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + ConnectionTest.timeout) {
            finish(.failed(L("\(Int(ConnectionTest.timeout))초 안에 답이 없어요", "No answer within \(Int(ConnectionTest.timeout))s")))
        }
    }

    /// cua-driver 공식 설치 스크립트를 터미널 창에서 실행 (진행 상황이 보이게)
    static func installCuaDriver() {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("install-cua-driver.command")
        let script = "#!/bin/bash\necho '\(L("cua-driver 설치 (Aide에 필요)", "Installing cua-driver (needed by Aide)"))'\n\(CuaDriverSetup.installCommand)\necho\necho '\(L("끝나면 이 창을 닫고 Aide 메뉴 › AI 연결을 다시 열어 주세요.", "When done, close this window and reopen Aide menu › AI Connection."))'\n"
        try? script.write(to: file, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        NSWorkspace.shared.open(file)
    }
}

/// Aide 의 AI 가 쓰는 cua-driver 세션("aide") 정리
@MainActor
enum CuaSession {
    static func end() {
        guard let cua = Connections.cuaDriverPath else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: cua)
        p.arguments = ["call", "end_session", #"{"session":"aide"}"#]
        p.standardOutput = Pipe(); p.standardError = Pipe()
        try? p.run()
    }
}
