package app.aide.mobile.ui

import android.graphics.BitmapFactory
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import app.aide.mobile.data.ChatItem
import app.aide.mobile.data.Remote
import java.io.File

/** A 화면: 대화 목록 + 입력. 아래로 밀거나 뒤로 가기 = B. */
@Composable
fun ChatScreen(remote: Remote, voice: Voice, prefs: AppPrefs, keyboard: Boolean, onBack: () -> Unit) {
    val state by remote.state.collectAsState()
    val chat by remote.chat.collectAsState()
    val listening by voice.listening.collectAsState()
    val partial by voice.partial.collectAsState()
    var input by remember { mutableStateOf("") }
    var menu by remember { mutableStateOf(false) }
    var zoom by remember { mutableStateOf<ChatItem?>(null) }
    val list = rememberLazyListState()
    val focus = remember { FocusRequester() }
    BackHandler(onBack = onBack)
    LaunchedEffect(chat.size, chat.lastOrNull()?.text) { if (chat.isNotEmpty()) list.animateScrollToItem(chat.size - 1) }
    LaunchedEffect(keyboard) { if (keyboard) runCatching { focus.requestFocus() } }

    Column(Modifier.fillMaxSize().background(Ink.bg).testTag("chatScreen").safeDrawingPadding().imePadding()) {
        var dragged by remember { mutableFloatStateOf(0f) }
        Row(Modifier.fillMaxWidth().pointerInput(Unit) {
            detectVerticalDragGestures(onDragStart = { dragged = 0f }) { _, dy ->
                dragged += dy; if (dragged > 80.dp.toPx()) { dragged = 0f; onBack() }
            }
        }.padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            Text("↓", color = Ink.soft, fontSize = 20.sp, modifier = Modifier.combinedClickableCompat(onBack).padding(end = 12.dp))
            Column(Modifier.weight(1f)) {
                Text("Aide", color = Ink.text, fontSize = 18.sp)
                StatusLine(state)
            }
            Pill(T("화면", "Screen"), Modifier.testTag("chatScreenButton"), enabled = canShowScreen(state)) { remote.requestScreenshot() }
            Box {
                Text("⋯", color = Ink.soft, fontSize = 22.sp, modifier = Modifier.combinedClickableCompat { menu = true }.padding(start = 14.dp, end = 4.dp))
                DropdownMenu(menu, { menu = false }) {
                    DropdownMenuItem({ Text((if (prefs.speak.value) "✓ " else "   ") + T("답 읽어 주기", "Read answers aloud")) },
                        { prefs.speak.value = !prefs.speak.value; prefs.save(prefs) })
                    DropdownMenuItem({ Text((if (prefs.lock.value) "✓ " else "   ") + T("앱 잠금 (지문·화면 잠금)", "App lock (biometric)")) },
                        { prefs.lock.value = !prefs.lock.value; prefs.save(prefs) })
                    DropdownMenuItem({ Text(T("맥과 연결 끊기", "Unpair from Mac"), color = Ink.bad) }, { menu = false; remote.unpair() })
                }
            }
        }
        LazyColumn(Modifier.weight(1f).fillMaxWidth(), state = list, verticalArrangement = Arrangement.spacedBy(10.dp),
            contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp)) {
            items(chat, key = { it.id }) { item -> ChatRow(item) { zoom = it } }
        }
        if (listening) Text(partial.ifBlank { T("듣고 있어요…", "Listening…") }, color = Ink.soft, fontSize = 14.sp,
            modifier = Modifier.padding(horizontal = 20.dp, vertical = 4.dp))
        Row(Modifier.fillMaxWidth().padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
            fun send() { val t = input.trim(); if (t.isNotEmpty()) { remote.ask(t, spoken = false); input = "" } }
            Box(Modifier.weight(1f).clip(RoundedCornerShape(22.dp)).background(Ink.card).padding(horizontal = 16.dp, vertical = 12.dp)) {
                if (input.isEmpty()) Text(T("맥에게 시킬 일을 쓰세요", "Tell your Mac what to do"), color = Ink.faint, fontSize = 15.sp)
                BasicTextField(input, { v -> if (v.endsWith("\n") && !input.endsWith("\n")) { input = v.trimEnd('\n'); send() } else input = v }, Modifier.fillMaxWidth().focusRequester(focus).testTag("input"),
                    textStyle = TextStyle(color = Ink.text, fontSize = 15.sp), cursorBrush = SolidColor(Ink.teal), maxLines = 5,
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send), keyboardActions = KeyboardActions(onSend = { send() }))
            }
            Spacer(Modifier.size(8.dp))
            if (input.isBlank()) {
                Companion(Modifier.size(44.dp).holdToTalk(voice, onText = { remote.ask(it, spoken = true) }), active = listening,
                    level = voice.level.collectAsState().value)
            } else Pill(T("보내기", "Send"), filled = true) { send() }
        }
    }
    zoom?.let { z -> ImageViewer(z) { zoom = null } }
}

@Composable
private fun Modifier.combinedClickableCompat(onClick: () -> Unit) = pointerInput(onClick) { detectTapGestures { onClick() } }

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun ChatRow(item: ChatItem, onZoom: (ChatItem) -> Unit) {
    val ctx = LocalContext.current
    val mine = item.role == "user"
    Row(Modifier.fillMaxWidth(), horizontalArrangement = if (mine) Arrangement.End else Arrangement.Start) {
        Column(Modifier.widthIn(max = 300.dp).clip(RoundedCornerShape(18.dp))
            .background(if (mine) Ink.violet.copy(alpha = 0.28f) else Ink.card).padding(horizontal = 14.dp, vertical = 10.dp)) {
            val f = item.file
            if (f != null && item.mime?.startsWith("image/") == true) {
                val bmp = remember(f) { decodeSampled(f, 900) }
                if (bmp != null) Image(bmp.asImageBitmap(), f.name, Modifier.fillMaxWidth().heightIn(max = 360.dp).clip(RoundedCornerShape(12.dp))
                    .combinedClickable(onClick = { onZoom(item) }, onLongClick = { shareFile(ctx, f, item.mime) }), contentScale = ContentScale.Fit)
            } else if (f != null) {
                Column(Modifier.combinedClickable(onClick = { openFile(ctx, f, item.mime) }, onLongClick = { shareFile(ctx, f, item.mime) })) {
                    Text("📎 " + f.name, color = Ink.text, fontSize = 15.sp)
                    Text("%.1f MB · ".format(f.length() / 1048576.0) + T("눌러서 열기 · 길게 눌러 공유", "tap to open · hold to share"),
                        color = Ink.faint, fontSize = 12.sp)
                }
            }
            if (!item.done && item.text.isBlank()) Text(phaseText(item.phase), color = Ink.soft, fontSize = 15.sp)
            if (item.text.isNotBlank()) Text(item.text, color = if (item.error) Ink.warn else Ink.text, fontSize = 15.sp, lineHeight = 21.sp,
                modifier = if (f != null) Modifier.padding(top = 6.dp) else Modifier)
        }
    }
}

private fun decodeSampled(f: File, max: Int): android.graphics.Bitmap? {
    val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeFile(f.path, o)
    var s = 1; while (o.outWidth / s > max * 2 || o.outHeight / s > max * 2) s *= 2
    return BitmapFactory.decodeFile(f.path, BitmapFactory.Options().apply { inSampleSize = s })
}

@Composable
private fun ImageViewer(item: ChatItem, onClose: () -> Unit) {
    val f = item.file ?: return
    val ctx = LocalContext.current
    val bmp = remember(f) { decodeSampled(f, 2400) } ?: return
    var scale by remember { mutableFloatStateOf(1f) }
    var off by remember { mutableStateOf(Offset.Zero) }
    Dialog(onClose, DialogProperties(usePlatformDefaultWidth = false)) {
        Box(Modifier.fillMaxSize().background(Ink.bg)) {
            Image(bmp.asImageBitmap(), f.name, Modifier.fillMaxSize()
                .pointerInput(Unit) { detectTransformGestures { _, pan, z, _ -> scale = (scale * z).coerceIn(1f, 6f); off += pan } }
                .pointerInput(Unit) { detectTapGestures(onDoubleTap = { scale = 1f; off = Offset.Zero }) }
                .graphicsLayer { scaleX = scale; scaleY = scale; translationX = off.x; translationY = off.y }, contentScale = ContentScale.Fit)
            Row(Modifier.align(Alignment.TopEnd).safeDrawingPadding().padding(12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Pill(T("공유", "Share")) { shareFile(ctx, f, item.mime) }
                Pill(T("닫기", "Close")) { onClose() }
            }
        }
    }
}
