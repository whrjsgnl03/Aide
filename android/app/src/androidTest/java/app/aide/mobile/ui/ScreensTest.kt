package app.aide.mobile.ui

import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.aide.mobile.data.ChatItem
import app.aide.mobile.data.ConnState
import app.aide.mobile.data.Received
import app.aide.mobile.data.Remote
import app.aide.mobile.protocol.Pairing
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@RunWith(AndroidJUnit4::class)
class ScreensTest {
    @get:Rule val rule = createComposeRule()

    class FakeRemote(s: ConnState) : Remote {
        override val state = MutableStateFlow(s)
        override val chat = MutableStateFlow(listOf(ChatItem("m1", "assistant", "보고서 요약 끝났어요", 1L)))
        override val received = MutableSharedFlow<Received>()
        val asked = mutableListOf<String>()
        override fun ask(text: String, spoken: Boolean): String { asked += text; return "q-1" }
        override fun requestScreenshot() = "s-1"
        override fun pair(p: Pairing) {}
        override fun unpair() {}
    }

    private fun show(s: ConnState, locked: Boolean = false) {
        rule.setContent {
            AideRoot(FakeRemote(s), AppPrefs(mutableStateOf(true), mutableStateOf(true)), mutableStateOf(locked), NoVoice, unlock = {})
        }
    }

    @Test fun startsOnVoiceScreen() {
        show(ConnState.Connected(true, null, true))
        rule.onNodeWithTag("voiceScreen").assertExists()
        rule.onNodeWithTag("companion").assertExists()
        rule.onNodeWithText("보고서 요약 끝났어요", substring = true).assertExists()
    }

    @Test fun swipeUpOpensChat() {
        show(ConnState.Connected(true, null, true))
        rule.onNodeWithTag("voiceScreen").performTouchInput { swipeUp() }
        rule.onNodeWithTag("chatScreen").assertExists()
    }

    @Test fun offlineBannerShowsLastSeen() {
        val t = 1796980000000L
        show(ConnState.Connected(false, t, true))
        val hhmm = SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(t))
        rule.onNodeWithTag("offlineBanner").assertExists()
        rule.onNodeWithText(hhmm, substring = true).assertExists()
    }

    @Test fun screenButtonDisabledWithoutScreen() {
        show(ConnState.Connected(true, null, false))
        rule.onNodeWithTag("screenButton").assertIsNotEnabled()
    }

    @Test fun lockShownOnStartWhenEnabled() {
        show(ConnState.Connected(true, null, true), locked = true)
        rule.onNodeWithTag("lockScreen").assertExists()
        rule.onNodeWithTag("voiceScreen").assertDoesNotExist()
    }
}
