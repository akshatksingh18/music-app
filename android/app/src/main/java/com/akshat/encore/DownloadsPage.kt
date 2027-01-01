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

private val downloadSorts = listOf("Recently downloaded", "Title", "Artist", "Album", "Most played", "Recently played")

@Composable
fun DownloadsPage() {
    var lists by rememberSaveable { mutableStateOf(true) }
    var find by rememberSaveable { mutableStateOf("") }
    var sort by rememberSaveable { mutableStateOf(downloadSorts[0]) }
    val groups = rememberOffline()
    val songs = remember(Downloads.saved, find, sort, Store.history) {
        val found = Downloads.saved.map { it.item }.let { if (find.isBlank()) it else Rules.find(it, find) }
        when (sort) {
            "Title" -> found.sortedBy { Item.plain(it.title) }; "Artist" -> found.sortedBy { Item.plain(it.artist) }; "Album" -> found.sortedBy { Item.plain(it.album) }
            "Most played" -> { val counts = Store.history.groupingBy { it.item.videoId }.eachCount(); found.sortedByDescending { counts[it.videoId] ?: 0 } }
            "Recently played" -> { val last = Store.history.reversed().associate { it.item.videoId to it.at }; found.sortedByDescending { last[it.videoId] ?: Instant.EPOCH } }
            else -> found
        }
    }
    Titled("Downloads") {
        Scrolled {
            if (Downloads.count > 0) item { Words("${songs(Downloads.count)} ready", 22, FontWeight.Bold, modifier = Modifier.padding(top = 4.dp, bottom = 8.dp)) }
            if (Downloads.active || Downloads.failed.isNotEmpty()) item { Downloading() }
            if (Downloads.count == 0) { item { Nothing(Icons.Outlined.DownloadForOffline, "Nothing downloaded", "Tap Download on a song's menu, an album, a playlist or Liked songs. Downloaded songs play here with no connection.") }; return@Scrolled }
            item { Row(Modifier.padding(bottom = 10.dp)) { Words("${Downloads.size(Downloads.bytes)} on this phone", 13, color = Look.dim, modifier = Modifier.weight(1f)); Words("Storage", 13, color = Look.accent, modifier = Modifier.tap { Ui.open(Route.More("Storage")) }.padding(start = 12.dp)) } }
            item { Segments(listOf("Lists", "Songs"), if (lists) 0 else 1) { lists = it == 0 } }
            item {
                Row(Modifier.padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.weight(1f)) { FindField("Find in downloads", find, 0.dp) { find = it } }
                    IconTap(Icons.Rounded.SwapVert, "Sort") { Ui.choose("Sort", downloadSorts.map { one -> Ui.Choice(one, on = one == sort) { sort = one } }) }
                }
            }
            item { Row(Modifier.padding(bottom = 10.dp).alpha(if (songs.isEmpty()) 0.4f else 1f), Arrangement.spacedBy(10.dp)) { Solid("Play") { Player.play(songs, 0, "Downloads") }; Soft("Shuffle") { Player.shuffle(songs, "Downloads") } } }
            if (lists) { offlineLists(groups, find); item { Header(if (find.isBlank() && sort == downloadSorts[0]) "Recently downloaded" else "Songs") } }
            val few = lists && find.isBlank()
            itemsIndexed(if (few) songs.take(8) else songs) { at, song -> ItemRow(song, seconds = true) { Player.play(songs, at, "Downloads") } }
            if (few && songs.size > 8) item { Words("See all songs", 16, color = Look.accent, modifier = Modifier.tap { lists = false }.padding(vertical = 12.dp)) }
            if (songs.isEmpty()) item { Words("No matching songs.", 16, color = Look.dim, modifier = Modifier.padding(vertical = 20.dp)) }
        }
    }
}

/** What is coming, how far it is, and what stopped it. */
@Composable
private fun Downloading() = Column(Modifier.padding(bottom = 16.dp), Arrangement.spacedBy(8.dp)) {
    var details by rememberSaveable { mutableStateOf(false) }
    val now = Downloads.current; val waiting = Downloads.waiting.filter { it.videoId != now?.videoId }
    if (Downloads.active && !Downloads.paused) StayAwake()
    Row(Modifier.padding(top = 20.dp), Arrangement.spacedBy(20.dp), Alignment.CenterVertically) {
        Words("Downloading", 22, FontWeight.Bold, modifier = Modifier.weight(1f))
        if (Downloads.active) {
            Words(if (Downloads.paused) "Resume" else "Pause", 15, color = Look.accent, modifier = Modifier.tap { Downloads.pause(!Downloads.paused) }.padding(vertical = 8.dp))
            Words("Cancel all", 15, color = Look.warn, modifier = Modifier.tap { Downloads.cancelAll() }.padding(vertical = 8.dp))
        }
    }
    if (Downloads.active) Row(Modifier.tap { details = !details }.padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(if (details) Icons.Rounded.KeyboardArrowUp else Icons.Rounded.KeyboardArrowDown, null, Modifier.size(20.dp), Look.accent)
        Words(if (details) "Hide details" else "${songs(waiting.size + if (now != null) 1 else 0)} remaining · Details", 15, color = Look.accent, modifier = Modifier.padding(start = 6.dp))
    }
    if (now != null) Row(verticalAlignment = Alignment.CenterVertically) {
        Cover(now.thumbnail, 40.dp, 5.dp)
        Column(Modifier.weight(1f).padding(start = 12.dp), Arrangement.spacedBy(6.dp)) { Words(now.title, 16); DoneBar(Downloads.progress.toFloat()) }
        IconTap(Icons.Rounded.Close, "Cancel downloading ${now.title}", Look.dim, 20.dp) { Downloads.cancel(listOfNotNull(now.videoId)) }
    }
    if (details) for (song in waiting.take(100)) Row(verticalAlignment = Alignment.CenterVertically) {
        Words(song.title, 15, modifier = Modifier.weight(1f)); IconTap(Icons.Rounded.Close, "Cancel ${song.title}", Look.dim, 20.dp) { Downloads.cancel(listOfNotNull(song.videoId)) }
    }
    if (waiting.isNotEmpty()) Words("${waiting.size} more waiting", 13, color = Look.dim)
    if (Downloads.active) Downloads.reason.let { Words(it ?: "Downloads run while the app is open; the screen stays on here.", 13, color = if (it == null) Look.dim else Look.accent, lines = 2) }
    if (Downloads.failed.isNotEmpty()) Row(verticalAlignment = Alignment.CenterVertically) { Words("${Downloads.failed.size} did not download", 13, color = Look.dim, modifier = Modifier.weight(1f)); Words("Try again", 15, color = Look.accent, modifier = Modifier.tap { Downloads.retry() }.padding(8.dp)) }
}

@Composable
fun DoneBar(part: Float) = Box(Modifier.fillMaxWidth().height(4.dp).background(Look.chip, CircleShape)) { Box(Modifier.fillMaxWidth(part.coerceIn(0f, 1f)).fillMaxHeight().background(Look.accent, CircleShape)) }

/** What the downloads take, by list, and what has not played lately. */
@Composable
fun StoragePage() = Titled("Storage") {
    val groups = rememberOffline().filter { !it.tags }
    val files = Downloads.saved
    fun size(ids: kotlin.collections.Collection<String?>) = files.filter { it.item.videoId in ids }.let { "${songs(it.size)} · ${Downloads.size(it.sumOf { one -> one.bytes })}" }
    val known = Downloads.lists.map { it.item.listKey }.toSet()
    val lists = groups.filter { it.item.listKey in known || it.item.browseId == "phone:repeat" }
    val gone = Downloads.lists.filter { one -> one.item.browseId?.startsWith("phone:") == true && Mine.songs(one.item) == null && one.songs.any { Downloads.contains(it.videoId) } }
    val other = files.map { it.item.videoId }.toSet() - lists.flatMap { it.ready }.map { it.videoId }.toSet() - gone.flatMap { it.songs }.map { it.videoId }.toSet()
    Scrolled {
        item { Panel { ValueRow("Downloads", "${songs(Downloads.count)} · ${Downloads.size(Downloads.bytes)}"); ValueRow("Free on this phone", Downloads.size(Downloads.space)) } }
        if (files.isNotEmpty()) item {
            Panel("By list") {
                for (list in lists) if (gone.none { it.item.listKey == list.item.listKey }) ValueRow(list.item.title, size(list.ready.map { it.videoId }))
                for (list in gone) ValueRow("A deleted playlist", size(list.songs.map { it.videoId }))
                if (other.isNotEmpty()) ValueRow("Other downloads", size(other))
            }
        }
        item {
            val stale = Downloads.stale()
            Panel("Tidy up", "They stay in your playlists and liked songs and can be downloaded again. Downloaded lists do not download them again.") {
                if (stale.isEmpty()) NoteRow("Nothing to remove: every download was saved or played in the last 90 days.")
                else PressRow("Remove ${stale.size} not played in 90 days (${Downloads.size(files.filter { it.item.videoId in stale }.sumOf { it.bytes })})", true) { Ui.asking = Ui.Asking("Remove ${stale.size} downloads not played in 90 days?", "", "Remove ${stale.size} downloads") { Downloads.remove(stale) } }
            }
        }
    }
}
