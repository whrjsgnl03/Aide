package app.aide.mobile.ui

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.FileProvider
import app.aide.mobile.data.ConnState
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

fun hhmm(t: Long): String = SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(t))

fun canShowScreen(s: ConnState) = s is ConnState.Connected && s.macOnline && s.screen

fun phaseText(p: String?) = when (p) {
    "looking" -> T("보는 중…", "Looking…")
    "working" -> T("하는 중…", "Working…")
    else -> T("생각 중…", "Thinking…")
}

/** 위 상태 한 줄: 연결됨 / 연결 중 / 맥이 잠듦(마지막 연결 시각) */
@Composable
fun StatusLine(state: ConnState, modifier: Modifier = Modifier) {
    val (dot, text, tag) = when (state) {
        is ConnState.Connected ->
            if (state.macOnline) Triple(Ink.ok, T("맥과 연결됨", "Connected to your Mac"), "statusLine")
            else Triple(Ink.warn, T("맥이 잠들었거나 꺼져 있어요", "Your Mac is asleep or off") +
                (state.macLastSeen?.let { T(" · 마지막 연결 ", " · last seen ") + hhmm(it) } ?: ""), "offlineBanner")
        ConnState.Connecting -> Triple(Ink.faint, T("연결하는 중…", "Connecting…"), "statusLine")
        else -> Triple(Ink.bad, T("연결 안 됨", "Not connected"), "statusLine")
    }
    Row(modifier.testTag(tag), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(7.dp).clip(CircleShape).background(dot))
        Spacer(Modifier.width(8.dp))
        Text(text, color = Ink.soft, fontSize = 13.sp)
    }
}

/** 테두리만 있는 알약 버튼 (아이콘 카드 없이) */
@Composable
fun Pill(text: String, modifier: Modifier = Modifier, enabled: Boolean = true, filled: Boolean = false, onClick: () -> Unit) {
    val shape = RoundedCornerShape(50)
    Box(modifier
        .semantics { if (!enabled) disabled() }
        .clip(shape)
        .then(if (filled) Modifier.background(Ink.flow) else Modifier.border(1.dp, Ink.line.copy(alpha = 0.25f), shape))
        .clickable(enabled = enabled, onClick = onClick)
        .alpha(if (enabled) 1f else 0.4f)
        .padding(horizontal = 18.dp, vertical = 11.dp), contentAlignment = Alignment.Center) {
        Text(text, color = if (filled) Ink.bg else Ink.text, fontSize = 14.sp, fontWeight = FontWeight.Medium)
    }
}

fun fileUri(ctx: Context, f: File) = FileProvider.getUriForFile(ctx, "${ctx.packageName}.files", f)

fun openFile(ctx: Context, f: File, mime: String?) {
    val i = Intent(Intent.ACTION_VIEW).setDataAndType(fileUri(ctx, f), mime ?: "*/*")
        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
    try { ctx.startActivity(i) } catch (_: ActivityNotFoundException) { shareFile(ctx, f, mime) }
}

fun shareFile(ctx: Context, f: File, mime: String?) {
    val i = Intent(Intent.ACTION_SEND).setType(mime ?: "*/*").putExtra(Intent.EXTRA_STREAM, fileUri(ctx, f))
        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    ctx.startActivity(Intent.createChooser(i, f.name).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
}
