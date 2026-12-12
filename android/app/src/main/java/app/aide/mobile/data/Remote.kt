package app.aide.mobile.data

import app.aide.mobile.protocol.Pairing
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow

/** 화면이 보는 맥 연결 (테스트에선 가짜로 바꿔 끼운다) */
interface Remote {
    val state: StateFlow<ConnState>
    val chat: StateFlow<List<ChatItem>>
    val received: SharedFlow<Received>
    fun ask(text: String, spoken: Boolean): String
    fun requestScreenshot(): String
    fun pair(p: Pairing)
    fun unpair()
}
