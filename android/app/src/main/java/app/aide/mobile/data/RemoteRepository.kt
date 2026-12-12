package app.aide.mobile.data

import app.aide.mobile.net.RelayClient
import app.aide.mobile.protocol.Crypto
import app.aide.mobile.protocol.Msg
import app.aide.mobile.protocol.Pairing
import app.aide.mobile.protocol.ReplayGuard
import app.aide.mobile.protocol.Role
import app.aide.mobile.protocol.Seq
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.JsonObject
import java.io.File
import java.security.MessageDigest
import java.util.UUID

sealed class ConnState {
    data object Unpaired : ConnState()
    data object Connecting : ConnState()
    data class Connected(val macOnline: Boolean, val macLastSeen: Long?, val screen: Boolean) : ConnState()
    data object NeedsRepair : ConnState()
}

data class ChatItem(
    val id: String,
    val role: String,            // "user" | "assistant"
    val text: String,
    val date: Long,
    val phase: String? = null,   // thinking / looking / working (진행 중일 때)
    val done: Boolean = true,
    val error: Boolean = false,
    val file: File? = null,
    val mime: String? = null,
)

sealed class Received {
    data class Answer(val id: String, val text: String, val spoken: Boolean) : Received()
    data class FileReady(val id: String, val file: File, val name: String, val mime: String, val caption: String?) : Received()
}

/**
 * 폰 쪽 두뇌: 짝지은 맥과 암호화해 주고받고, 대화·받은 파일을 상태로 내보낸다.
 * start()/stop() 은 앱이 앞에 있을 때만 (MainActivity 가 ProcessLifecycleOwner 로 부른다).
 */
class RemoteRepository(
    private val scope: CoroutineScope,
    private val client: RelayClient,
    private val store: SecretStore,
    private val cacheDir: File,
    private val filesDir: File,
    /** FCM 토큰 + 언어 ("ko"/"en") — 없으면 null (Firebase 설정이 없는 빌드) */
    private val pushToken: () -> Pair<String, String>? = { null },
    private val now: () -> Long = System::currentTimeMillis,
) : Remote {
    private val _state = MutableStateFlow<ConnState>(if (store.load() == null) ConnState.Unpaired else ConnState.Connecting)
    override val state: StateFlow<ConnState> = _state
    private val _chat = MutableStateFlow<List<ChatItem>>(emptyList())
    override val chat: StateFlow<List<ChatItem>> = _chat
    private val _received = MutableSharedFlow<Received>(extraBufferCapacity = 16)
    override val received: SharedFlow<Received> = _received

    private val lock = Any()
    private var conn: RelayClient.Connection? = null
    private var running = false
    private var backoff = 1000L
    private var retry: Job? = null
    private var seq = Seq(now())
    private var replay = ReplayGuard()
    private val spokenAsks = mutableMapOf<String, Boolean>()
    private val finished = mutableSetOf<String>()
    private val incoming = mutableMapOf<String, Msg.FileStart>()

    val pairing: Pairing? get() = store.load()

    override fun pair(p: Pairing) {
        store.save(p)
        stop()
        _chat.value = emptyList(); finished.clear()
        _state.value = ConnState.Connecting
        start()
    }

    override fun unpair() { stop(); store.clear(); _state.value = ConnState.Unpaired }

    fun start() = synchronized(lock) {
        val p = store.load() ?: run { _state.value = ConnState.Unpaired; return }
        if (running) return
        running = true
        connect(p)
    }

    fun stop() = synchronized(lock) {
        running = false
        retry?.cancel(); retry = null
        conn?.close(); conn = null
    }

    /** FCM 토큰이 연결 뒤에 왔을 때 (짝짓기 직후 첫 연결은 대개 토큰보다 빠르다) — 바로 릴레이에 알린다 */
    fun pushTokenChanged() {
        if (_state.value is ConnState.Connected) conn?.let(::sendPushToken)
    }

    private fun sendPushToken(c: RelayClient.Connection) {
        pushToken()?.let { (token, lang) -> c.sendText(JsonObject(mapOf("relay" to JsonPrimitive("fcm"), "token" to JsonPrimitive(token), "lang" to JsonPrimitive(lang))).toString()) }
    }

    private fun connect(p: Pairing) {
        if (_state.value !is ConnState.Connected) _state.value = ConnState.Connecting
        seq = Seq(now()); replay = ReplayGuard()   // 맥도 새 연결마다 더 큰 번호로 시작한다
        var me: RelayClient.Connection? = null
        me = client.connect(p, object : RelayClient.Events {
            override fun onOpen() {
                backoff = 1000L
                me?.let(::sendPushToken)
                me?.sendText("""{"relay":"presence"}""")
                sendOn(me, Msg.Hello())
                _state.update { (it as? ConnState.Connected) ?: ConnState.Connected(false, null, true) }
            }
            override fun onText(text: String) = fromRelay(text)
            override fun onBinary(bytes: ByteArray) = fromMac(p, bytes)
            override fun onClosed(httpCode: Int?) {
                synchronized(lock) { if (conn === me) conn = null else return }
                if (httpCode == 401) {
                    store.clear(); running = false
                    _state.value = ConnState.NeedsRepair
                    return
                }
                scheduleRetry()
            }
        })
        conn = me
    }

    private fun scheduleRetry() = synchronized(lock) {
        if (!running) return
        _state.value = ConnState.Connecting
        val wait = backoff; backoff = (backoff * 2).coerceAtMost(30_000)
        retry = scope.launch { delay(wait); synchronized(lock) { if (running && conn == null) store.load()?.let { connect(it) } } }
    }

    private fun fromRelay(text: String) {
        val o = runCatching { Json.parseToJsonElement(text).jsonObject }.getOrNull() ?: return
        when (o["relay"]?.jsonPrimitive?.content) {
            "presence" -> {
                val mac = o["mac"]?.jsonPrimitive?.booleanOrNull ?: false
                val last = o["macLastSeen"]?.jsonPrimitive?.longOrNull
                _state.update { ConnState.Connected(mac, last, (it as? ConnState.Connected)?.screen ?: true) }
            }
            "peer-offline" -> _state.update { ConnState.Connected(false, now(), (it as? ConnState.Connected)?.screen ?: true) }
        }
    }

    private fun macSeen() = _state.update { (it as? ConnState.Connected)?.copy(macOnline = true) ?: ConnState.Connected(true, null, true) }

    private fun fromMac(p: Pairing, bytes: ByteArray) {
        val o = runCatching { Crypto.open(bytes, p.key) }.getOrNull() ?: return
        if (o.sender != Role.MAC || !replay.accept(o.seq)) return
        val m = runCatching { Msg.decode(String(o.plain, Charsets.UTF_8)) }.getOrNull() ?: return
        macSeen()
        when (m) {
            is Msg.History -> setHistory(m.messages)
            is Msg.MacState -> _state.update { ConnState.Connected(true, null, m.screen) }
            is Msg.Status -> upsertAnswer(m.id) { it.copy(phase = m.phase, done = false) }
            is Msg.Delta -> upsertAnswer(m.id) { it.copy(text = m.text, done = false) }
            is Msg.Done -> finish(m.id) {
                upsertAnswer(m.id) { it.copy(text = m.text, phase = null, done = true) }
                _received.tryEmit(Received.Answer(m.id, m.text, spokenAsks[m.id] ?: false))
            }
            is Msg.Error -> finish(m.id) { upsertAnswer(m.id) { it.copy(text = m.message, phase = null, done = true, error = true) } }
            is Msg.Busy -> finish(m.id) {
                upsertAnswer(m.id) { it.copy(text = BUSY_TEXT, phase = null, done = true, error = true) }
            }
            is Msg.FileStart -> fileStart(m)
            is Msg.FileChunk -> fileChunk(m)
            is Msg.FileEnd -> fileEnd(m)
            else -> {}
        }
    }

    /** 같은 답이 다시 와도(맥 outbox) 한 번만 처리하고 ack 는 매번 */
    private fun finish(id: String, apply: () -> Unit) {
        val first = synchronized(lock) { finished.add(id) }
        if (first) apply()
        send(Msg.Ack(id))
    }

    private fun setHistory(items: List<Msg.Item>) = _chat.update { cur ->
        val hist = items.map { ChatItem(it.id, it.role, it.text, it.date) }
        val ids = hist.map { it.id }.toSet()
        // 맥 대화 기록 + 이 폰에서만 생긴 것(진행 중 답, 받은 파일)
        (hist + cur.filter { it.id !in ids && (it.id.startsWith("q-") || it.id.startsWith("s-") || it.file != null || it.id.endsWith(":a")) })
            .sortedBy { it.date }
    }

    private fun upsertAnswer(askId: String, change: (ChatItem) -> ChatItem) = _chat.update { cur ->
        val aid = "$askId:a"
        val i = cur.indexOfFirst { it.id == aid }
        if (i >= 0) cur.toMutableList().also { it[i] = change(it[i]) }
        else cur + change(ChatItem(aid, "assistant", "", now(), done = false))
    }

    // ---- 파일 받기 ----

    private fun partFile(id: String) = File(File(cacheDir, "incoming").apply { mkdirs() }, id.replace("/", "_"))

    private fun fileStart(m: Msg.FileStart) {
        synchronized(lock) { incoming[m.id] = m }
        partFile(m.id).writeBytes(ByteArray(0))
        if (m.id.startsWith("s-")) upsertAnswer(m.id) { it.copy(phase = "working", done = false) }
    }

    private fun fileChunk(m: Msg.FileChunk) {
        if (synchronized(lock) { m.id !in incoming }) return
        partFile(m.id).appendBytes(m.bytes())
    }

    private fun fileEnd(m: Msg.FileEnd) {
        val start = synchronized(lock) { incoming.remove(m.id) }
        if (start == null) { if (m.id in finished) send(Msg.Ack(m.id)); return }
        val part = partFile(m.id)
        val sha = MessageDigest.getInstance("SHA-256").digest(part.readBytes()).joinToString("") { "%02x".format(it) }
        if (sha != m.sha256) { part.delete(); return }   // ack 안 함 → 맥이 다시 보낸다
        val dir = File(filesDir, "received").apply { mkdirs() }
        val dest = uniqueName(dir, start.name)
        if (!part.renameTo(dest)) { part.copyTo(dest, overwrite = true); part.delete() }
        finish(m.id) {
            val item = ChatItem("${m.id}:a", "assistant", start.caption ?: "", now(), file = dest, mime = start.mime)
            _chat.update { cur -> cur.filter { it.id != item.id } + item }
            _received.tryEmit(Received.FileReady(m.id, dest, dest.name, start.mime, start.caption))
        }
    }

    private fun uniqueName(dir: File, name: String): File {
        val safe = name.substringAfterLast('/').ifBlank { "file" }
        var f = File(dir, safe); var n = 1
        val base = safe.substringBeforeLast('.'); val ext = safe.substringAfterLast('.', "")
        while (f.exists()) { f = File(dir, if (ext.isEmpty()) "$base ($n)" else "$base ($n).$ext"); n++ }
        return f
    }

    // ---- 보내기 ----

    override fun ask(text: String, spoken: Boolean): String {
        val id = "q-" + UUID.randomUUID().toString().take(8)
        synchronized(lock) { spokenAsks[id] = spoken }
        _chat.update { it + ChatItem(id, "user", text, now()) }
        if (!send(Msg.Ask(id, text, spoken))) failOffline(id)
        else upsertAnswer(id) { it.copy(phase = "thinking", done = false) }
        return id
    }

    override fun requestScreenshot(): String {
        val id = "s-" + UUID.randomUUID().toString().take(8)
        if (!send(Msg.Screenshot(id))) failOffline(id) else upsertAnswer(id) { it.copy(phase = "looking", done = false) }
        return id
    }

    private fun failOffline(id: String) = upsertAnswer(id) { it.copy(text = OFFLINE_TEXT, done = true, error = true) }

    private fun send(m: Msg): Boolean = sendOn(synchronized(lock) { conn }, m)

    private fun sendOn(c: RelayClient.Connection?, m: Msg): Boolean {
        val p = store.load() ?: return false
        c ?: return false
        return c.sendBinary(Crypto.seal(m.encode().toByteArray(), p.key, Role.PHONE, seq.next()))
    }

    companion object {
        var BUSY_TEXT = "맥이 다른 일을 하는 중이에요. 잠시 뒤에 다시 물어봐 주세요."
        var OFFLINE_TEXT = "맥에 연결되지 않았어요."
    }
}
