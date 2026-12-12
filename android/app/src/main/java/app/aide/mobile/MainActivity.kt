package app.aide.mobile

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Text
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import app.aide.mobile.data.ConnState
import app.aide.mobile.ui.Ink
import app.aide.mobile.ui.PairScreen

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val repo = (application as AideApp).repo
        setContent {
            val state by repo.state.collectAsState()
            when (state) {
                ConnState.Unpaired, ConnState.NeedsRepair -> PairScreen(state == ConnState.NeedsRepair) { repo.pair(it) }
                else -> Box(Modifier.fillMaxSize().background(Ink.bg)) { Text(state.toString(), color = Ink.text) }
            }
        }
    }
}
