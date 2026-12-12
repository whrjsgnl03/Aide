package app.aide.mobile

import android.app.Application
import android.os.SystemClock
import androidx.compose.runtime.mutableStateOf
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleOwner
import app.aide.mobile.data.KeystoreSecretStore
import app.aide.mobile.data.RemoteRepository
import app.aide.mobile.net.RelayClient
import app.aide.mobile.push.Push
import app.aide.mobile.ui.AppPrefs
import app.aide.mobile.ui.T
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import app.aide.mobile.update.ApkUpdate
import app.aide.mobile.update.UpdateChecker

class AideApp : Application() {
    private var lastUpdateCheck = 0L
    private fun checkUpdate() {
        if (BuildConfig.DEBUG || SystemClock.elapsedRealtime() - lastUpdateCheck < 24 * 3600_000 && lastUpdateCheck > 0) return
        lastUpdateCheck = SystemClock.elapsedRealtime()
        scope.launch { updater.check(BuildConfig.VERSION_NAME)?.let { update.value = it } }
    }

    val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    lateinit var repo: RemoteRepository
        private set
    lateinit var prefs: AppPrefs
        private set
    /** 처음 켤 때와 5분 넘게 밖에 있다 돌아올 때 잠근다 */
    val locked = mutableStateOf(false)
    /** 새 폰 앱 버전 (하루 한 번 확인) */
    val update = mutableStateOf<ApkUpdate?>(null)
    val updater by lazy { UpdateChecker(this) }
    private var backgroundAt = 0L

    override fun onCreate() {
        super.onCreate()
        val sp = getSharedPreferences("aide-settings", MODE_PRIVATE)
        prefs = AppPrefs(mutableStateOf(sp.getBoolean("speak", true)), mutableStateOf(sp.getBoolean("lock", true))) {
            sp.edit().putBoolean("speak", it.speak.value).putBoolean("lock", it.lock.value).apply()
        }
        locked.value = prefs.lock.value
        RemoteRepository.BUSY_TEXT = T("맥이 다른 일을 하는 중이에요. 잠시 뒤에 다시 물어봐 주세요.", "Your Mac is busy with something else. Try again in a moment.")
        RemoteRepository.OFFLINE_TEXT = T("맥에 연결되지 않았어요.", "Not connected to your Mac.")
        repo = RemoteRepository(scope, RelayClient(), KeystoreSecretStore(this), cacheDir, filesDir, pushToken = { Push.token(this) })
        Push.onToken = { repo.pushTokenChanged() }
        Push.init(this)
        // 앱이 앞에 있을 때만 연결 (밖에선 푸시가 깨운다)
        ProcessLifecycleOwner.get().lifecycle.addObserver(object : DefaultLifecycleObserver {
            override fun onStart(owner: LifecycleOwner) {
                if (prefs.lock.value && backgroundAt > 0 && SystemClock.elapsedRealtime() - backgroundAt > 5 * 60_000) locked.value = true
                repo.start()
                checkUpdate()
            }
            override fun onStop(owner: LifecycleOwner) {
                backgroundAt = SystemClock.elapsedRealtime()
                repo.stop()
            }
        })
    }
}
