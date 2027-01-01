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

/** One thing in Your Library: a row, or a tile [side] wide. */
@Composable
fun LibraryEntry(title: String, line: String, side: Dp? = null, centered: Boolean = false, pinned: Boolean = false, playing: Boolean = false, ready: Boolean = false, hold: (() -> Unit)? = null, cover: @Composable (Dp) -> Unit, open: () -> Unit) {
    val color = if (playing) Look.accent else Color.White
    @Composable fun Marks() { if (ready) Icon(Icons.Rounded.DownloadForOffline, "Downloaded", Modifier.padding(end = 4.dp).size(13.dp), Look.accent); if (pinned) Icon(Icons.Rounded.PushPin, null, Modifier.padding(end = 5.dp).size(13.dp).rotate(45f), Look.accent) }
    if (side != null) Column(Modifier.width(side).tap(hold = hold, action = open), horizontalAlignment = if (centered) Alignment.CenterHorizontally else Alignment.Start) {
        cover(side); Spacer(Modifier.height(8.dp))
        Words(title, 13, FontWeight.SemiBold, color)
        Row(verticalAlignment = Alignment.CenterVertically) { Marks(); Words(line, 12, color = Look.dim) }
    } else Row(Modifier.fillMaxWidth().tap(hold = hold, action = open).padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        cover(64.dp)
        Column(Modifier.padding(start = 12.dp), Arrangement.spacedBy(2.dp)) { Words(title, 16, color = color); Row(verticalAlignment = Alignment.CenterVertically) { Marks(); Words(line, 13, color = Look.dim) } }
    }
}

/** Rows, or three tiles across. */
fun <T> LazyListScope.entries(all: List<T>, grid: Boolean, entry: @Composable (T, Dp?) -> Unit) {
    if (!grid) items(all) { entry(it, null) }
    else items(all.chunked(3)) { row ->
        BoxWithConstraints(Modifier.padding(bottom = 18.dp)) { val side = (maxWidth - 24.dp) / 3; Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) { for (one in row) entry(one, side) } }
    }
}

@Composable
fun PhoneEntry(list: Playlist, side: Dp? = null, line: String? = null) {
    val ready = list.items.count { Downloads.contains(it.videoId) }
    LibraryEntry(
        list.name, line ?: ("Playlist • " + (if (ready > 0) "$ready of ${list.items.size} downloaded" else songs(list.items.size)) + if (list.playsPrivate) " • private plays" else ""), side, pinned = list.pinned, playing = isNow(list.asItem),
        ready = list.items.isNotEmpty() && ready == list.items.size, hold = { phoneMenu(list) }, cover = { ListCover(list, it, 5.dp) },
    ) { Ui.open(Route.Phone(list.id)) }
}

/** Plays and shuffles a folder's or a smart playlist's songs. */
private fun playRows(title: String, detail: String, songs: List<Item>, source: Item?) {
    Ui.sheet = {
        OptionHead(Item(Kind.playlist, title, subtitle = detail, thumbnail = songs.firstOrNull()?.thumbnail))
        OptionRow("Play", Icons.Rounded.PlayArrow, enabled = songs.isNotEmpty()) { Player.play(songs, 0, title, source) }
        OptionRow("Shuffle", Icons.Rounded.Shuffle, enabled = songs.isNotEmpty()) { Player.shuffle(songs, title, source) }
    }
}

@Composable
fun SmartEntry(smart: Smart, side: Dp? = null) {
    val songs = Mine.songs(smart)
    LibraryEntry(smart.name, "Smart playlist • ${smart.summary}", side, playing = isNow(smart.asItem), hold = { playRows(smart.name, "Smart playlist", Store.playable(songs), smart.asItem) }, cover = { ListCover(Playlist(smart.id, smart.name, songs), it, 5.dp) }) { Ui.open(Route.Smart(smart.id)) }
}

/** A folder's songs as one list, without the playlists whose plays are private. */
fun folderSongs(name: String) = Store.playable(Store.playlists.filter { it.folder == name && !it.playsPrivate }.flatMap { it.items }.distinctBy { it.videoId })

@Composable
fun FolderEntry(name: String, side: Dp? = null) {
    val count = Store.playlists.count { it.folder == name }; val line = if (count == 1) "1 playlist" else "$count playlists"
    LibraryEntry(name, "Folder • $line", side, hold = { playRows(name, line, folderSongs(name), null) }, cover = { Box(Modifier.size(it).background(Look.surface, RoundedCornerShape(5.dp)), Alignment.Center) { Icon(Icons.Rounded.Folder, null, Modifier.size(it * 0.42f), Look.accent) } }) { Ui.open(Route.Folder(name)) }
}

/** A saved album or playlist, or a followed artist. */
@Composable
fun SavedEntry(item: Item, side: Dp? = null, line: String? = null) {
    val detail = if (item.kind == Kind.artist) "" else item.artist.ifEmpty { item.subtitle }
    val kept = Downloads.list(item.listKey)?.songs
    LibraryEntry(
        item.title, line ?: listOf(kindName(item), detail).filter { it.isNotEmpty() }.joinToString(" • "), side, centered = item.kind == Kind.artist, playing = isNow(item), ready = !kept.isNullOrEmpty() && kept.all { Downloads.contains(it.videoId) },
        hold = { Ui.options = item }, cover = { ItemCover(item, it, 5.dp) },
    ) { Ui.openOrPlay(item) }
}

/** A folder's playlists, and all their songs to play. */
@Composable
fun FolderPage(name: String) {
    val lists = Store.ordered.filter { it.folder == name }
    val songs = folderSongs(name)
    fun options() {
        Ui.sheet = {
            SheetTitle(name)
            OptionRow("Rename folder", Icons.Rounded.Edit) { Ui.naming = Ui.Naming("Rename folder", name) { new -> if (new.isNotBlank() && new.trim() != name) { Store.renameFolder(name, new); goBack(); Ui.open(Route.Folder(new.trim())) } } }
            OptionRow("Remove folder", Icons.Rounded.FolderOff) { Ui.asking = Ui.Asking("Remove $name?", "Removing a folder keeps its playlists in Library.", "Remove folder") { Store.renameFolder(name, null); goBack() } }
        }
    }
    Titled(name) {
        Scrolled {
            item { Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) { PeekCover(songs.firstOrNull()?.thumbnail); IconTap(Icons.Rounded.MoreHoriz, "Folder options", Look.dim) { options() }; Spacer(Modifier.weight(1f)); Row(Modifier.alpha(if (songs.isEmpty()) 0.4f else 1f), verticalAlignment = Alignment.CenterVertically) { PlayButtons(null, { Player.shuffle(songs, name) }) { Player.play(songs, 0, name) } } } }
            if (lists.isEmpty()) item { Words("No playlists in this folder.", 16, color = Look.dim, modifier = Modifier.padding(vertical = 20.dp)) }
            items(lists, key = { it.id }) { PhoneEntry(it) }
        }
    }
}

/** Finds anything kept in this app, and songs by the words of their lyrics on this phone. */
@Composable
fun LibrarySearch() {
    var find by rememberSaveable { mutableStateOf("") }
    val words = find.trim()
    val songs = remember(words, Store.liked, Store.playlists, Downloads.saved, Store.history) { if (words.isEmpty()) emptyList() else (Store.liked + Store.playlists.flatMap { it.items } + Downloads.saved.map { it.item } + Mixes.recent(Store.history, 500)).filter { it.isTrack }.distinctBy { it.id } }
    val found = remember(songs) { if (words.isEmpty()) emptyList() else Rules.find(songs, words).take(50) }
    val sung = remember(songs) { if (words.isEmpty()) emptyList() else songs.asSequence().filter { it !in found }.mapNotNull { song -> LyricsKept.text(song.videoId!!)?.let { Rules.sung(it, words) }?.let { song to it } }.take(20).toList() }
    val lists = Store.playlists.filter { words.isNotEmpty() && it.name.contains(words, true) }
    val smart = Store.smart.filter { words.isNotEmpty() && it.name.contains(words, true) }
    val kept = if (words.isEmpty()) emptyList() else (Store.pins.filter { it.browseId?.startsWith("phone:") != true } + Store.saved + Store.followed).distinctBy { it.listKey }.filter { it.matches(words) }
    Titled("Search Library") {
        FindField("Songs, playlists, albums, artists", find) { find = it }
        if (words.isEmpty()) Nothing(Icons.Rounded.Search, "Search your library", "Liked songs, playlists and folders, downloads and words from their lyrics, saved albums and artists you follow.")
        else if (lists.isEmpty() && smart.isEmpty() && kept.isEmpty() && found.isEmpty() && sung.isEmpty()) Nothing(Icons.Rounded.Search, "No results for “$words”", "Check the spelling or try a new search.")
        else Scrolled {
            if (lists.isNotEmpty()) { item { Header("Your playlists") }; items(lists) { list -> PhoneEntry(list, line = (list.folder?.let { "In $it · " } ?: "") + songs(list.items.size)) } }
            if (smart.isNotEmpty()) { item { Header("Smart playlists") }; items(smart) { SmartEntry(it) } }
            if (kept.isNotEmpty()) { item { Header("Albums, playlists and artists") }; items(kept) { SavedEntry(it) } }
            if (found.isNotEmpty()) { item { Header("Songs") }; itemsIndexed(found) { at, song -> SwipeRow(queueSwipes(song)) { ItemRow(song, seconds = true) { Player.play(found, at, "Your library: $words") } } } }
            if (sung.isNotEmpty()) { item { Header("In the lyrics") }; items(sung) { (song, line) -> SwipeRow(queueSwipes(song)) { ItemRow(song.copy(artist = "“$line”", subtitle = ""), hold = { Ui.options = song }) { Player.play(song, "Your library: $words") } } } }
        }
    }
}

@Composable
fun FindField(hint: String, text: String, side: Dp = 16.dp, change: (String) -> Unit) = Row(
    Modifier.padding(horizontal = side, vertical = 6.dp).fillMaxWidth().height(40.dp).background(Look.surface, RoundedCornerShape(6.dp)).padding(start = 12.dp), verticalAlignment = Alignment.CenterVertically,
) {
    Icon(Icons.Rounded.Search, null, Modifier.size(18.dp), Look.dim)
    Box(Modifier.weight(1f).padding(horizontal = 8.dp)) {
        if (text.isEmpty()) Words(hint, 15, color = Look.dim)
        BasicTextField(text, change, Modifier.fillMaxWidth().semantics { contentDescription = hint }, singleLine = true, textStyle = TextStyle(Color.White, 15.sp), cursorBrush = SolidColor(Look.accent))
    }
    if (text.isNotEmpty()) IconTap(Icons.Rounded.Cancel, "Clear", Look.dim, 18.dp, 40.dp) { change("") }
}
