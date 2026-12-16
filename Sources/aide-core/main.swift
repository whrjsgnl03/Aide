import Foundation
import AideCore

// aide-core: 윈도우·리눅스 껍데기가 띄우는 두뇌. 표준 입력 JSON 한 줄 → 표준 출력 JSON 한 줄 (CoreServer 참고).
// 환경변수: AIDE_PROVIDER=claude|codex|agy (AI 고르기), AIDE_STORE=대화 파일 경로, AIDE_LANG=ko|en
// 줄마다 바로 내보낸다. setvbuf(_IOLBF, 크기 0) 은 윈도우 CRT 에서 잘못된 인자라 프로그램이 즉시 끝난다(0xC0000409).

// AI CLI 가 띄우는 루틴·예약 도구 서버 (MCP). 파일만 고치고 바로 끝난다.
if CommandLine.arguments.dropFirst().first == "--tools-mcp" {
    while let line = readLine(strippingNewline: true) {
        if let reply = AideToolsMCP.handle(line: line, chrome: BrowserHub.call) { print(reply); fflush(stdout) }
    }
    exit(0)
}

if let p = ProcessInfo.processInfo.environment["AIDE_PROVIDER"].flatMap(Provider.init(rawValue:)) {
    AideSettings.provider = p
}
#if os(macOS)
let defaultStoreName = "conversations-core.json"   // 맥에서 시험할 땐 맥 앱 대화와 섞지 않는다
#else
let defaultStoreName = "conversations.json"
#endif
let storeURL = ProcessInfo.processInfo.environment["AIDE_STORE"].map { URL(fileURLWithPath: $0) }
    ?? AidePaths.support.appendingPathComponent(defaultStoreName)
try? FileManager.default.createDirectory(at: storeURL.deletingLastPathComponent(), withIntermediateDirectories: true)

let server = MainActor.assumeIsolated {
    CoreServer(makeBackend: { BackendFactory.make(AideSettings.provider) },
               store: (try? ConversationStore.load(from: storeURL)) ?? ConversationStore(),
               save: { try? $0.save(to: storeURL) },
               output: { print($0); fflush(stdout) })
}

// 내장 목소리 (Supertonic): 껍데기가 엔진 dll 과 받아 둔 모델 폴더를 알려 준다
let env = ProcessInfo.processInfo.environment
if let lib = env["AIDE_ORT_LIB"], let dir = env["AIDE_TTS_DIR"] {
    let worker = env["AIDE_TTS_OUT"].map { LocalVoiceWorker(library: URL(fileURLWithPath: lib), modelDir: URL(fileURLWithPath: dir), outDir: URL(fileURLWithPath: $0, isDirectory: true)) }
        ?? LocalVoiceWorker(library: URL(fileURLWithPath: lib), modelDir: URL(fileURLWithPath: dir))
    MainActor.assumeIsolated {
        server.localVoice = { text, voice, lang, done in
            guard worker.isReady else { done(.failure(OrtError(description: L("내장 목소리 모델을 아직 안 받았어요.", "The built-in voice model isn't downloaded yet.")))); return }
            worker.speak(text, voice: voice, lang: lang, done: done)
        }
    }
}

Thread.detachNewThread {
    while let line = readLine(strippingNewline: true) {
        DispatchQueue.main.async { MainActor.assumeIsolated { server.handle(line: line) } }
    }
    // 껍데기가 닫히면 CLI 를 남기지 않고 끝낸다
    DispatchQueue.main.async { MainActor.assumeIsolated { server.shutdown() }; exit(0) }
}
// 예약 확인 (맥과 같이 10초마다)
let scheduleTimer = Timer(timeInterval: 10, repeats: true) { _ in MainActor.assumeIsolated { server.tick() } }
RunLoop.main.add(scheduleTimer, forMode: .common)

// dispatchMain() 은 메인 스레드를 없애서 MainActor 확인이 깨진다 → 메인 런루프를 돌린다 (메인 큐도 여기서 처리)
while true { RunLoop.main.run() }
