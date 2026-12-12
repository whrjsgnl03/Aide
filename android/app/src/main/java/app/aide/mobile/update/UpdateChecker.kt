package app.aide.mobile.update

import android.content.Context
import android.content.Intent
import androidx.core.content.FileProvider
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.File

data class ApkUpdate(val version: String, val url: String, val size: Long)

/**
 * 폰 앱 새 버전 찾기. APK 는 맥 Release 에 `Aide-android-<버전>.apk` 로 함께 올린다
 * (따로 Release 를 만들면 맥 자동 업데이트·사이트가 그걸 "최신"으로 집어 버린다).
 */
object UpdateLogic {
    private val name = Regex("""^Aide-android-(\d+(?:\.\d+)*)\.apk$""")

    fun newest(feedJson: String): ApkUpdate? = try {
        Json.parseToJsonElement(feedJson).jsonArray.flatMap { r ->
            val o = r.jsonObject
            if (o["draft"]?.jsonPrimitive?.boolean == true || o["prerelease"]?.jsonPrimitive?.boolean == true) emptyList()
            else o["assets"]?.jsonArray.orEmpty().mapNotNull { a ->
                val ao = a.jsonObject
                val m = name.matchEntire(ao["name"]?.jsonPrimitive?.content ?: "") ?: return@mapNotNull null
                ApkUpdate(m.groupValues[1], ao["browser_download_url"]!!.jsonPrimitive.content, ao["size"]?.jsonPrimitive?.long ?: 0)
            }
        }.maxWithOrNull { a, b -> if (isNewer(a.version, b.version)) 1 else if (isNewer(b.version, a.version)) -1 else 0 }
    } catch (_: Exception) { null }

    fun isNewer(a: String, b: String): Boolean {
        val x = a.split('.').map { it.toIntOrNull() ?: 0 }; val y = b.split('.').map { it.toIntOrNull() ?: 0 }
        for (i in 0 until maxOf(x.size, y.size)) {
            val d = x.getOrElse(i) { 0 } - y.getOrElse(i) { 0 }
            if (d != 0) return d > 0
        }
        return false
    }

    fun available(feedJson: String, installed: String) = newest(feedJson)?.takeIf { isNewer(it.version, installed) }
}

class UpdateChecker(private val ctx: Context, private val http: OkHttpClient = OkHttpClient()) {
    private val feed = "https://api.github.com/repos/whrjsgnl03/Aide/releases?per_page=10"

    /** 네트워크라 백그라운드 스레드에서 부를 것 */
    fun check(installed: String): ApkUpdate? = try {
        http.newCall(Request.Builder().url(feed).header("Accept", "application/vnd.github+json").build()).execute().use {
            if (it.isSuccessful) UpdateLogic.available(it.body!!.string(), installed) else null
        }
    } catch (_: Exception) { null }

    /** 받아서 설치 화면을 연다 (처음 한 번 "이 앱에서 설치 허용"을 물어본다) */
    fun downloadAndInstall(u: ApkUpdate): Boolean = try {
        val dir = File(ctx.cacheDir, "updates").apply { mkdirs(); listFiles()?.forEach { it.delete() } }
        val apk = File(dir, "Aide-android-${u.version}.apk")
        http.newCall(Request.Builder().url(u.url).build()).execute().use { r ->
            if (!r.isSuccessful) return false
            apk.outputStream().use { out -> r.body!!.byteStream().copyTo(out) }
        }
        val uri = FileProvider.getUriForFile(ctx, "${ctx.packageName}.files", apk)
        ctx.startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (_: Exception) { false }
}
