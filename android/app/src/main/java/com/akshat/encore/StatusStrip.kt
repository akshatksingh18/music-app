package com.akshat.encore

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.*
import androidx.compose.material.icons.outlined.DownloadForOffline
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.*
import java.time.*
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import kotlinx.coroutines.*

class Strip(val title: String, val detail: String, val action: String?, val run: () -> Unit)

/** What is wrong with the connection or the page, if anything. */
@Composable
fun strip(): Strip? = when {
    !Downloads.online -> if (Downloads.count == 0) Strip("No internet connection", "Music and pages come back when it does.", null) {} else Strip("No internet connection", "Your downloads still play.", "Downloads") { Ui.open(Route.More("Downloads")) }
    Downloads.offlineMode -> Strip("Offline mode", "Only downloads play; downloading is paused.", "Turn off") { Downloads.changeOffline(false) }
    Page.problem != null -> Strip("YouTube Music did not load", Page.problem ?: "", "Try again") { Page.reload() }
    else -> null
}

@Composable
fun StatusStrip(strip: Strip) = Row(Modifier.fillMaxWidth().background(Look.sheet).statusBarsPadding().padding(horizontal = 16.dp, vertical = 8.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
    Icon(Icons.Rounded.WifiOff, null, Modifier.size(20.dp), Color(0xFFFF9F0A))
    Column(Modifier.weight(1f)) { Words(strip.title, 15, FontWeight.Bold); Words(strip.detail, 12, color = Look.dim) }
    strip.action?.let { Words(it, 14, FontWeight.Medium, modifier = Modifier.clip(CircleShape).background(Look.chip).tap(action = strip.run).padding(horizontal = 12.dp, vertical = 6.dp)) }
}
