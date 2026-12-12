package app.aide.mobile.protocol

import java.net.URI
import java.net.URLDecoder
import java.net.URLEncoder
import java.security.SecureRandom
import java.util.Base64
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

/** QR 한 번으로 받는 비밀(32바이트) + 중계 서버 주소. 맥 RemotePairing 과 같은 바이트를 만든다. */
class Pairing(val secret: ByteArray, val relay: String) {
    val roomId: String get() = hex(derive("room").copyOf(16))
    val macToken: String get() = hex(derive("mac").copyOf(16))
    val phoneToken: String get() = hex(derive("phone").copyOf(16))
    val key: ByteArray get() = derive("key")

    val qr: String
        get() = "aide://pair?v=1&k=${b64url(secret)}&r=${URLEncoder.encode(relay, "UTF-8").replace("+", "%20")}"

    /** HKDF-SHA256 (RFC 5869), 32바이트 한 블록 */
    private fun derive(info: String): ByteArray {
        val prk = hmac(SALT, secret)
        return hmac(prk, info.toByteArray() + byteArrayOf(1))
    }

    override fun equals(other: Any?) = other is Pairing && other.secret.contentEquals(secret) && other.relay == relay
    override fun hashCode() = secret.contentHashCode() * 31 + relay.hashCode()

    companion object {
        private val SALT = "aide-remote-v1".toByteArray()

        fun parse(qr: String): Pairing? = try {
            val u = URI(qr)
            if (u.scheme != "aide" || u.host != "pair") null else {
                val q = (u.rawQuery ?: "").split("&").mapNotNull {
                    val i = it.indexOf('='); if (i < 0) null else it.substring(0, i) to URLDecoder.decode(it.substring(i + 1), "UTF-8")
                }.toMap()
                val secret = q["k"]?.let { Base64.getUrlDecoder().decode(it) }
                val relay = q["r"]
                val scheme = relay?.let { runCatching { URI(it).scheme }.getOrNull() }
                if (q["v"] == "1" && secret != null && secret.size == 32 && (scheme == "wss" || scheme == "ws")) Pairing(secret, relay) else null
            }
        } catch (_: Exception) { null }

        fun generate(relay: String) = Pairing(ByteArray(32).also { SecureRandom().nextBytes(it) }, relay)

        internal fun hmac(key: ByteArray, data: ByteArray): ByteArray =
            Mac.getInstance("HmacSHA256").run { init(SecretKeySpec(key, "HmacSHA256")); doFinal(data) }
        fun hex(b: ByteArray) = b.joinToString("") { "%02x".format(it) }
        fun b64url(b: ByteArray): String = Base64.getUrlEncoder().withoutPadding().encodeToString(b)
    }
}
