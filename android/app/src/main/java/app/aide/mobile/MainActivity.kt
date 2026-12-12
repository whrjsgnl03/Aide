package app.aide.mobile

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import androidx.activity.result.contract.ActivityResultContracts
import androidx.lifecycle.lifecycleScope
import app.aide.mobile.data.ConnState
import app.aide.mobile.push.Push
import kotlinx.coroutines.flow.first
import android.os.Build
import android.os.Bundle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_STRONG
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_WEAK
import androidx.biometric.BiometricManager.Authenticators.DEVICE_CREDENTIAL
import androidx.biometric.BiometricPrompt
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.remember
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import app.aide.mobile.protocol.Pairing
import app.aide.mobile.ui.AideRoot
import app.aide.mobile.ui.AndroidVoice
import app.aide.mobile.ui.T
import kotlinx.coroutines.launch

class MainActivity : FragmentActivity() {
    private val app get() = application as AideApp
    private var prompting = false
    private val askNotify = registerForActivityResult(ActivityResultContracts.RequestPermission()) {}

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        handleLink(intent)
        askNotificationsOnceConnected()
        setContent {
            val voice = remember { AndroidVoice(applicationContext) }
            DisposableEffect(Unit) { onDispose { voice.destroy() } }
            AideRoot(app.repo, app.prefs, app.locked, voice, unlock = ::unlock, update = app.update.value?.version) {
                app.update.value?.let { u -> app.scope.launch { app.updater.downloadAndInstall(u) } }
            }
        }
    }

    /** 짝지은 뒤 처음 연결되면 한 번만 알림 허락을 묻는다 (안드로이드 13+, 푸시가 켜진 빌드만) */
    private fun askNotificationsOnceConnected() {
        if (!Push.enabled || Build.VERSION.SDK_INT < 33) return
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) return
        val sp = getSharedPreferences("aide-push", MODE_PRIVATE)
        if (sp.getBoolean("asked", false)) return
        lifecycleScope.launch {
            app.repo.state.first { it is ConnState.Connected }
            sp.edit().putBoolean("asked", true).apply()
            askNotify.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
    }

    override fun onNewIntent(intent: Intent) { super.onNewIntent(intent); handleLink(intent) }

    /** 개발용: adb 로 aide://pair?… 를 열어 카메라 없이 짝짓기 (정식 빌드에선 꺼짐) */
    private fun handleLink(i: Intent?) {
        if (!BuildConfig.DEBUG) return
        val p = i?.dataString?.let { Pairing.parse(it) } ?: return
        app.repo.pair(p)
    }

    private fun unlock() {
        if (prompting) return
        val auth = if (Build.VERSION.SDK_INT >= 30) BIOMETRIC_STRONG or DEVICE_CREDENTIAL else BIOMETRIC_WEAK or DEVICE_CREDENTIAL
        if (BiometricManager.from(this).canAuthenticate(auth) != BiometricManager.BIOMETRIC_SUCCESS) {
            app.locked.value = false   // 화면 잠금이 아예 없는 폰이면 잠글 방법이 없다
            return
        }
        prompting = true
        BiometricPrompt(this, ContextCompat.getMainExecutor(this), object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(r: BiometricPrompt.AuthenticationResult) { prompting = false; app.locked.value = false }
            override fun onAuthenticationError(code: Int, msg: CharSequence) { prompting = false }
        }).authenticate(BiometricPrompt.PromptInfo.Builder()
            .setTitle(T("Aide 잠금 풀기", "Unlock Aide"))
            .setAllowedAuthenticators(auth).build())
    }
}
