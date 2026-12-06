import Foundation

/// 버전 번호 (예: "v1.2.3", "1.2") — 숫자끼리 비교
public struct AppVersion: Comparable, CustomStringConvertible, Sendable {
    public let parts: [Int]

    public init?(_ s: String) {
        var t = s.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("v") || t.hasPrefix("V") { t.removeFirst() }
        if let dash = t.firstIndex(where: { $0 == "-" || $0 == "+" }) { t = String(t[..<dash]) }   // 1.2.0-beta → 1.2.0
        let p = t.split(separator: ".").map { Int($0) }
        guard !p.isEmpty, p.allSatisfy({ $0 != nil }) else { return nil }
        parts = p.map { $0! }
    }

    public var description: String { parts.map(String.init).joined(separator: ".") }

    public static func < (a: AppVersion, b: AppVersion) -> Bool {
        for i in 0..<max(a.parts.count, b.parts.count) {
            let x = i < a.parts.count ? a.parts[i] : 0
            let y = i < b.parts.count ? b.parts[i] : 0
            if x != y { return x < y }
        }
        return false
    }
    public static func == (a: AppVersion, b: AppVersion) -> Bool { !(a < b) && !(b < a) }
}

/// GitHub Release 한 개에서 업데이트에 필요한 것
public struct ReleaseInfo: Equatable, Sendable {
    public let version: AppVersion
    public let tag: String
    public let dmgURL: URL?
    public let pageURL: URL
    public let notes: String

    public static func == (a: ReleaseInfo, b: ReleaseInfo) -> Bool { a.tag == b.tag && a.dmgURL == b.dmgURL }

    /// 알림에 쓸 한 줄 요약 (릴리스 설명의 첫 줄, 마크다운 기호 뺌)
    public var summary: String {
        let line = notes.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty && !$0.hasPrefix("#") } ?? ""
        return String(line.drop(while: { "-*• ".contains($0) }).prefix(80))
    }
}

public enum UpdateCheck {
    public static let repo = "whrjsgnl03/Aide"
    public static let assetName = "Aide.dmg"
    public static var latestURL: URL { URL(string: "https://api.github.com/repos/\(repo)/releases/latest")! }
    public static let interval: TimeInterval = 24 * 3600
    /// 이만큼 아무것도 안 하고 있을 때만 바꿔 끼우고 다시 켠다
    public static let idleBeforeInstall: TimeInterval = 120

    /// GET /releases/latest 응답 → 정보 (초안·미리보기 버전·버전 아닌 태그는 무시)
    public static func parseLatest(_ data: Data) -> ReleaseInfo? {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = o["tag_name"] as? String, let v = AppVersion(tag),
              let page = (o["html_url"] as? String).flatMap(URL.init(string:)) else { return nil }
        if o["draft"] as? Bool == true || o["prerelease"] as? Bool == true { return nil }
        let assets = o["assets"] as? [[String: Any]] ?? []
        let dmg = assets.first { ($0["name"] as? String) == assetName }?["browser_download_url"] as? String
        return ReleaseInfo(version: v, tag: tag, dmgURL: dmg.flatMap(URL.init(string:)), pageURL: page,
                           notes: o["body"] as? String ?? "")
    }

    public static func isNewer(_ r: ReleaseInfo, than current: String) -> Bool {
        guard let c = AppVersion(current) else { return false }
        return c < r.version
    }

    public static func shouldCheck(last: Date?, now: Date = Date()) -> Bool {
        guard let last else { return true }
        return now.timeIntervalSince(last) >= interval || now < last
    }
}
