@file:OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)

package com.akshat.encore

import androidx.activity.compose.BackHandler
import androidx.compose.animation.*
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.*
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
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.*
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import kotlinx.coroutines.*

@Composable
fun MorePage(page: String, arg: String) = when (page) {
    "What's new" -> NewPage()
    "Downloads" -> DownloadsPage()
    "Bookmarks" -> BookmarksPage()
    "Wake-up alarm" -> AlarmPage()
    "Recently deleted" -> DeletedPage()
    "Discover" -> Titled("Discover") { SongList(Suggest.discover, "Discover", null, "Play a few songs first: Discover starts from your top ones.") { Words(Suggest.basis ?: "", 14, color = Look.dim, lines = 3) } }
    "Mix" -> { val mix = remember(arg) { Mixes.all(Store.history, Store.liked).firstOrNull { it.title == arg } }; Titled(arg) { SongList(mix?.items ?: emptyList(), arg, null, "This mix has no songs now.") { Words(mix?.subtitle ?: "", 14, color = Look.dim) } } }
    "Songs" -> Titled(Shown.songs.first) { SongList(Shown.songs.second, Shown.songs.first, null, "No songs.") }
    "Liked by" -> Titled("Liked: $arg") { SongList(Store.liked.filter { Rules.isBy(it, arg) }, "Liked: $arg", null, "No liked songs by $arg.") }
    "Rules" -> RulesPage(arg)
    "Insights" -> InsightsPage(arg)
    "Artist radio" -> ArtistRadioPage()
    "Import" -> ImportPage()
    "Add songs" -> AddSongs(arg)
    "Settings" -> SettingsPage(arg)
    "Edit Home" -> PartsPage("Edit Home", "home", homeParts, listOf("Lists played lately", "Your playlists"))
    "Edit menu" -> PartsPage("Side menu", "menu", emptyList(), drawerParts)
    "Speed dial" -> DialPage()
    "Month", "Year" -> PeriodPage(arg)
    "Quiz" -> QuizPage(arg.toIntOrNull() ?: 30)
    "Log" -> Titled("Log") { Scrolled { if (Page.log.isEmpty()) item { Empty("Nothing reported yet.") }; items(Page.log.toList().asReversed()) { Words(it, 12, color = Look.dim, lines = 6, modifier = Modifier.padding(vertical = 3.dp)) } } }
    else -> Titled(page) {}
}

@Composable
private fun PartsPage(title: String, place: String, moving: List<String>, fixed: List<String>) = Titled(title) {
    val off = ShownParts.hidden(place)
    @Composable fun Part(name: String, moves: Boolean) = Row(Modifier.fillMaxWidth().tap { ShownParts.toggle(place, name) }.heightIn(min = 52.dp), verticalAlignment = Alignment.CenterVertically) {
        Tick(name !in off); Words(name, 16, modifier = Modifier.weight(1f).padding(start = 14.dp))
        if (moves) { IconTap(Icons.Rounded.KeyboardArrowUp, "Move $name up") { ShownParts.move(place, moving, name, -1) }; IconTap(Icons.Rounded.KeyboardArrowDown, "Move $name down") { ShownParts.move(place, moving, name, 1) } }
    }
    Scrolled { items(ShownParts.ordered(place, moving)) { Part(it, true) }; items(fixed) { Part(it, false) } }
}

@Composable
private fun DialPage() = Titled("Speed dial") {
    Scrolled {
        item { Words("Songs kept in Speed dial come first, in this order.", 13, color = Look.dim, lines = 2) }
        itemsIndexed(Store.dialSongs) { at, song ->
            fun move(by: Int) { val all = Store.dialSongs.toMutableList(); if (at + by in all.indices) { all.add(at + by, all.removeAt(at)); Store.setDial(all) } }
            ItemRow(song, more = false, trailing = { IconTap(Icons.Rounded.KeyboardArrowUp, "Move up", box = 38.dp) { move(-1) }; IconTap(Icons.Rounded.KeyboardArrowDown, "Move down", box = 38.dp) { move(1) }; IconTap(Icons.Rounded.RemoveCircleOutline, "Remove", Look.warn, box = 38.dp) { Store.toggleDial(song) } }) {}
        }
        if (Store.dialSongs.isEmpty()) item { Empty("Keep a song here with its ⋯ menu: More for this song, Keep in Speed dial.") }
    }
}

@Composable
fun ColumnScope.History() {
    var find by rememberSaveable { mutableStateOf("") }
    val days = remember(Store.history, find) { Store.history.filter { it.item.matches(find) }.take(1000).groupBy { Listening.day(it.at) } }
    if (Store.history.size >= 15) FindField("Find in your history", find) { find = it }
    Scrolled {
        if (days.isEmpty()) item { Empty(if (find.isBlank()) "Songs you play show here." else "No matches.") }
        for ((day, plays) in days) {
            item { Header(when (day) { LocalDate.now() -> "Today"; LocalDate.now().minusDays(1) -> "Yesterday"; else -> day.format(DateTimeFormatter.ofPattern("EEEE, d MMMM")) }) }
            items(plays) { play -> SwipeRow({ Player.playNext(listOf(play.item)) }, { Store.removePlay(play) }) { ItemRow(play.item, trailing = { Words(play.at.atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofPattern("h:mm a")), 12, color = Look.dim) }) { Player.play(play.item, "Listening history") } } }
        }
    }
}

@Composable
fun LaterPage() = Titled("Listen later") {
    Scrolled {
        val songs = Store.later.filter { it.isTrack }
        if (Store.later.isEmpty()) item { Empty("Songs, albums and playlists kept for later show here. A song leaves once it has played.") }
        if (songs.isNotEmpty()) item { Row(Modifier.padding(vertical = 8.dp)) { Solid("Play the songs") { Player.play(songs, 0, "Listen later") } } }
        items(Store.later, key = { it.id }) { SwipeRow(null, { Store.toggleLater(it) }) { ItemRow(it) { Ui.openOrPlay(it) } } }
    }
}

@Composable
fun HiddenPage() = Titled("Hidden") {
    fun LazyListScope.part(title: String, items: List<Item>, detail: (Item) -> String = { it.artist }, back: (Item) -> Unit) {
        if (items.isEmpty()) return
        item { Header(title) }
        items(items) { one ->
            Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                ItemCover(one, 48.dp); Column(Modifier.weight(1f).padding(horizontal = 12.dp)) { Words(one.title, 15); Words(detail(one), 13, color = Look.dim) }
                Words("Undo", 14, FontWeight.Bold, Look.accent, modifier = Modifier.tap { back(one) }.padding(10.dp))
            }
        }
    }
    Scrolled {
        if (listOf(Store.hidden, Store.hiddenArtists, Store.snoozed, Store.unsuggested, Store.unsuggestedArtists, Store.privateSongs).all { it.isEmpty() }) item { Empty("Songs and artists you hide, snooze, keep private or do not want suggested show here.") }
        part("Never played", Store.hidden) { Store.toggleHidden(it) }
        part("Artists not played", Store.hiddenArtists, { "Artist" }) { Store.toggleHiddenArtist(it.title, it.browseId) }
        part("Snoozed", Store.snoozed.map { it.item }, { song -> "Until " + (Store.snoozedUntil(song)?.let { Listening.day(it).format(DateTimeFormatter.ofPattern("d MMMM")) } ?: "now") }) { Store.unsnooze(it) }
        part("Not suggested", Store.unsuggested) { Store.toggleUnsuggested(it) }
        part("Artists not suggested", Store.unsuggestedArtists, { "Artist" }) { Store.toggleUnsuggestedArtist(it.title, it.browseId) }
        part("Plays kept private", Store.privateSongs) { Store.togglePrivate(it) }
    }
}

@Composable
private fun BookmarksPage() = Titled("Bookmarks") {
    val context = LocalContext.current
    Scrolled {
        if (Store.bookmarks.isEmpty()) item { Empty("Bookmark a moment with the player's ⋯ menu, and play from it here.") }
        items(Store.bookmarks, key = { it.id }) { mark ->
            SwipeRow(null, { Store.deleteBookmark(mark) }) { ItemRow(mark.item, more = false, trailing = {
                Words(clock(mark.position), 14, FontWeight.Medium, Look.accent)
                IconTap(Icons.Rounded.MoreHoriz, "Bookmark options", Look.dim, 20.dp) { Ui.choose("${mark.item.title}, ${clock(mark.position)}", listOf(Ui.Choice("Share the moment", Icons.Rounded.Share) { Share.text(context, Share.link(mark.item) + "&t=${mark.position.toInt()}") }, Ui.Choice("Delete", Icons.Rounded.Delete) { Store.deleteBookmark(mark) })) }
            }) { Player.playAt(mark.item, mark.position) } }
        }
    }
}

@Composable
private fun DeletedPage() = Titled("Recently deleted") {
    Scrolled {
        item { Words("Deleted playlists wait here for 30 days.", 13, color = Look.dim) }
        if (Store.deleted.isEmpty()) item { Empty("No playlists were deleted.") }
        items(Store.deleted, key = { it.playlist.id }) { gone ->
            Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                ListCover(gone.playlist, 48.dp)
                Column(Modifier.weight(1f).padding(horizontal = 12.dp)) { Words(gone.playlist.name, 15); Words("${songs(gone.playlist.items.size)} • ${if (gone.daysLeft == 1) "1 day" else "${gone.daysLeft} days"} left", 13, color = Look.dim) }
                Words("Restore", 14, FontWeight.Bold, Look.accent, modifier = Modifier.tap { Store.recover(gone); Notice.show("${gone.playlist.name} is back") }.padding(8.dp))
                IconTap(Icons.Rounded.Close, "Delete now", Look.dim, 18.dp) { Ui.asking = Ui.Asking("Delete ${gone.playlist.name} now?", "It cannot be restored after this.", "Delete") { Store.forget(gone) } }
            }
        }
    }
}

@Composable
private fun DownloadsPage() {
    var lists by rememberSaveable { mutableStateOf(false) }
    Titled("Downloads", { IconTap(Icons.Rounded.Settings, "Download settings") { Ui.open(Route.More("Settings", "Downloads & storage")) } }) {
        Column(Modifier.padding(horizontal = 16.dp)) {
            Words("${songs(Downloads.count)} • ${Downloads.size(Downloads.bytes)} used • ${Downloads.size(Downloads.space)} free", 13, color = Look.dim)
            if (Downloads.active || Downloads.failed.isNotEmpty()) Column(Modifier.padding(top = 10.dp).fillMaxWidth().background(Look.surface, RoundedCornerShape(8.dp)).padding(14.dp)) {
                Downloads.current?.let { song ->
                    Words(song.title, 15, FontWeight.Medium)
                    Box(Modifier.padding(vertical = 8.dp).fillMaxWidth().height(3.dp).background(Look.chip, CircleShape)) { Box(Modifier.fillMaxWidth(Downloads.progress.toFloat().coerceIn(0f, 1f)).fillMaxHeight().background(Look.accent, CircleShape)) }
                }
                Words(listOfNotNull(Downloads.reason, if (Downloads.waiting.isNotEmpty()) "${songs(Downloads.waiting.size)} waiting" else null, if (Downloads.failed.isNotEmpty()) "${songs(Downloads.failed.size)} did not download" else null).joinToString(" • "), 13, color = Look.dim, lines = 3)
                Row(Modifier.padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (Downloads.active) { Pill(if (Downloads.paused) "Resume" else "Pause", Downloads.paused) { Downloads.pause(!Downloads.paused) }; Pill("Cancel all", false) { Downloads.cancelAll() } }
                    if (Downloads.failed.isNotEmpty()) Pill("Try again", false) { Downloads.retry() }
                }
            }
            Row(Modifier.padding(vertical = 10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) { Pill("Songs", !lists) { lists = false }; Pill("Lists", lists) { lists = true } }
        }
        if (lists) Scrolled {
            if (Downloads.lists.isEmpty()) item { Empty("Download a playlist or an album, and it shows here with how much is ready.") }
            items(Downloads.lists, key = { it.item.listKey }) { list ->
                val ready = list.songs.filter { Downloads.contains(it.videoId) }
                ItemRow(list.item.copy(subtitle = if (ready.size == list.songs.size) "${songs(ready.size)} ready" else "${ready.size} of ${list.songs.size} ready"), trailing = { IconTap(Icons.Rounded.PlayArrow, "Play what is ready") { Player.play(ready, 0, list.item.title, list.item) } }) { Ui.openOrPlay(list.item) }
            }
        } else SongList(Downloads.saved.map { it.item }, "Downloads", null, "Songs you download play without a connection. Use Download in a song's ⋯ menu or on a list's page.", removeName = "Remove downloads", remove = { Downloads.remove(it.toList()) })
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun AlarmPage() = Titled("Wake-up alarm") {
    var picking by remember { mutableStateOf(false) }
    Scrolled {
        item {
            Row(Modifier.fillMaxWidth().padding(vertical = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                Words(Alarm.time.format(DateTimeFormatter.ofPattern("h:mm a")), 44, FontWeight.Bold, if (Alarm.on) Color.White else Look.dim, modifier = Modifier.weight(1f).tap(label = "Change the time") { picking = true })
                Switch(Alarm.on, { Alarm.change(on = it) }, colors = SwitchDefaults.colors(checkedTrackColor = Look.accent, checkedThumbColor = Color.Black))
            }
        }
        item {
            Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) {
                for (day in java.time.DayOfWeek.entries) {
                    val on = day.value in Alarm.days
                    Box(Modifier.size(40.dp).clip(CircleShape).background(if (on) Look.accent else Look.chip).clickable(onClickLabel = day.name.lowercase()) { Alarm.change(days = if (on) Alarm.days - day.value else Alarm.days + day.value) }, Alignment.Center) { Words(day.name.take(1), 14, FontWeight.Bold, if (on) Color.Black else Color.White) }
                }
            }
        }
        item { Words(if (!Alarm.on) "Off" else if (Alarm.days.isEmpty()) "Once, ${Alarm.next().format(DateTimeFormatter.ofPattern("EEEE 'at' h:mm a"))}" else "Next: ${Alarm.next().format(DateTimeFormatter.ofPattern("EEEE 'at' h:mm a"))}", 13, color = Look.dim, modifier = Modifier.padding(top = 10.dp)) }
        item { Column(Modifier.padding(top = 14.dp)) { Go("Plays", Mine.name(Alarm.list) + ", shuffled") { Ui.choose("Wake up to", (listOf(Store.likedList) + Store.playlists.map { it.asItem } + Store.smart.map { it.asItem }).map { one -> Ui.Choice(one.title, on = one.browseId == Alarm.list) { Alarm.change(list = one.browseId!!) } }) } } }
        item { Words("Turn the volume up before you sleep. If the music has not started after half a minute, the phone's own alarm sound rings instead. Downloaded songs need no connection.", 13, color = Look.dim, lines = 6, modifier = Modifier.padding(top = 10.dp)) }
        if (Alarm.rings) item { Box(Modifier.padding(top = 20.dp)) { Solid("Stop the alarm sound") { Alarm.quiet() } } }
    }
    if (picking) {
        val state = rememberTimePickerState(Alarm.time.hour, Alarm.time.minute, false)
        AlertDialog({ picking = false }, { TextButton({ picking = false; Alarm.change(on = true, time = java.time.LocalTime.of(state.hour, state.minute)) }) { Words("Set", 15, FontWeight.Bold, Look.accent) } }, dismissButton = { TextButton({ picking = false }) { Words("Cancel", 15) } }, text = { TimePicker(state) }, containerColor = Look.surface)
    }
}

@Composable
private fun ImportPage() = Titled("Import") {
    val found = Import.found
    var off by remember(found) { mutableStateOf(setOf<Int>()) }
    var history by remember(found) { mutableStateOf(true) }
    Scrolled {
        item {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Words("Choose files from Spotify's data export (YourLibrary, Playlist and StreamingHistory, or the whole ZIP), or a CSV or M3U playlist. Each song is looked up on YouTube Music by its title and artist.", 14, color = Look.dim, lines = 8)
                if (!Import.working) Solid("Choose files") { Files.openMany(arrayOf("*/*")) { Import.read(it) } }
            }
        }
        if (Import.working) item {
            Column(Modifier.padding(top = 20.dp)) {
                Words("${Import.done} of ${Import.total} looked up", 15, FontWeight.Medium)
                Box(Modifier.padding(vertical = 10.dp).fillMaxWidth().height(4.dp).background(Look.chip, CircleShape)) { Box(Modifier.fillMaxWidth(if (Import.total == 0) 0f else Import.done.toFloat() / Import.total).fillMaxHeight().background(Look.accent, CircleShape)) }
                Pill("Stop", false) { Import.stop() }
            }
        } else if (found != null) {
            if (found.lists.isEmpty() && found.heard.isEmpty()) item { Empty("Those files hold no playlists or history that this app reads.") }
            else item { Header("Found") }
            itemsIndexed(found.lists) { at, list -> Row(Modifier.fillMaxWidth().tap { off = if (at in off) off - at else off + at }.padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) { Tick(at !in off); Column(Modifier.padding(start = 12.dp)) { Words(list.name, 15); Words(songs(list.tracks.size), 13, color = Look.dim) } } }
            if (found.heard.isNotEmpty()) item { Row(Modifier.fillMaxWidth().tap { history = !history }.padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) { Tick(history); Column(Modifier.padding(start = 12.dp)) { Words("Listening history", 15); Words("${Listening.plays(found.heard.size)} for Your stats", 13, color = Look.dim) } } }
            if (found.lists.isNotEmpty() || found.heard.isNotEmpty()) item { Box(Modifier.padding(top = 14.dp)) { Solid("Import") { Import.start(found.lists.filterIndexed { at, _ -> at !in off }, history) } } }
        }
        Import.result?.let { item { Words(it, 15, lines = 4, modifier = Modifier.padding(top = 20.dp)) } }
        if (Import.missing.isNotEmpty()) { item { Header("Not found") }; items(Import.missing) { Words(listOf(it.title, it.artist).filter { one -> one.isNotEmpty() }.joinToString(" – "), 14, color = Look.dim, modifier = Modifier.padding(vertical = 4.dp)) } }
    }
}
