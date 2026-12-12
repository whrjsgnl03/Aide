package app.aide.mobile.ui

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import app.aide.mobile.data.ConnState
import app.aide.mobile.data.Received
import app.aide.mobile.data.Remote

@Composable
fun AideRoot(remote: Remote, prefs: AppPrefs, locked: MutableState<Boolean>, voice: Voice, unlock: () -> Unit,
             update: String? = null, onUpdate: () -> Unit = {}) {
    if (locked.value) { LockScreen(unlock); return }
    val state by remote.state.collectAsState()
    LaunchedEffect(remote) {
        remote.received.collect { r -> if (r is Received.Answer && r.spoken && prefs.speak.value) voice.speak(r.text) }
    }
    if (state == ConnState.Unpaired || state == ConnState.NeedsRepair) {
        PairScreen(state == ConnState.NeedsRepair) { remote.pair(it) }
        return
    }
    var page by remember { mutableStateOf(0) }   // 0 = B 음성, 1 = A 대화
    var keyboard by remember { mutableStateOf(false) }
    AnimatedContent(page, transitionSpec = {
        if (targetState > initialState) slideInVertically { it } togetherWith slideOutVertically { -it / 3 }
        else slideInVertically { -it / 3 } togetherWith slideOutVertically { it }
    }, label = "page") { p ->
        if (p == 0) VoiceScreen(remote, voice, update, onUpdate) { kb -> keyboard = kb; page = 1 }
        else ChatScreen(remote, voice, prefs, keyboard) { page = 0; keyboard = false }
    }
}
