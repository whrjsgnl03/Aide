package app.aide.mobile.protocol

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.int
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.io.File
import java.util.Base64

class ProtocolVectorsTest {
    private val v: JsonObject = Json.parseToJsonElement(File(System.getProperty("vectors")!!).readText()).jsonObject
    private fun s(o: JsonObject, k: String) = o[k]!!.jsonPrimitive.content
    private fun hex(b: ByteArray) = b.joinToString("") { "%02x".format(it) }
    private fun unhex(s: String) = ByteArray(s.length / 2) { s.substring(it * 2, it * 2 + 2).toInt(16).toByte() }
    private val secret = Base64.getDecoder().decode(s(v, "secretB64"))
    private val pairing = Pairing(secret, "wss://relay.example")

    @Test fun derivationMatchesVectors() {
        assertEquals(s(v, "roomId"), pairing.roomId)
        assertEquals(s(v, "macToken"), pairing.macToken)
        assertEquals(s(v, "phoneToken"), pairing.phoneToken)
        assertEquals(s(v, "keyHex"), hex(pairing.key))
    }

    @Test fun openFixedVectorAndSealSameBytes() {
        val f = v["frame"]!!.jsonObject
        val frame = Base64.getDecoder().decode(s(f, "frameB64"))
        val o = Crypto.open(frame, pairing.key)
        assertEquals(Role.PHONE, o.sender)
        assertEquals(f["seq"]!!.jsonPrimitive.int.toLong(), o.seq)
        assertEquals(s(f, "plainUtf8"), String(o.plain, Charsets.UTF_8))
        val again = Crypto.seal(o.plain, pairing.key, Role.PHONE, o.seq, unhex(s(f, "nonceHex")))
        assertArrayEquals(frame, again)
    }

    @Test fun tamperedFrameThrows() {
        val frame = Base64.getDecoder().decode(s(v["frame"]!!.jsonObject, "frameB64"))
        frame[frame.size - 1] = (frame[frame.size - 1].toInt() xor 1).toByte()
        try { Crypto.open(frame, pairing.key); fail("should throw") } catch (_: CryptoError) {}
        val seqFlipped = Base64.getDecoder().decode(s(v["frame"]!!.jsonObject, "frameB64"))
        seqFlipped[8] = 9
        try { Crypto.open(seqFlipped, pairing.key); fail("seq is authenticated") } catch (_: CryptoError) {}
    }

    @Test fun messagesEncodeByteEqualAndDecode() {
        for (m in v["messages"]!!.jsonArray) {
            val json = s(m.jsonObject, "json")
            val msg = Msg.decode(json)
            assertEquals(json, msg.encode())
        }
        val ask = Msg.decode(s(v["messages"]!!.jsonArray[0].jsonObject, "json"))
        assertEquals(Msg.Ask("a1", "안녕", true), ask)
        val chunk = Msg.decode(s(v["messages"]!!.jsonArray[2].jsonObject, "json")) as Msg.FileChunk
        assertArrayEquals(byteArrayOf(0, 1, 2), chunk.bytes())
    }

    @Test fun optionalFieldsOmittedAndScreenshotName() {
        val start = Msg.FileStart("f1", "a.jpg", 3, "image/jpeg", null).encode()
        assertTrue(!start.contains("caption"))
        assertEquals("""{"id":"s1","t":"screenshot"}""", Msg.Screenshot("s1").encode())
        assertEquals("""{"t":"hello"}""", Msg.Hello().encode())
    }

    @Test fun qrParseRoundTripAndRejectsOtherVersions() {
        val qr = pairing.qr
        assertTrue(qr.startsWith("aide://pair?v=1&k="))
        val back = Pairing.parse(qr)!!
        assertArrayEquals(secret, back.secret)
        assertEquals("wss://relay.example", back.relay)
        assertNull(Pairing.parse(qr.replace("v=1", "v=2")))
        assertNull(Pairing.parse(qr.replace("wss%3A", "http%3A")))
        assertNull(Pairing.parse("https://example.com"))
    }

    @Test fun chunksStayUnderFrameLimit() {
        val data = ByteArray(Chunker.CHUNK_SIZE * 2 + 5) { it.toByte() }
        val parts = Chunker.chunks(data)
        assertEquals(3, parts.size)
        val biggest = Msg.FileChunk("f-12345678", 99999, Base64.getEncoder().encodeToString(parts[0])).encode().toByteArray()
        assertTrue(Crypto.HEADER + 16 + biggest.size < Chunker.MAX_FRAME)
    }
}
