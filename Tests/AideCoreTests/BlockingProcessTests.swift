import Foundation
import Testing
@testable import AideCore

@Suite struct BlockingProcessTests {
    @Test(.enabled(if: isMac)) func returnsStatusAndOutput() {
        let r = BlockingProcess.run("/bin/echo", ["hi"])
        #expect(r.status == 0)
        #expect(String(data: r.out, encoding: .utf8) == "hi\n")
        #expect(BlockingProcess.run("/usr/bin/false", []).status != 0)
        #expect(BlockingProcess.run("/no/such/tool", []).status == -1)
    }

    /// 메인 스레드에서 기다리는 동안 런루프를 돌리면 SwiftUI 버튼 동작 도중에 화면 갱신이 끼어들어
    /// SwiftUI 잠금이 풀리지 않은 채 앱이 멈춘다 (폰 연결하기 → Keychain 저장, 2026-12-13).
    @MainActor @Test(.enabled(if: isMac)) func doesNotSpinMainRunLoopWhileWaiting() {
        var ran = false
        RunLoop.main.perform { ran = true }
        _ = BlockingProcess.run("/bin/sleep", ["0.2"])
        #expect(!ran, "기다리는 동안 메인 런루프의 다른 일이 끼어들었다")
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        #expect(ran)
    }
}
