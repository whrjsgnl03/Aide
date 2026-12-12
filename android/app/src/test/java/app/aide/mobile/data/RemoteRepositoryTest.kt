package app.aide.mobile.data

import app.aide.mobile.net.RelayClient
import app.aide.mobile.protocol.Chunker
import app.aide.mobile.protocol.Crypto
import app.aide.mobile.protocol.Msg
import app.aide.mobile.protocol.Pairing
import app.aide.mobile.protocol.Role
import app.aide.mobile.protocol.Seq
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import okio.ByteString
import okio.ByteString.Companion.toByteString
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.security.MessageDigest
import java.util.Base64
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit

class RemoteRepositoryTest {
    @get:Rule val tmp = TemporaryFolder()
    private val server = MockWebServer()
    private lateinit var scope: CoroutineScope
    private lateinit var pairing: Pairing
    private val store = MemoryStore()

    class MemoryStore : SecretStore {
        var p: Pairing? = null
        override fun load() = p
        override fun save(p: Pairing) { this.p = p }
        override fun clear() { p = null }
    }

    /** 가짜 맥: 폰이 보낸 것을 모으고, 암호화해서 보낸다 */
    inner class FakeMac : WebSocketListener() {
        val fromPhone = LinkedBlockingQueue<Msg>()
        val texts = LinkedBlockingQueue<String>()
        lateinit var ws: WebSocket
        val seq = Seq()
        var onOpen: (FakeMac) -> Unit = {}
        override fun onOpen(webSocket: WebSocket, response: Response) { ws = webSocket; onOpen(this) }
        override fun onMessage(webSocket: WebSocket, text: String) { texts.add(text) }
        override fun onMessage(webSocket: WebSocket, bytes: ByteString) {
            val o = Crypto.open(bytes.toByteArray(), pairing.key)
            fromPhone.add(Msg.decode(String(o.plain)))
        }
        fun send(m: Msg) { ws.send(Crypto.seal(m.encode().toByteArray(), pairing.key, Role.MAC, seq.next()).toByteString()) }
        fun take(): Msg = fromPhone.poll(5, TimeUnit.SECONDS) ?: error("phone sent nothing")
    }

    @Before fun setUp() {
        server.start()
        scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        pairing = Pairing(ByteArray(32) { it.toByte() }, "ws://127.0.0.1:${server.port}")
        store.p = pairing
    }
    @After fun tearDown() { scope.cancel(); server.shutdown() }

    private fun repo() = RemoteRepository(scope, RelayClient(), store, tmp.newFolder("cache"), tmp.newFolder("files"))

    @Test fun unauthorizedShowsRepair() = runBlocking {
        server.enqueue(MockResponse().setResponseCode(401))
        val r = repo(); r.start()
        withTimeout(5000) { r.state.first { it is ConnState.NeedsRepair } }
        assertNull(store.p)
        val req = server.takeRequest()
        assertEquals("/v1/room/${pairing.roomId}?role=phone", req.path)
        assertEquals("Bearer ${pairing.phoneToken}", req.getHeader("Authorization"))
    }

    @Test fun sendsPresenceThenHelloOnConnect() = runBlocking {
        val mac = FakeMac(); server.enqueue(MockResponse().withWebSocketUpgrade(mac))
        val r = repo(); r.start()
        assertEquals("""{"relay":"presence"}""", mac.texts.poll(5, TimeUnit.SECONDS))
        assertTrue(mac.take() is Msg.Hello)
    }

    @Test fun sendsPushTokenFirstWhenKnown() = runBlocking {
        val mac = FakeMac(); server.enqueue(MockResponse().withWebSocketUpgrade(mac))
        val r = RemoteRepository(scope, RelayClient(), store, tmp.newFolder("cache"), tmp.newFolder("files"), pushToken = { "tok-1" to "ko" })
        r.start()
        val first = obj(mac.texts.poll(5, TimeUnit.SECONDS)!!)
        assertEquals("fcm", first["relay"]); assertEquals("tok-1", first["token"]); assertEquals("ko", first["lang"])
        assertEquals("""{"relay":"presence"}""", mac.texts.poll(5, TimeUnit.SECONDS))
    }

    @Test fun sendsPushTokenThatArrivesAfterConnect() = runBlocking {
        val mac = FakeMac(); server.enqueue(MockResponse().withWebSocketUpgrade(mac))
        var token: Pair<String, String>? = null
        val r = RemoteRepository(scope, RelayClient(), store, tmp.newFolder("cache"), tmp.newFolder("files"), pushToken = { token })
        r.start()
        assertEquals("""{"relay":"presence"}""", mac.texts.poll(5, TimeUnit.SECONDS))
        assertTrue(mac.take() is Msg.Hello)
        token = "tok-2" to "en"
        r.pushTokenChanged()
        val sent = obj(mac.texts.poll(5, TimeUnit.SECONDS)!!)
        assertEquals("tok-2", sent["token"]); assertEquals("en", sent["lang"])
    }

    private fun obj(s: String): Map<String, String> =
        kotlinx.serialization.json.Json.parseToJsonElement(s).let { it as kotlinx.serialization.json.JsonObject }
            .mapValues { (it.value as kotlinx.serialization.json.JsonPrimitive).content }

    @Test fun ackSentAfterDone() = runBlocking {
        val mac = FakeMac(); server.enqueue(MockResponse().withWebSocketUpgrade(mac))
        val r = repo(); r.start()
        mac.take() // hello
        withTimeout(5000) { r.state.first { it is ConnState.Connected } }
        val id = r.ask("안녕", spoken = false)
        val ask = mac.take() as Msg.Ask
        assertEquals(Msg.Ask(id, "안녕", false), ask)
        mac.send(Msg.Status(id, "thinking"))
        mac.send(Msg.Delta(id, "안녕하"))
        mac.send(Msg.Done(id, "안녕하세요"))
        assertEquals(Msg.Ack(id), mac.take())
        val aid = "$id:a"
        val item = withTimeout(5000) { r.chat.first { l -> l.any { it.id == aid && it.done } } }.first { it.id == aid }
        assertEquals("안녕하세요", item.text)
        // 다시 보내도(outbox) 한 번만 보이고 ack 는 또 보낸다
        mac.send(Msg.Done(id, "안녕하세요"))
        assertEquals(Msg.Ack(id), mac.take())
        assertEquals(1, r.chat.value.count { it.id == aid })
        assertEquals("안녕", r.chat.value.first { it.id == id }.text)
    }

    @Test fun assemblesFileAndVerifiesSha() = runBlocking {
        val mac = FakeMac(); server.enqueue(MockResponse().withWebSocketUpgrade(mac))
        val r = repo(); r.start()
        mac.take()
        val data = ByteArray(Chunker.CHUNK_SIZE + 1234) { (it * 7).toByte() }
        val parts = Chunker.chunks(data)
        val sha = MessageDigest.getInstance("SHA-256").digest(data).joinToString("") { "%02x".format(it) }
        mac.send(Msg.FileStart("f1", "report.pdf", data.size.toLong(), "application/pdf", "보고서"))
        parts.forEachIndexed { i, p -> mac.send(Msg.FileChunk("f1", i, Base64.getEncoder().encodeToString(p))) }
        mac.send(Msg.FileEnd("f1", parts.size, sha))
        assertEquals(Msg.Ack("f1"), mac.take())
        val got = withTimeout(5000) { r.chat.first { l -> l.any { it.file != null } } }.first { it.file != null }
        assertTrue(got.file!!.readBytes().contentEquals(data))
        assertEquals("report.pdf", got.file!!.name)
        assertEquals("보고서", got.text)
        // 틀린 sha 는 버리고 ack 안 함
        mac.send(Msg.FileStart("f2", "bad.bin", 3, "application/octet-stream", null))
        mac.send(Msg.FileChunk("f2", 0, Base64.getEncoder().encodeToString(byteArrayOf(1, 2, 3))))
        mac.send(Msg.FileEnd("f2", 1, "00"))
        mac.send(Msg.Done("x", "끝"))
        assertEquals(Msg.Ack("x"), mac.take())   // f2 의 ack 없이 바로 x
    }

    @Test fun presenceOfflineShowsLastSeen() = runBlocking {
        val mac = FakeMac()
        mac.onOpen = { it.ws.send("""{"relay":"presence","mac":false,"phone":true,"macLastSeen":1796980000000}""") }
        server.enqueue(MockResponse().withWebSocketUpgrade(mac))
        val r = repo(); r.start()
        val s = withTimeout(5000) { r.state.first { it is ConnState.Connected && !it.macOnline && it.macLastSeen != null } } as ConnState.Connected
        assertEquals(1796980000000L, s.macLastSeen)
        mac.send(Msg.MacState(awake = true, screen = false))
        val on = withTimeout(5000) { r.state.first { it is ConnState.Connected && it.macOnline } } as ConnState.Connected
        assertEquals(false, on.screen)
    }
}
