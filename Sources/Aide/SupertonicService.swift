import Foundation
import AideCore

/// 로컬 TTS 도우미(Python, Supertonic 3)를 한 번 켜 두고 문장을 wav 로 받는다.
final class SupertonicService {
    private var proc: LineProcess?
    private var nextId = 1
    private var waiting: [Int: (URL?) -> Void] = [:]

    /// 문장 하나 → wav 파일 (실패하면 nil). 콜백은 메인 스레드.
    func synthesize(_ text: String, voice: String, completion: @escaping (URL?) -> Void) {
        guard LocalTTS.isInstalled, let p = ensureRunning() else { completion(nil); return }
        let id = nextId; nextId += 1
        waiting[id] = completion
        do { try p.write(line: LocalTTS.requestLine(id: id, text: text, voice: voice)) } catch {
            waiting.removeValue(forKey: id)?(nil)
        }
    }

    /// 모델을 미리 불러 둔다 (첫 문장 지연 제거)
    func warm() {
        guard LocalTTS.isInstalled else { return }
        _ = ensureRunning()
    }

    /// 진행 중인 요청 결과는 버린다 (멈춤/새 답)
    func cancelAll() {
        let w = waiting; waiting.removeAll()
        w.values.forEach { $0(nil) }
    }

    func stop() {
        cancelAll()
        proc?.onExit = nil
        proc?.terminate()
        proc = nil
    }

    private func ensureRunning() -> LineProcess? {
        if let p = proc, p.isRunning { return p }
        guard let script = Bundle.main.url(forResource: "aide_supertonic", withExtension: "py") else {
            NSLog("Aide: 로컬 음성 도우미 스크립트가 앱에 없어요"); return nil
        }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var env = CleanEnvironment.make(from: ProcessInfo.processInfo.environment, home: home)
        env["HF_HUB_OFFLINE"] = "1"   // 설치 때 받은 모델만 쓴다 (인터넷 불필요)
        if case .local(let v)? = SystemSpeaker.savedChoice { env["AIDE_TTS_VOICE"] = v }
        let p = LineProcess(executable: LocalTTS.venvPython.path, arguments: ["-I", script.path],
                            environment: env, cwd: LocalTTS.baseDir)
        p.onLine = { [weak self] line in self?.handle(line) }
        p.onExit = { [weak self] _ in
            guard let self else { return }
            self.proc = nil
            self.cancelAll()
        }
        do { try p.start() } catch { NSLog("Aide: 로컬 음성 도우미 실행 실패 \(error)"); return nil }
        proc = p
        return p
    }

    private func handle(_ line: String) {
        switch LocalTTS.parse(line) {
        case .audio(let id, let path):
            waiting.removeValue(forKey: id)?(URL(fileURLWithPath: path))
        case .failed(let id, let message):
            NSLog("Aide: 로컬 음성 실패 \(message)")
            waiting.removeValue(forKey: id)?(nil)
        case .ready, .other:
            break
        }
    }
}

/// 로컬 음성 설치 (python venv + supertonic + 모델 받기). 몇 분 걸릴 수 있다.
enum LocalTTSInstaller {
    private(set) static var running = false

    static func install(completion: @escaping (Bool, String) -> Void) {
        guard !running else { return }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        guard let python = ExecutableLocator.find("python3", env: ProcessInfo.processInfo.environment, home: home) else {
            completion(false, "python3가 필요해요. 터미널에서 xcode-select --install 을 실행해 주세요."); return
        }
        running = true
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = ["-c", LocalTTS.setupScript(python: python, dir: LocalTTS.baseDir.path)]
        p.environment = CleanEnvironment.make(from: ProcessInfo.processInfo.environment, home: home)
        let err = Pipe(); p.standardError = err; p.standardOutput = Pipe()
        p.terminationHandler = { proc in
            let tail = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .split(separator: "\n").suffix(2).joined(separator: " ") ?? ""
            DispatchQueue.main.async {
                running = false
                if proc.terminationStatus == 0 { completion(true, "로컬 음성을 설치했어요. 메뉴 › 목소리에서 고르세요.") }
                else { completion(false, "로컬 음성 설치 실패: \(tail)") }
            }
        }
        do { try p.run() } catch { running = false; completion(false, "설치를 시작하지 못했어요.") }
    }
}
