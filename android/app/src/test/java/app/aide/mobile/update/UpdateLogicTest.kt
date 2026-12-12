package app.aide.mobile.update

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class UpdateLogicTest {
    private val feed = """
    [
      {"tag_name":"v1.4.0","draft":false,"prerelease":false,"assets":[
        {"name":"Aide.dmg","browser_download_url":"https://x/Aide.dmg","size":1},
        {"name":"Aide-android-0.2.0.apk","browser_download_url":"https://x/a020.apk","size":64000000}]},
      {"tag_name":"v1.3.2","draft":false,"prerelease":false,"assets":[
        {"name":"Aide-android-0.1.0.apk","browser_download_url":"https://x/a010.apk","size":63000000}]},
      {"tag_name":"v9.9.9","draft":true,"prerelease":false,"assets":[
        {"name":"Aide-android-9.0.0.apk","browser_download_url":"https://x/draft.apk","size":1}]}
    ]"""

    @Test fun picksNewestApkAcrossReleasesIgnoringDrafts() {
        val u = UpdateLogic.newest(feed)!!
        assertEquals("0.2.0", u.version)
        assertEquals("https://x/a020.apk", u.url)
    }

    @Test fun onlyNewerThanInstalledCounts() {
        assertTrue(UpdateLogic.isNewer("0.2.0", "0.1.9"))
        assertTrue(UpdateLogic.isNewer("0.10.0", "0.9.0"))
        assertTrue(!UpdateLogic.isNewer("0.2.0", "0.2.0"))
        assertNull(UpdateLogic.available(feed, installed = "0.2.0"))
        assertEquals("0.2.0", UpdateLogic.available(feed, installed = "0.1.0")?.version)
    }

    @Test fun noApkMeansNoUpdate() {
        assertNull(UpdateLogic.newest("""[{"tag_name":"v1","draft":false,"prerelease":false,"assets":[{"name":"Aide.dmg","browser_download_url":"u","size":1}]}]"""))
        assertNull(UpdateLogic.newest("not json"))
    }
}
