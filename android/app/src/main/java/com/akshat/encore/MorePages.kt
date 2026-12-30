package com.akshat.encore

import androidx.activity.compose.BackHandler
import androidx.compose.animation.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.*
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.*
import androidx.compose.ui.focus.*
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.*
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.*
import androidx.compose.foundation.gestures.*
import kotlinx.coroutines.*
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit

@Composable
fun ColumnScope.History() {
    val zone = ZoneId.systemDefault()
    val days = remember(Store.history) { Store.history.take(500).groupBy { it.at.atZone(zone).toLocalDate() } }
    LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
        if (days.isEmpty()) item { Words("Songs you play show here.", 14, color = Look.dim, modifier = Modifier.padding(vertical = 30.dp)) }
        for ((day, plays) in days) {
            item { Header(when (day) { LocalDate.now() -> "Today"; LocalDate.now().minusDays(1) -> "Yesterday"; else -> day.format(DateTimeFormatter.ofPattern("EEEE, d MMMM")) }) }
            items(plays) { play -> ItemRow(play.item) { Player.play(play.item, "Listening history") } }
        }
    }
}

@Composable
fun ColumnScope.Stats() {
    var days by rememberSaveable { mutableIntStateOf(30) }
    val plays = remember(days, Store.history) { Instant.now().minus(days.toLong(), ChronoUnit.DAYS).let { from -> Store.history.filter { it.at >= from } } }
    val songs = remember(plays) { Mixes.counted(plays).take(25) }
    val artists = remember(plays) { Mixes.topArtists(plays).take(10) }
    Row(Modifier.padding(horizontal = 16.dp, vertical = 4.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        for ((title, span) in listOf("7 days" to 7, "30 days" to 30, "90 days" to 90)) Pill(title, days == span) { days = span }
    }
    LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
        item {
            Row(Modifier.padding(top = 12.dp).fillMaxWidth().clip(RoundedCornerShape(8.dp)).background(Hues.tile(168.0)).padding(16.dp)) {
                for ((number, name) in listOf(Mixes.minutes(plays) to "minutes", plays.size to "plays", plays.map { it.item.artist }.distinct().size to "artists")) Column(Modifier.weight(1f)) {
                    Words("$number", 26, FontWeight.Bold); Words(name, 13, color = Look.onTile)
                }
            }
        }
        if (artists.isNotEmpty()) item {
            Header("Top artists")
            Side(artists) { (name, played) ->
                val id = played.firstNotNullOfOrNull { it.item.artistId }
                Column(Modifier.width(110.dp).tap { if (id != null) Ui.open(Route.ArtistPage(Item(Kind.artist, name, browseId = id))) }, horizontalAlignment = Alignment.CenterHorizontally) {
                    Cover(played.first().item.thumbnail, 110.dp, round = true)
                    Words(name, 13, FontWeight.Bold, modifier = Modifier.padding(top = 8.dp)); Words("${played.size} plays", 12, color = Look.dim)
                }
            }
        }
        if (songs.isNotEmpty()) item { Header("Top songs", "Play all") { Player.play(songs.map { it.first }, 0, "Your top songs") } }
        itemsIndexed(songs) { index, (song, count) -> ItemRow(song, number = index + 1, trailing = { Words("$count×", 13, color = Look.dim) }) { Player.play(songs.map { it.first }, index, "Your top songs") } }
        if (songs.isEmpty()) item { Words("Play some music and your top songs and artists show here.", 14, color = Look.dim, lines = 3, modifier = Modifier.padding(vertical = 30.dp)) }
    }
}

@Composable
fun ColumnScope.Settings() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val save = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { to: Uri? ->
        if (to != null) scope.launch {
            val done = withContext(Dispatchers.IO) { runCatching { context.contentResolver.openOutputStream(to, "wt")!!.use { it.write(Store.backup().toByteArray()) } }.isSuccess }
            Notice.show(if (done) "Backup saved" else "The backup was not saved")
        }
    }
    val open = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { from: Uri? ->
        if (from != null) scope.launch {
            val text = withContext(Dispatchers.IO) { runCatching { context.contentResolver.openInputStream(from)!!.use { it.readBytes().decodeToString() } }.getOrDefault("") }
            Notice.show(runCatching { Store.restore(text) }.getOrElse { it.message ?: "That file did not open." })
        }
    }
    Column(Modifier.verticalScroll(rememberScrollState()).padding(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
        Header("Account")
        SettingRow(if (Player.loggedIn) "Signed in to YouTube Music" else "Sign in to YouTube Music", if (Player.loggedIn) "Opens the page, where you can switch or sign out" else "Use the spare account, never the main one") { Ui.page = true }
        Header("Playing")
        SettingRow("Keep playing in the background", "Open the battery settings and choose Unrestricted, so Android does not stop the music") {
            runCatching { context.startActivity(android.content.Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}"))) }
        }
        Header("Lyrics and search")
        Switched("Synced lyrics", "Asks LRCLIB, a free lyrics site, with the song's title and artist only", "syncedLyrics")
        Switched("Remember searches", "Keeps your last ten on this phone", "rememberSearches")
        Header("Your library")
        SettingRow("Save a backup", "Likes, playlists and history in one file, which the iPhone app reads too") { save.launch("Encore library.json") }
        SettingRow("Restore a backup", "Adds a backup from this app or the iPhone app; nothing here is lost") { open.launch(arrayOf("application/json", "text/*", "application/octet-stream")) }
        SettingRow("Clear listening history", "Stats and mixes start again") { Ui.asking = Ui.Asking("Clear listening history?", "Your ${Store.history.size} plays, stats and mixes go. This cannot be undone.", "Clear") { Store.clearHistory() } }
        Header("About")
        Words("Encore ${BuildInfo.version} for Android", 13, color = Look.dim)
    }
}

@Composable
private fun SettingRow(title: String, detail: String, action: () -> Unit) = Column(Modifier.fillMaxWidth().tap(action = action).padding(vertical = 10.dp)) {
    Words(title, 16); Words(detail, 13, color = Look.dim, lines = 3)
}

@Composable
private fun Switched(title: String, detail: String, key: String) {
    var on by remember { mutableStateOf(Encore.prefs.getBoolean(key, true)) }
    fun turn() { on = !on; Encore.prefs.edit().putBoolean(key, on).apply() }
    Row(Modifier.fillMaxWidth().tap { turn() }.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f).padding(end = 12.dp)) { Words(title, 16); Words(detail, 13, color = Look.dim, lines = 3) }
        Switch(on, { turn() }, colors = SwitchDefaults.colors(checkedTrackColor = Look.accent, checkedThumbColor = Color.Black))
    }
}
