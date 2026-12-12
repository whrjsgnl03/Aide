package app.aide.mobile.push

import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

/** FCM 토큰이 바뀔 때. 앱이 앞에 있을 때 온 알림은 무시한다 — 답이 이미 화면에 보인다. */
class AidePushService : FirebaseMessagingService() {
    override fun onNewToken(token: String) = Push.save(applicationContext, token)
    override fun onMessageReceived(message: RemoteMessage) {}
}
