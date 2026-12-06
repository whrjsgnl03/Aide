import Foundation
import Testing
@testable import AideCore

@Suite struct UpdatesTests {
    @Test func versionsCompareNumerically() {
        #expect(AppVersion("v1.10.0")! > AppVersion("1.9.9")!)
        #expect(AppVersion("1.0")! == AppVersion("1.0.0")!)
        #expect(AppVersion("1.2.0-beta")! == AppVersion("1.2.0")!)
        #expect(AppVersion("2")! > AppVersion("1.99")!)
        #expect(AppVersion("abc") == nil && AppVersion("") == nil && AppVersion("1.x") == nil)
    }

    private func release(tag: String = "v1.2.0", draft: Bool = false, pre: Bool = false, asset: String = "Aide.dmg") -> Data {
        let o: [String: Any] = [
            "tag_name": tag, "draft": draft, "prerelease": pre,
            "html_url": "https://github.com/whrjsgnl03/Aide/releases/tag/\(tag)",
            "body": "## What's new\n- 설정 도우미 추가\n- 버그 수정",
            "assets": [["name": asset, "browser_download_url": "https://github.com/whrjsgnl03/Aide/releases/download/\(tag)/\(asset)"]],
        ]
        return try! JSONSerialization.data(withJSONObject: o)
    }

    @Test func parsesLatestRelease() throws {
        let r = try #require(UpdateCheck.parseLatest(release()))
        #expect(r.version == AppVersion("1.2.0")!)
        #expect(r.dmgURL?.lastPathComponent == "Aide.dmg")
        #expect(r.summary == "설정 도우미 추가")
        #expect(UpdateCheck.isNewer(r, than: "1.1.9"))
        #expect(!UpdateCheck.isNewer(r, than: "1.2"))
        #expect(!UpdateCheck.isNewer(r, than: "2.0.0"))
    }

    @Test func ignoresDraftsPrereleasesAndOddTags() {
        #expect(UpdateCheck.parseLatest(release(draft: true)) == nil)
        #expect(UpdateCheck.parseLatest(release(pre: true)) == nil)
        #expect(UpdateCheck.parseLatest(release(tag: "nightly")) == nil)
        #expect(UpdateCheck.parseLatest(Data("{}".utf8)) == nil)
    }

    @Test func missingDmgStillReportsRelease() throws {
        let r = try #require(UpdateCheck.parseLatest(release(asset: "Other.zip")))
        #expect(r.dmgURL == nil)
    }

    @Test func checksOncePerDay() {
        let now = Date()
        #expect(UpdateCheck.shouldCheck(last: nil, now: now))
        #expect(!UpdateCheck.shouldCheck(last: now.addingTimeInterval(-3600), now: now))
        #expect(UpdateCheck.shouldCheck(last: now.addingTimeInterval(-25 * 3600), now: now))
        #expect(UpdateCheck.shouldCheck(last: now.addingTimeInterval(3600), now: now))   // 시계가 뒤로 감
    }
}
