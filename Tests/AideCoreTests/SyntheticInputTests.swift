import Testing
@testable import AideCore

/// AI 가 누른 Esc 를 사용자 Esc 로 착각해 자기 작업을 멈추던 문제 (2026-12-13 노션 찾기창 닫기 → "(중단됨)")
@Suite struct SyntheticInputTests {
    @Test func ownTaggedEventsAreRecognised() {
        #expect(SyntheticInput.isOwn(userData: SyntheticInput.tag))
    }
    @Test func hardwareAndOtherAppsAreNot() {
        #expect(!SyntheticInput.isOwn(userData: 0))
        #expect(!SyntheticInput.isOwn(userData: 12345))
    }
}
