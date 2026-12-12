package app.aide.mobile.ui

import android.Manifest
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.ContextCompat

/** 0.35초 넘게 누르고 있으면 듣기, 떼면 멈춤. 짧게 누르면 onTap. */
@Composable
fun Modifier.holdToTalk(voice: Voice, onText: (String) -> Unit, onTap: () -> Unit = {}): Modifier {
    val ctx = LocalContext.current
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {}
    val start = remember(voice) {
        {
            if (ContextCompat.checkSelfPermission(ctx, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                ask.launch(Manifest.permission.RECORD_AUDIO); false
            } else { voice.startListening(onText); true }
        }
    }
    return pointerInput(voice) {
        awaitEachGesture {
            awaitFirstDown()
            var ended = false
            withTimeoutOrNull(350) { waitForUpOrCancellation(); ended = true }
            if (ended) { onTap(); return@awaitEachGesture }
            val listening = start()
            waitForUpOrCancellation()
            if (listening) voice.stopListening()
        }
    }
}
