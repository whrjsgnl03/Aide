package app.aide.mobile.push

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import app.aide.mobile.BuildConfig
import app.aide.mobile.ui.T
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.messaging.FirebaseMessaging
import java.util.Locale

/**
 * 푸시 (맥 일이 끝났는데 앱이 밖에 있을 때 "Aide · 작업이 끝났어요").
 * 알림 자체는 릴레이가 FCM "notification" 메시지로 보내서 안드로이드가 직접 띄운다 — 여기선 토큰만 챙긴다.
 * Firebase 설정(google-services.json)이 없이 만든 빌드면 아무것도 안 한다.
 */
object Push {
    const val CHANNEL = "aide-done"
    private const val PREFS = "aide-push"
    /** 새 토큰이 오면 (AideApp 이 저장소에 알리게 연결) */
    @Volatile var onToken: () -> Unit = {}

    val enabled get() = BuildConfig.FCM_APP_ID.isNotEmpty()

    fun init(ctx: Context) {
        if (!enabled) return
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CHANNEL, T("작업이 끝났을 때", "When a task is done"), NotificationManager.IMPORTANCE_HIGH))
        if (FirebaseApp.getApps(ctx).isEmpty()) {
            FirebaseApp.initializeApp(ctx, FirebaseOptions.Builder()
                .setProjectId(BuildConfig.FCM_PROJECT_ID)
                .setGcmSenderId(BuildConfig.FCM_SENDER_ID)
                .setApplicationId(BuildConfig.FCM_APP_ID)
                .setApiKey(BuildConfig.FCM_API_KEY)
                .build())
        }
        FirebaseMessaging.getInstance().token.addOnSuccessListener { save(ctx, it) }
    }

    fun save(ctx: Context, token: String) {
        val sp = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (sp.getString("token", null) == token) return
        sp.edit().putString("token", token).apply()
        onToken()
    }

    /** 릴레이에 보낼 (토큰, 언어) — 알림 문구 언어는 폰 언어를 따른다 */
    fun token(ctx: Context): Pair<String, String>? {
        if (!enabled) return null
        val t = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString("token", null) ?: return null
        return t to (if (Locale.getDefault().language == "ko") "ko" else "en")
    }
}
