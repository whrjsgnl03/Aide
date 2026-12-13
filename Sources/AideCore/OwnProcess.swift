import Foundation

/// Aide 자기 자신을 접근성(AX)으로 읽지 않기 위한 규칙.
/// 같은 프로세스에 AX 요청을 하면 그 요청은 부른 스레드에서 바로 AppKit·SwiftUI 코드를 돌린다.
/// 뒤 스레드에서 그러면 "main thread only" 예외가 삼켜지고 SwiftUI 잠금이 새서 앱이 영원히 멈춘다
/// (2026-12-13: 메인 창이 맨 앞일 때 ⌥/글로 묻기 → 프리-스냅샷이 자기 창을 읽음).
public enum OwnProcess {
    /// 미리 읽을 대상 pid. Aide 자신이면 nil (읽지 않음).
    public static func externalTarget(_ pid: Int32?, ownPid: Int32 = getpid()) -> Int32? {
        guard let pid, pid != ownPid else { return nil }
        return pid
    }
}
