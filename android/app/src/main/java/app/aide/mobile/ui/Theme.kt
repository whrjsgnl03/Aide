package app.aide.mobile.ui

import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import java.util.Locale

/** 맥 Aide 와 같은 색: 검정 + 청록→보라→분홍 */
object Ink {
    val bg = Color(0xFF07070A)
    val card = Color(0xFF15151B)
    val line = Color(0x14FFFFFF)
    val text = Color(0xFFF2F2F5)
    val soft = Color(0x9EFFFFFF)
    val faint = Color(0x61FFFFFF)
    val teal = Color(0xFF54CCDB)
    val violet = Color(0xFF8F78F5)
    val pink = Color(0xFFF585C2)
    val ok = Color(0xFF5CD68F)
    val warn = Color(0xFFFFB859)
    val bad = Color(0xFFFF6B6B)
    val flow = Brush.linearGradient(listOf(teal, violet, pink))
}

/** 한국어 기기면 한국어, 아니면 영어 */
fun T(ko: String, en: String) = if (Locale.getDefault().language == "ko") ko else en
