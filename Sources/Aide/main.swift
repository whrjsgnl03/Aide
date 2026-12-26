import AppKit
import AideCore

signal(SIGPIPE, SIG_IGN)   // 죽은 CLI 파이프에 쓰다 앱이 꺼지지 않게
// AI CLI 가 띄우는 Chrome 도구 도우미 모드 (화면 없이 표준 입출력만)
if CommandLine.arguments.contains("--render-setup") { MainActor.assumeIsolated { OnboardingSnapshot.run(CommandLine.arguments) } }
if CommandLine.arguments.contains("--render-main") { MainActor.assumeIsolated { MainSnapshot.run(CommandLine.arguments) } }
if CommandLine.arguments.contains("--tts-test") { SupertonicSelfTest.run(CommandLine.arguments) }
if CommandLine.arguments.contains("--stt-test") { SpeechFileTest.run(CommandLine.arguments) }
if CommandLine.arguments.contains("--chrome-mcp") {
    ChromeMCPRunner.run(dev: ChromeBridgeConfig.isDev)
}
if CommandLine.arguments.contains("--mac-mcp") {
    MacMCPRunner.run(dev: ChromeBridgeConfig.isDev)
}
let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
// 메뉴바 아이콘을 끈 사람은 Dock 으로 들어온다
app.setActivationPolicy(AideSettings.showMenuBarIcon ? .accessory : .regular)
app.run()
