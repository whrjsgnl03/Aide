package app.aide.mobile.ui

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import androidx.compose.runtime.MutableState
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import java.util.Locale

/** 앱 설정 (답 읽어 주기, 앱 잠금 — 둘 다 기본 켜짐) */
class AppPrefs(val speak: MutableState<Boolean>, val lock: MutableState<Boolean>, val save: (AppPrefs) -> Unit = {})

/** 말 받아쓰기 + 읽어 주기 */
interface Voice {
    val listening: StateFlow<Boolean>
    val partial: StateFlow<String>
    val level: StateFlow<Float>
    val speaking: StateFlow<Boolean>
    fun startListening(onResult: (String) -> Unit)
    fun stopListening()
    fun speak(text: String)
    fun stopSpeaking()
}

object NoVoice : Voice {
    override val listening = MutableStateFlow(false)
    override val partial = MutableStateFlow("")
    override val level = MutableStateFlow(0f)
    override val speaking = MutableStateFlow(false)
    override fun startListening(onResult: (String) -> Unit) {}
    override fun stopListening() {}
    override fun speak(text: String) {}
    override fun stopSpeaking() {}
}

class AndroidVoice(private val ctx: Context) : Voice {
    override val listening = MutableStateFlow(false)
    override val partial = MutableStateFlow("")
    override val level = MutableStateFlow(0f)
    override val speaking = MutableStateFlow(false)
    private var recognizer: SpeechRecognizer? = null
    private var ttsReady = false
    private val tts = TextToSpeech(ctx) { ttsReady = it == TextToSpeech.SUCCESS }.apply {
        setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(id: String?) { speaking.value = true }
            override fun onDone(id: String?) { speaking.value = false }
            @Deprecated("old") override fun onError(id: String?) { speaking.value = false }
        })
    }

    private val lang get() = if (Locale.getDefault().language == "ko") "ko-KR" else "en-US"

    override fun startListening(onResult: (String) -> Unit) {
        if (!SpeechRecognizer.isRecognitionAvailable(ctx)) return
        stopSpeaking()
        recognizer?.destroy()
        partial.value = ""
        var delivered = false
        fun deliver(t: String) { if (!delivered && t.isNotBlank()) { delivered = true; onResult(t.trim()) } }
        recognizer = SpeechRecognizer.createSpeechRecognizer(ctx).apply {
            setRecognitionListener(object : RecognitionListener {
                override fun onReadyForSpeech(p: Bundle?) { listening.value = true }
                override fun onBeginningOfSpeech() {}
                override fun onRmsChanged(rms: Float) { level.value = ((rms + 2f) / 12f).coerceIn(0f, 1f) }
                override fun onBufferReceived(b: ByteArray?) {}
                override fun onEndOfSpeech() {}
                override fun onError(e: Int) { listening.value = false; level.value = 0f; deliver(partial.value) }
                override fun onResults(r: Bundle?) {
                    listening.value = false; level.value = 0f
                    deliver(r?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull() ?: partial.value)
                }
                override fun onPartialResults(r: Bundle?) {
                    r?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.let { partial.value = it }
                }
                override fun onEvent(t: Int, p: Bundle?) {}
            })
            startListening(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, lang)
                putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
            })
        }
        listening.value = true
    }

    override fun stopListening() { recognizer?.stopListening() }

    override fun speak(text: String) {
        if (!ttsReady) return
        tts.language = Locale.forLanguageTag(lang)
        tts.speak(text, TextToSpeech.QUEUE_FLUSH, null, "aide")
    }

    override fun stopSpeaking() { tts.stop(); speaking.value = false }

    fun destroy() { recognizer?.destroy(); tts.shutdown() }
}
