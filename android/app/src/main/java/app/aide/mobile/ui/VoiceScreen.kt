package app.aide.mobile.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.aide.mobile.data.ConnState
import app.aide.mobile.data.Remote

/** B 화면 (처음 화면): 컴패니언을 길게 눌러 말하기. 위로 밀면 대화. */
@Composable
fun VoiceScreen(remote: Remote, voice: Voice, update: String? = null, onUpdate: () -> Unit = {}, onOpenChat: (keyboard: Boolean) -> Unit) {
    val state by remote.state.collectAsState()
    val chat by remote.chat.collectAsState()
    val listening by voice.listening.collectAsState()
    val speaking by voice.speaking.collectAsState()
    val level by voice.level.collectAsState()
    val partial by voice.partial.collectAsState()
    val pending = chat.lastOrNull { it.role == "assistant" && !it.done }
    val last = chat.lastOrNull { it.role == "assistant" && it.done && (it.text.isNotBlank() || it.file != null) }
    var dragged = 0f

    Column(
        Modifier.fillMaxSize().background(Ink.bg).testTag("voiceScreen")
            .pointerInput(Unit) {
                detectVerticalDragGestures(onDragStart = { dragged = 0f }) { _, dy ->
                    dragged += dy
                    if (dragged < -80.dp.toPx()) { dragged = 0f; onOpenChat(false) }
                }
            }
            .safeDrawingPadding().padding(horizontal = 24.dp, vertical = 16.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        StatusLine(state, Modifier.fillMaxWidth())
        if (update != null) {
            Spacer(Modifier.height(10.dp))
            Pill(T("새 버전 $update · 업데이트", "New version $update · Update"), Modifier.fillMaxWidth(), filled = true, onClick = onUpdate)
        }
        Spacer(Modifier.weight(1f))
        Companion(
            Modifier.size(190.dp).testTag("companion").holdToTalk(voice, onText = { remote.ask(it, spoken = true) }),
            active = listening || speaking, level = if (speaking) 0.6f else level, busy = pending != null,
        )
        Spacer(Modifier.height(22.dp))
        val line = when {
            listening -> partial.ifBlank { T("듣고 있어요…", "Listening…") }
            pending != null -> pending.text.ifBlank { phaseText(pending.phase) }
            state is ConnState.Connected && !(state as ConnState.Connected).macOnline -> T("맥이 깨어나면 다시 물어봐 주세요", "Ask again when your Mac wakes up")
            else -> T("길게 누른 채 말하세요", "Press and hold, then talk")
        }
        Text(line, color = if (listening || pending != null) Ink.text else Ink.soft, fontSize = 17.sp, textAlign = TextAlign.Center,
            maxLines = 4, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(horizontal = 8.dp).height(96.dp))
        Spacer(Modifier.weight(1f))
        if (last != null) {
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(Ink.card)
                .clickable { onOpenChat(false) }.padding(16.dp)) {
                Text(T("방금 끝난 일", "Just finished"), color = Ink.faint, fontSize = 12.sp)
                Spacer(Modifier.height(6.dp))
                Text(last.file?.let { "📎 " + it.name + (if (last.text.isNotBlank()) " — " + last.text else "") } ?: last.text,
                    color = Ink.text, fontSize = 15.sp, maxLines = 3, overflow = TextOverflow.Ellipsis)
            }
            Spacer(Modifier.height(14.dp))
        }
        Text(T("↑ 위로 밀면 대화", "↑ Swipe up for chat"), color = Ink.faint, fontSize = 12.sp)
        Spacer(Modifier.height(12.dp))
        val screenOk = canShowScreen(state)
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Pill(T("맥 화면 보기", "See Mac screen"), Modifier.weight(1f).testTag("screenButton"), enabled = screenOk) {
                remote.requestScreenshot(); onOpenChat(false)
            }
            Pill(T("글로 쓰기", "Type"), Modifier.weight(1f)) { onOpenChat(true) }
        }
        val s = state
        if (s is ConnState.Connected && s.macOnline && !s.screen) {
            Spacer(Modifier.height(8.dp))
            Text(T("맥 뚜껑이 닫혀 있어 화면이 없어요. 파일 일은 할 수 있어요.", "The Mac's lid is closed — no screen, but files still work."),
                color = Ink.faint, fontSize = 12.sp, textAlign = TextAlign.Center)
        }
    }
}
