package app.aide.mobile.protocol

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import java.util.Base64

/**
 * 폰 ↔ 맥 메시지. 맥 RemoteMessage 와 같은 JSON: 종류는 "t", 키는 알파벳 순, 없는 값은 아예 안 씀.
 * (바이트까지 같아야 해서 직렬화 플러그인 대신 직접 JsonObject 로 만든다)
 */
sealed class Msg {
    data class Hello(val lastSeen: String? = null) : Msg()
    data class Ask(val id: String, val text: String, val spoken: Boolean) : Msg()
    data class Delta(val id: String, val text: String) : Msg()
    data class Status(val id: String, val phase: String) : Msg()
    data class Done(val id: String, val text: String) : Msg()
    data class Error(val id: String, val message: String) : Msg()
    data class Busy(val id: String) : Msg()
    data class Screenshot(val id: String) : Msg()
    data class FileStart(val id: String, val name: String, val size: Long, val mime: String, val caption: String?) : Msg()
    data class FileChunk(val id: String, val index: Int, val data: String) : Msg() {
        fun bytes(): ByteArray = Base64.getDecoder().decode(data)
    }
    data class FileEnd(val id: String, val chunks: Int, val sha256: String) : Msg()
    data class History(val messages: List<Item>) : Msg()
    data class Ack(val id: String) : Msg()
    data class MacState(val awake: Boolean, val screen: Boolean) : Msg()

    data class Item(val id: String, val role: String, val text: String, val date: Long)

    /** 같은 요청에 대한 답이면 그 id (ack·outbox 용) */
    val msgId: String?
        get() = when (this) {
            is Ask -> id; is Delta -> id; is Status -> id; is Done -> id; is Error -> id; is Busy -> id
            is Screenshot -> id; is FileStart -> id; is FileChunk -> id; is FileEnd -> id; is Ack -> id
            else -> null
        }

    fun encode(): String {
        val m = sortedMapOf<String, JsonElement>()
        fun put(k: String, v: Any?) {
            when (v) {
                null -> {}
                is String -> m[k] = JsonPrimitive(v)
                is Boolean -> m[k] = JsonPrimitive(v)
                is Number -> m[k] = JsonPrimitive(v)
                is JsonElement -> m[k] = v
            }
        }
        when (this) {
            is Hello -> { put("t", "hello"); put("lastSeen", lastSeen) }
            is Ask -> { put("t", "ask"); put("id", id); put("text", text); put("spoken", spoken) }
            is Delta -> { put("t", "delta"); put("id", id); put("text", text) }
            is Status -> { put("t", "status"); put("id", id); put("phase", phase) }
            is Done -> { put("t", "done"); put("id", id); put("text", text) }
            is Error -> { put("t", "error"); put("id", id); put("message", message) }
            is Busy -> { put("t", "busy"); put("id", id) }
            is Screenshot -> { put("t", "screenshot"); put("id", id) }
            is FileStart -> { put("t", "fileStart"); put("id", id); put("name", name); put("size", size); put("mime", mime); put("caption", caption) }
            is FileChunk -> { put("t", "fileChunk"); put("id", id); put("index", index); put("data", data) }
            is FileEnd -> { put("t", "fileEnd"); put("id", id); put("chunks", chunks); put("sha256", sha256) }
            is History -> { put("t", "history"); put("messages", JsonArray(messages.map {
                JsonObject(sortedMapOf("date" to JsonPrimitive(it.date), "id" to JsonPrimitive(it.id),
                                       "role" to JsonPrimitive(it.role), "text" to JsonPrimitive(it.text)))
            })) }
            is Ack -> { put("t", "ack"); put("id", id) }
            is MacState -> { put("t", "macState"); put("awake", awake); put("screen", screen) }
        }
        return JsonObject(m).toString()
    }

    companion object {
        class Unknown(t: String) : Exception("unknown t=$t")

        fun decode(json: String): Msg {
            val o = Json.parseToJsonElement(json).jsonObject
            fun s(k: String) = o[k]!!.jsonPrimitive.content
            fun so(k: String) = o[k]?.takeIf { it !is kotlinx.serialization.json.JsonNull }?.jsonPrimitive?.content
            return when (val t = s("t")) {
                "hello" -> Hello(so("lastSeen"))
                "ask" -> Ask(s("id"), s("text"), o["spoken"]?.jsonPrimitive?.booleanOrNull ?: false)
                "delta" -> Delta(s("id"), s("text"))
                "status" -> Status(s("id"), s("phase"))
                "done" -> Done(s("id"), s("text"))
                "error" -> Error(s("id"), s("message"))
                "busy" -> Busy(s("id"))
                "screenshot" -> Screenshot(s("id"))
                "fileStart" -> FileStart(s("id"), s("name"), o["size"]!!.jsonPrimitive.long, s("mime"), so("caption"))
                "fileChunk" -> FileChunk(s("id"), o["index"]!!.jsonPrimitive.int, s("data"))
                "fileEnd" -> FileEnd(s("id"), o["chunks"]!!.jsonPrimitive.int, s("sha256"))
                "history" -> History(o["messages"]!!.jsonArray.map {
                    val i = it.jsonObject
                    Item(i["id"]!!.jsonPrimitive.content, i["role"]!!.jsonPrimitive.content,
                         i["text"]!!.jsonPrimitive.content, i["date"]!!.jsonPrimitive.long)
                })
                "ack" -> Ack(s("id"))
                "macState" -> MacState(o["awake"]!!.jsonPrimitive.boolean, o["screen"]!!.jsonPrimitive.boolean)
                else -> throw Unknown(t)
            }
        }
    }
}
