import AppKit

signal(SIGPIPE, SIG_IGN)   // 죽은 CLI 파이프에 쓰다 앱이 꺼지지 않게
let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
