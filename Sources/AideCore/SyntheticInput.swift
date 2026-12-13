/// Aide(AI 도구)가 직접 만들어 보낸 키·마우스 이벤트 표시.
/// 이벤트 소스의 userData 에 이 값을 넣어 보내고, 단축키 감시는 이 값이 붙은 이벤트를 사용자 입력으로 치지 않는다.
/// 안 그러면 AI 가 누른 Esc 가 "사용자가 멈춤"으로 읽혀 AI 가 자기 작업을 끊는다 (2026-12-13).
public enum SyntheticInput {
    public static let tag: Int64 = 0x4149_4445   // "AIDE"
    public static func isOwn(userData: Int64) -> Bool { userData == tag }
}
