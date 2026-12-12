package app.aide.mobile

import android.app.Application
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleOwner
import app.aide.mobile.data.KeystoreSecretStore
import app.aide.mobile.data.RemoteRepository
import app.aide.mobile.net.RelayClient
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

class AideApp : Application() {
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    lateinit var repo: RemoteRepository
        private set

    override fun onCreate() {
        super.onCreate()
        repo = RemoteRepository(scope, RelayClient(), KeystoreSecretStore(this), cacheDir, filesDir)
        // 앱이 앞에 있을 때만 연결 (밖에선 푸시가 깨운다)
        ProcessLifecycleOwner.get().lifecycle.addObserver(object : DefaultLifecycleObserver {
            override fun onStart(owner: LifecycleOwner) = repo.start()
            override fun onStop(owner: LifecycleOwner) = repo.stop()
        })
    }
}
