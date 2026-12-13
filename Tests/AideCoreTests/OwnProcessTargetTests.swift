import Testing
@testable import AideCore

/// Aide 자기 창이 맨 앞일 때 뒤 스레드에서 자기 접근성 트리를 읽으면 AppKit·SwiftUI 코드가 뒤 스레드에서 돌아
/// 예외가 삼켜지고 SwiftUI 잠금이 새 앱이 멈춘다 (2026-12-13, exceptions.log 로 확인).
@Suite struct OwnProcessTargetTests {
    @Test func ownPidIsNotReadInBackground() {
        #expect(OwnProcess.externalTarget(42, ownPid: 42) == nil)
    }
    @Test func otherAppsPassThrough() {
        #expect(OwnProcess.externalTarget(7, ownPid: 42) == 7)
        #expect(OwnProcess.externalTarget(nil, ownPid: 42) == nil)
    }
}
