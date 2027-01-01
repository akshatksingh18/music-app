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

@Composable
fun ImportPage() = Titled("Import from Spotify", { Words("Done", 16, FontWeight.Bold, Look.accent, modifier = Modifier.tap { Import.clear(); goBack() }.padding(12.dp)) }) {
    Scrolled { if (Import.working || Import.finished) progress() else item { Column { HowTo(); Chosen() } } }
}

@Composable
private fun Step(text: String) = Text(
    buildAnnotatedString { text.split("**").forEachIndexed { at, part -> if (at % 2 == 1) { pushStyle(SpanStyle(fontWeight = FontWeight.Bold)); append(part); pop() } else append(part) } },
    Modifier.padding(horizontal = 16.dp, vertical = 10.dp), Color.White, 16.sp, lineHeight = 21.sp,
)

@Composable
private fun HowTo() = Panel("Get your Spotify data", "The files are read on this phone. Each song is looked up on YouTube Music by its title and artist; nothing is sent to Spotify. A CSV or M3U file becomes a playlist named after it.") {
    Step("1. On spotify.com, open Account → Privacy settings and request **Account data**.")
    Step("2. Spotify emails a link in a few days. Download the zip on this phone; it can be chosen as it is.")
    Step("3. Choose **YourLibrary.json** (liked songs), the **Playlist** files and, for your listening history, every **StreamingHistory** file (or the extended history's **Streaming_History_Audio** files) at once.")
    Step("Or choose **CSV** playlists (Exportify's Spotify playlists, another app's export or this app's Export as CSV: a Title or Track Name column, and Artist if there is one) or **M3U** playlists from another player.")
}

@Composable
private fun Chosen() {
    Panel {
        PressRow("Choose files") { Files.openMany(arrayOf("*/*")) { Import.read(it) } }
        for (name in Import.files) NoteRow(name)
        Import.problem?.let { NoteRow(it, Look.warn) }
    }
    val found = Import.found ?: return
    val count = found.lists.sumOf { it.tracks.size }
    if (count == 0 && found.heard.isEmpty()) return
    Panel("Found", "Liked songs join Liked songs here; each playlist becomes a playlist on this phone. Listening history fills Stats, Months and Your year (plays under 30 seconds and podcasts are left out; importing it again replaces it). It takes about a third of a second per song looked up and keeps going if you close this screen.") {
        ValueRow("Liked songs", "${found.lists.filter { it.likes }.sumOf { it.tracks.size }}")
        for (list in found.lists.filter { !it.likes }) ValueRow(list.name, "${list.tracks.size}")
        if (found.heard.isNotEmpty()) ValueRow("Listening history", "${Listening.grouped(found.heard.size)} plays")
        PressRow(if (found.heard.isEmpty()) "Import $count songs" else if (count == 0) "Import listening history" else "Import $count songs and history") { Import.start() }
    }
}

private fun LazyListScope.progress() {
    item {
        Panel(if (Import.finished) (if (Import.stopped) "Stopped" else "Done") else "Importing") {
            Box(Modifier.padding(16.dp)) { DoneBar(if (Import.total == 0) 1f else Import.done.toFloat() / Import.total) }
            ValueRow("Looked up", "${Import.done} of ${Import.total}"); ValueRow("Found on YouTube Music", "${Import.matched}")
            if (Import.plays > 0) ValueRow("Listening history", "${Listening.grouped(Import.plays)} plays in ${Import.months} months")
            if (Import.finished) { ValueRow("Added to liked songs", "${Import.liked}"); ValueRow("Playlists made", "${Import.made}") }
            else if (Import.stopped) NoteRow("Stopping… songs found so far are kept.")
            else PressRow("Stop", true) { Import.stop() }
        }
    }
    if (Import.finished && Import.missing.isNotEmpty()) {
        item { Words("Not found (${Import.missing.size})", 15, FontWeight.Bold, Look.dim, modifier = Modifier.padding(start = 16.dp, top = 24.dp, bottom = 8.dp)) }
        items(Import.missing.take(200)) { Words(listOf(it.title, it.artist).filter { one -> one.isNotEmpty() }.joinToString(" – "), 13, modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp)) }
        item { Words("Search for these by hand if you want them.", 13, color = Look.dim, modifier = Modifier.padding(16.dp)) }
    }
}
