package app.aide.mobile.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** 잠긴 화면. 뜨자마자 지문·화면 잠금 확인을 한 번 띄운다. */
@Composable
fun LockScreen(unlock: () -> Unit) {
    LaunchedEffect(Unit) { unlock() }
    Column(Modifier.fillMaxSize().background(Ink.bg).testTag("lockScreen"), horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center) {
        Companion(Modifier.size(110.dp), active = false, level = 0f)
        Spacer(Modifier.height(24.dp))
        Text(T("Aide 가 잠겨 있어요", "Aide is locked"), color = Ink.text, fontSize = 20.sp)
        Spacer(Modifier.height(20.dp))
        Pill(T("잠금 풀기", "Unlock"), filled = true) { unlock() }
    }
}
