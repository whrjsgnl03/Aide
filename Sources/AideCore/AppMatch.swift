import Foundation

/// AI 가 부른 앱 이름 → 실행 중인 앱. 한국어 맥에선 "활성 상태 보기"인데 AI 는 "Activity Monitor"라고 부른다 → .app 파일 이름도 본다.
public enum AppMatch {
    public struct App {
        let names: [String]
        let regular: Bool
        /// regular: Dock 에 뜨는 보통 앱. 도우미 프로세스(false)는 이름이 정확할 때만 맞는 것으로 친다
        public init(name: String?, bundleId: String?, file: String?, regular: Bool = true) {
            self.regular = regular
            names = [name, bundleId, file].compactMap { $0?.lowercased() }
        }
    }

    public static func find(_ query: String, in apps: [App]) -> Int? {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return nil }
        return apps.firstIndex { $0.names.contains(q) } ?? apps.firstIndex { $0.regular && $0.names.contains { $0.contains(q) } }
    }

    /// 창이 없을 때의 답. 이유까지 말해야 AI 가 다시 확인하러 가지 않는다.
    public static func noWindows(query: String?, running: String?) -> String {
        if let running { return "\(running): 실행 중이지만 화면에 열린 창이 없어요 (확인 끝, 다시 찾을 필요 없음)" }
        if let query { return "\"\(query)\": 실행 중이 아니에요 (mac_apps 의 launch 로 열 수 있음)" }
        return "(조건에 맞는 창 없음)"
    }
}
