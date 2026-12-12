package app.aide.mobile.ui

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.keyframes
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.rotate
import kotlin.math.max
import kotlin.math.sin

/** 맥 Aide 컴패니언과 같은 모습: 둥근 어두운 유리 + 도는 청록·보라·분홍 테두리 + 두 눈 (듣기·말하기 땐 소리 막대) */
@Composable
fun Companion(modifier: Modifier, active: Boolean, level: Float, busy: Boolean = false) {
    val t = rememberInfiniteTransition(label = "c")
    val angle by t.animateFloat(0f, 360f, infiniteRepeatable(tween(if (busy) 2200 else 6000, easing = LinearEasing)), label = "a")
    val blink by t.animateFloat(1f, 1f, infiniteRepeatable(keyframes {
        durationMillis = 4200; 1f at 3900; 0.1f at 4000; 1f at 4120
    }, RepeatMode.Restart), label = "b")
    val wave by t.animateFloat(0f, 6.283f, infiniteRepeatable(tween(900, easing = LinearEasing)), label = "w")
    val bob by t.animateFloat(-1f, 1f, infiniteRepeatable(tween(2400), RepeatMode.Reverse), label = "o")

    Canvas(modifier) {
        val s = size.minDimension
        val top = Offset((size.width - s) / 2, (size.height - s) / 2 + bob * s * 0.02f)
        val r = s * 0.30f
        val outer = Path().apply { addRoundRect(RoundRect(top.x, top.y, top.x + s, top.y + s, CornerRadius(r))) }
        clipPath(outer) {
            rotate(angle, Offset(top.x + s / 2, top.y + s / 2)) {
                drawCircle(Brush.sweepGradient(listOf(Ink.teal, Ink.violet, Ink.pink, Ink.teal), Offset(top.x + s / 2, top.y + s / 2)),
                    radius = s, center = Offset(top.x + s / 2, top.y + s / 2))
            }
        }
        val b = s * 0.035f
        drawRoundRect(Color(0xFF101016), Offset(top.x + b, top.y + b), Size(s - 2 * b, s - 2 * b), CornerRadius(r - b))
        // 위쪽 반사광
        drawRoundRect(Brush.verticalGradient(listOf(Color(0x22FFFFFF), Color.Transparent), top.y + b, top.y + s * 0.5f),
            Offset(top.x + b, top.y + b), Size(s - 2 * b, s * 0.45f), CornerRadius(r - b))

        val cx = top.x + s / 2
        val eyeY = top.y + s * (if (active) 0.40f else 0.47f)
        val ew = s * 0.085f; val eh = s * 0.16f * blink
        for (dx in listOf(-0.15f, 0.15f)) {
            drawRoundRect(Color(0xFFEFF6FF), Offset(cx + dx * s - ew / 2, eyeY - eh / 2), Size(ew, max(eh, s * 0.012f)), CornerRadius(ew / 2))
        }
        if (active) {
            val bw = s * 0.045f; val gap = s * 0.035f
            val x0 = cx - (5 * bw + 4 * gap) / 2
            for (i in 0 until 5) {
                val shape = listOf(0.5f, 0.8f, 1f, 0.8f, 0.5f)[i]
                val h = s * (0.04f + 0.16f * shape * (0.25f + level * 0.75f) * (0.6f + 0.4f * sin(wave + i)))
                drawRoundRect(Brush.verticalGradient(listOf(Ink.teal, Ink.pink)), Offset(x0 + i * (bw + gap), top.y + s * 0.68f - h / 2),
                    Size(bw, h), CornerRadius(bw / 2))
            }
        }
    }
}
