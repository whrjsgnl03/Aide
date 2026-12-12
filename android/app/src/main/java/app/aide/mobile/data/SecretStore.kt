package app.aide.mobile.data

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import app.aide.mobile.protocol.Pairing
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** 짝짓기 비밀 저장 */
interface SecretStore {
    fun load(): Pairing?
    fun save(p: Pairing)
    fun clear()
}

/**
 * Android Keystore 의 AES 키(기기 밖으로 못 나감)로 QR 글을 암호화해 앱 전용 설정에 둔다.
 * 지문 잠금은 앱 화면에서 따로 한다(키 자체에 묶지 않음 — 백그라운드 알림 처리 때도 읽어야 해서).
 */
class KeystoreSecretStore(context: Context) : SecretStore {
    private val prefs = context.getSharedPreferences("aide-secret", Context.MODE_PRIVATE)
    private val alias = "aide-pairing"

    private fun key(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getKey(alias, null) as? SecretKey)?.let { return it }
        val g = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        g.init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256).build())
        return g.generateKey()
    }

    override fun load(): Pairing? = try {
        val iv = prefs.getString("iv", null); val ct = prefs.getString("ct", null)
        if (iv == null || ct == null) null else {
            val c = Cipher.getInstance("AES/GCM/NoPadding")
            c.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, Base64.decode(iv, Base64.NO_WRAP)))
            Pairing.parse(String(c.doFinal(Base64.decode(ct, Base64.NO_WRAP))))
        }
    } catch (_: Exception) { null }

    override fun save(p: Pairing) {
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.ENCRYPT_MODE, key())
        prefs.edit()
            .putString("iv", Base64.encodeToString(c.iv, Base64.NO_WRAP))
            .putString("ct", Base64.encodeToString(c.doFinal(p.qr.toByteArray()), Base64.NO_WRAP))
            .apply()
    }

    override fun clear() { prefs.edit().clear().apply() }
}
