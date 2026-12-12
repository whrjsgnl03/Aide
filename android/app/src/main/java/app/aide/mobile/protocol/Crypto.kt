package app.aide.mobile.protocol

import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

enum class Role(val byte: Byte) { MAC(0), PHONE(1) }

class CryptoError(msg: String) : Exception(msg)

/** [1B 보낸 쪽][8B seq BE][12B nonce][암호문+16B tag], 앞 9바이트는 함께 인증(AAD). 맥 RemoteCrypto 와 같다. */
object Crypto {
    const val HEADER = 9 + 12
    data class Opened(val plain: ByteArray, val sender: Role, val seq: Long)

    private val rng = SecureRandom()
    fun random12() = ByteArray(12).also { rng.nextBytes(it) }

    fun seal(plain: ByteArray, key: ByteArray, sender: Role, seq: Long, nonce: ByteArray = random12()): ByteArray {
        val head = header(sender, seq)
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.ENCRYPT_MODE, SecretKeySpec(key, "AES"), GCMParameterSpec(128, nonce))
        c.updateAAD(head)
        return head + nonce + c.doFinal(plain)
    }

    fun open(frame: ByteArray, key: ByteArray): Opened {
        if (frame.size < HEADER + 16) throw CryptoError("tooShort")
        val sender = when (frame[0].toInt()) { 0 -> Role.MAC; 1 -> Role.PHONE; else -> throw CryptoError("badRole") }
        var seq = 0L
        for (i in 1..8) seq = (seq shl 8) or (frame[i].toLong() and 0xff)
        return try {
            val c = Cipher.getInstance("AES/GCM/NoPadding")
            c.init(Cipher.DECRYPT_MODE, SecretKeySpec(key, "AES"), GCMParameterSpec(128, frame, 9, 12))
            c.updateAAD(frame, 0, 9)
            Opened(c.doFinal(frame, HEADER, frame.size - HEADER), sender, seq)
        } catch (e: Exception) { throw CryptoError("auth") }
    }

    private fun header(r: Role, seq: Long) = ByteArray(9).also {
        it[0] = r.byte
        for (i in 0 until 8) it[8 - i] = ((seq ushr (i * 8)) and 0xff).toByte()
    }
}

/** 다시 연결해도 줄어들지 않는 번호: 밀리초 << 10 에서 시작 (맥 RemoteSeq 와 같은 규칙) */
class Seq(now: Long = System.currentTimeMillis()) {
    private var v = now shl 10
    @Synchronized fun next(): Long { v += 1; return v }
}

/** 이미 본 번호보다 크지 않으면 버린다 (되풀이 공격 방지) */
class ReplayGuard {
    private var last = Long.MIN_VALUE
    @Synchronized fun accept(seq: Long): Boolean { if (seq <= last) return false; last = seq; return true }
}
