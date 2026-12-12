package app.aide.mobile.net

import app.aide.mobile.protocol.Pairing
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import okio.ByteString
import okio.ByteString.Companion.toByteString
import java.util.concurrent.TimeUnit

/** 중계 서버에 phone 으로 붙는 얇은 WebSocket. 암호화·메시지 해석은 RemoteRepository 가 한다. */
class RelayClient(
    private val http: OkHttpClient = OkHttpClient.Builder().pingInterval(25, TimeUnit.SECONDS).build(),
) {
    interface Events {
        fun onOpen()
        fun onText(text: String)
        fun onBinary(bytes: ByteArray)
        /** httpCode: 연결 자체가 거절됐을 때의 응답 코드 (401 등). 그냥 끊긴 거면 null */
        fun onClosed(httpCode: Int?)
    }

    class Connection internal constructor(private val ws: WebSocket) {
        fun sendText(s: String) = ws.send(s)
        fun sendBinary(b: ByteArray) = ws.send(b.toByteString())
        fun close() { ws.close(1000, null) }
    }

    fun connect(p: Pairing, events: Events): Connection {
        val url = p.relay.trimEnd('/') + "/v1/room/${p.roomId}?role=phone"
        val req = Request.Builder().url(url).header("Authorization", "Bearer ${p.phoneToken}").build()
        return Connection(http.newWebSocket(req, object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) = events.onOpen()
            override fun onMessage(webSocket: WebSocket, text: String) = events.onText(text)
            override fun onMessage(webSocket: WebSocket, bytes: ByteString) = events.onBinary(bytes.toByteArray())
            override fun onClosing(webSocket: WebSocket, code: Int, reason: String) { webSocket.close(1000, null) }
            override fun onClosed(webSocket: WebSocket, code: Int, reason: String) = events.onClosed(null)
            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) = events.onClosed(response?.code)
        }))
    }
}
