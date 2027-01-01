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
fun MorePage(page: String, arg: String) = when (page) {
    "What's new" -> NewPage()
    "Downloads" -> DownloadsPage()
    "Storage" -> StoragePage()
    "Offline list" -> OfflinePage(arg)
    "Bookmarks" -> BookmarksPage()
    "Recently deleted" -> DeletedPage()
    "Rules" -> RulesPage(arg)
    "Insights" -> InsightsPage(arg)
    "Artist radio" -> ArtistRadioPage()
    "Import" -> ImportPage()
    "Settings" -> SettingsPage(arg)
    "Home order" -> HomeOrderPage()
    "Log" -> LogPage()
    else -> Titled(page) {}
}

@Composable
fun HistoryPage() {
    var find by rememberSaveable { mutableStateOf("") }
    val plays = remember(Store.history, find) { Store.history.filter { it.item.matches(find) }.take(1000) }
    fun options() {
        Ui.sheet = {
            SheetTitle("History")
            OptionRow(if (Extras.privateSession) "End private session" else "Start private session", Icons.Rounded.Lock) { Extras.privateSession = !Extras.privateSession }
            if (Store.history.isNotEmpty()) OptionRow("Clear history", Icons.Rounded.DeleteOutline) { askClearHistory() }
        }
    }
    Titled("History", { IconTap(Icons.Rounded.MoreHoriz, "History options") { options() } }) {
        if (Store.history.size >= 15) FindField("Find in history", find) { find = it }
        Scrolled {
            if (Extras.privateSession) item {
                Row(Modifier.padding(vertical = 8.dp).fillMaxWidth().background(Look.surface, RoundedCornerShape(10.dp)).padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Rounded.Lock, null, tint = Look.accent)
                    Column(Modifier.weight(1f).padding(horizontal = 12.dp)) { Words("Private session", 15, FontWeight.Bold); Words("Songs you play now stay out of history, stats and mixes.", 13, color = Look.dim, lines = 2) }
                    Words("End", 15, FontWeight.Bold, Look.accent, modifier = Modifier.tap { Extras.privateSession = false }.padding(8.dp))
                }
            }
            if (plays.isEmpty()) item { Words(if (find.isBlank()) "Nothing played yet." else "No songs match.", 16, color = Look.dim, modifier = Modifier.padding(vertical = 30.dp)) }
            for ((day, some) in plays.withIndex().groupBy { Listening.day(it.value.at) }) {
                item { Header(when (day) { LocalDate.now() -> "Today"; LocalDate.now().minusDays(1) -> "Yesterday"; else -> day.format(DateTimeFormatter.ofPattern("EEEE d MMMM")) }) }
                items(some) { (at, play) -> SwipeRow(queueSwipes(play.item), removeSwipe("Delete") { Store.removePlay(play) }) { ItemRow(play.item) { Player.play(plays.map { it.item }, at, "History") } } }
            }
        }
    }
}

@Composable
fun LaterPage() {
    val songs = Store.later.filter { it.isTrack }
    Titled("Listen later", { if (songs.size > 1) IconTap(Icons.Rounded.PlayArrow, "Play the songs", Look.accent) { Player.play(songs, 0, "Listen later") } }) {
        if (Store.later.isEmpty()) Nothing(Icons.Rounded.Schedule, "Nothing to listen to later", "A song's, album's or playlist's menu adds it here.")
        else Scrolled { items(Store.later, key = { it.id }) { SwipeRow(emptyList(), removeSwipe { Store.toggleLater(it) }) { ItemRow(it) { Ui.openOrPlay(it) } } } }
    }
}

@Composable
fun HiddenPage() = Titled("Hidden") {
    fun LazyListScope.part(title: String, items: List<Item>, action: String, icon: ImageVector, detail: (Item) -> String = { it.artist }, note: String? = null, back: (Item) -> Unit) {
        if (items.isEmpty()) return
        item { Header(title) }
        items(items) { one ->
            SwipeRow(emptyList(), Swipe(action, icon, Color(0xFF1E8A74)) { back(one) }) {
                Row(Modifier.fillMaxWidth().tap(hold = { Ui.sheet = { OptionHead(one); OptionRow(action, icon) { back(one) } } }) {}.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    ItemCover(one, 44.dp, 5.dp); Column(Modifier.weight(1f).padding(horizontal = 12.dp)) { Words(one.title, 16); detail(one).let { if (it.isNotEmpty()) Words(it, 13, color = Look.dim) } }
                }
            }
        }
        if (note != null) item { Words(note, 13, color = Look.dim, lines = 3, modifier = Modifier.padding(top = 4.dp)) }
    }
    if (listOf(Store.hidden, Store.hiddenArtists, Store.snoozed, Store.unsuggested, Store.unsuggestedArtists, Store.privateSongs).all { it.isEmpty() }) Nothing(Icons.Rounded.VisibilityOff, "Nothing hidden", "Songs and artists you choose not to play or suggest, songs snoozed and songs kept private appear here.")
    else Scrolled {
        part("Snoozed", Store.snoozed.map { it.item }, "Unsnooze", Icons.Rounded.Alarm, { song -> "Back " + (Store.snoozedUntil(song)?.let { Listening.day(it).format(DateTimeFormatter.ofPattern("d MMM")) } ?: "now") }) { Store.unsnooze(it) }
        part("Artists", Store.hiddenArtists, "Unhide", Icons.Rounded.Visibility, { "" }) { Store.toggleHiddenArtist(it.title, it.browseId) }
        part("Songs", Store.hidden, "Unhide", Icons.Rounded.Visibility) { Store.toggleHidden(it) }
        part("Not suggested", Store.unsuggested, "Suggest again", Icons.Rounded.AutoAwesome, note = "Left out of Discover, Suggested songs and Smart shuffle; they still play when you choose them.") { Store.toggleUnsuggested(it) }
        part("Artists not suggested", Store.unsuggestedArtists, "Suggest again", Icons.Rounded.AutoAwesome, { "" }, "Their songs stay out of suggestions; they still play when you choose them.") { Store.toggleUnsuggestedArtist(it.title, it.browseId) }
        part("Plays kept private", Store.privateSongs, "Count plays", Icons.Rounded.LockOpen, note = "They play as usual; their plays stay out of history, stats, mixes and scrobbles.") { Store.togglePrivate(it) }
    }
}

@Composable
private fun BookmarksPage() = Titled("Bookmarks") {
    val context = LocalContext.current
    if (Store.bookmarks.isEmpty()) Nothing(Icons.Rounded.BookmarkBorder, "No bookmarks", "The player's menu bookmarks the moment a song is at.")
    else Scrolled {
        items(Store.bookmarks, key = { it.id }) { mark ->
            val at = clock(mark.position)
            fun options() {
                Ui.sheet = {
                    OptionHead(mark.item)
                    OptionRow("Play from $at", Icons.Rounded.PlayArrow) { Player.playAt(mark.item, mark.position) }
                    OptionRow("Share from $at", Icons.Rounded.IosShare) { Share.text(context, Share.link(mark.item) + "&t=${mark.position.toInt()}") }
                    OptionRow("Delete", Icons.Rounded.DeleteOutline) { Store.deleteBookmark(mark) }
                }
            }
            SwipeRow(emptyList(), removeSwipe("Delete") { Store.deleteBookmark(mark) }) { ItemRow(mark.item, more = false, hold = { options() }, trailing = { Words(at, 14, FontWeight.Medium, Look.accent) }) { Player.playAt(mark.item, mark.position) } }
        }
    }
}

@Composable
private fun DeletedPage() = Titled("Recently deleted") {
    if (Store.deleted.isEmpty()) { Nothing(Icons.Rounded.DeleteOutline, "Nothing deleted lately", "Deleted phone playlists stay here for 30 days."); return@Titled }
    fun days(count: Long) = if (count == 1L) "1 day" else "$count days"
    Scrolled {
        items(Store.deleted, key = { it.playlist.id }) { gone ->
            val name = gone.playlist.name; val ago = ChronoUnit.DAYS.between(Listening.day(gone.at), LocalDate.now())
            SwipeRow(emptyList(), removeSwipe("Delete now") { Ui.asking = Ui.Asking("Delete for good?", "Only a library backup can bring it back after this.", "Delete $name") { Store.forget(gone) } }) {
                Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) { Words(name, 16); Words("${songs(gone.playlist.items.size)} · deleted ${if (ago < 1) "today" else "${days(ago)} ago"} · ${days(gone.daysLeft.toLong())} left", 13, color = Look.dim, lines = 2) }
                    Soft("Restore") { Store.recover(gone); Notice.show("Restored $name") }
                }
            }
        }
        item { Words("Deleted phone playlists stay here for 30 days, then go for good. Restore puts one back with its songs, cover, notes and folder.", 13, color = Look.dim, lines = 3, modifier = Modifier.padding(top = 10.dp)) }
    }
}
