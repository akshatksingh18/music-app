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

private enum class Part { Playlists, Downloaded, Albums, Artists, Songs }

private val sorts = mapOf(
    null to listOf("Recents", "Name", "Creator"), Part.Playlists to listOf("Your order", "Recently played", "Recently changed", "Name"),
    Part.Albums to listOf("Recently saved", "Title", "Artist"), Part.Artists to listOf("Recently followed", "Name"),
)

/** Your Library: what is pinned, then playlists, albums and artists, as rows or tiles. */
@Composable
fun LibraryPage() {
    var part by rememberSaveable { mutableStateOf<Part?>(null) }
    var made by rememberSaveable { mutableStateOf<String?>(null) }
    var turn by remember { mutableIntStateOf(0) }
    val own = sorts[part] ?: listOf("")
    val sort = turn.let { Encore.prefs.getString("librarySort:${part?.name ?: "All"}", null)?.takeIf { it in own } ?: own[0] }
    var ready by rememberSaveable { mutableStateOf(false) }
    var grid by remember { mutableStateOf(Encore.prefs.getBoolean("libraryGrid", false)) }
    val account = load(Player.loggedIn) { if (Player.loggedIn) Music.accountLists() else emptyList() }
    val list = rememberLazyListState()
    LaunchedEffect(Ui.retaps[Tab.Library]) { if ((Ui.retaps[Tab.Library] ?: 0) > 0) { part = null; made = null; list.animateScrollToItem(0) } }
    BackHandler(part != null && Ui.path.isEmpty()) { part = null; made = null }
    fun pickSort() {
        Ui.sheet = {
            SheetTitle("Sort by")
            for (one in own) OptionRow(one, on = one == sort) { Encore.prefs.edit().putString("librarySort:${part?.name ?: "All"}", one).apply(); turn++ }
            if (part == Part.Playlists) OptionRow("Downloaded only", Icons.Outlined.DownloadForOffline, ready, keep = true) { ready = !ready }
        }
    }
    Column(Modifier.fillMaxSize().pullsDrawer().statusBarsPadding()) {
        Row(Modifier.padding(start = 16.dp, end = 4.dp).height(48.dp), verticalAlignment = Alignment.CenterVertically) {
            MenuButton()
            Words("Your Library", 24, FontWeight.Bold, modifier = Modifier.weight(1f))
            IconTap(Icons.Outlined.DownloadForOffline, "Downloads") { Ui.open(Route.More("Downloads")) }
            IconTap(Icons.Rounded.Search, "Search Library") { Ui.open(Route.LibrarySearch) }
            IconTap(Icons.Rounded.Add, "Add") { Ui.create = true }
        }
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 8.dp), Arrangement.spacedBy(8.dp)) {
            val now = part
            if (now == null) for (one in Part.entries) Pill(one.name, false) { part = one; made = null }
            else {
                PickedPill(now.name) { part = null; made = null }
                if (now == Part.Playlists) for (who in listOf("By you", "By YouTube Music")) if (made == null) Pill(who, false) { made = who } else if (made == who) PickedPill(who) { made = null }
            }
        }
        if (part == Part.Songs) return@Column LikedPage(page = false)
        val from = account.value ?: emptyList()
        LazyColumn(state = list, contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
            if (part != Part.Downloaded) item(key = "sort") {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Row(Modifier.weight(1f).tap { pickSort() }.padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) { Icon(Icons.Rounded.SwapVert, null, Modifier.size(18.dp), Color.White); Words(sort + if (part == Part.Playlists && ready) ", downloaded" else "", 13, FontWeight.Medium, modifier = Modifier.padding(start = 6.dp)) }
                    IconTap(if (grid) Icons.AutoMirrored.Rounded.List else Icons.Rounded.GridView, if (grid) "List view" else "Grid view", size = 20.dp) { grid = !grid; Encore.prefs.edit().putBoolean("libraryGrid", grid).apply() }
                }
            }
            when (part) {
                null -> { top(); mixed(sort, grid, from) }
                Part.Playlists -> playlists(sort, grid, ready, made, from, account.problem, account.again)
                Part.Albums -> albums(sort, grid, from)
                Part.Artists -> artists(sort, grid)
                Part.Downloaded -> downloaded()
                Part.Songs -> {}
            }
        }
    }
}

/** The pinned cards, a running import, and Liked songs. */
private fun LazyListScope.top() {
    if (Store.pins.isNotEmpty()) item(key = "pins") {
        fun options(item: Item) {
            Ui.menu(item) {
                ListActions(item)
                OptionRow("Edit pins", Icons.Rounded.PushPin) { Ui.sheet = { EditOrder("Edit pins", Store.pins, { Store.orderPins(it) }) { "$it of 20 pins. Drag to reorder; delete to unpin." } } }
            }
        }
        LazyRow(Modifier.wide().padding(bottom = 8.dp), contentPadding = PaddingValues(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            items(Store.pins, key = { it.listKey }) { item ->
                Column(Modifier.width(96.dp).tap(hold = { options(item) }) { Ui.openOrPlay(item) }) { ItemCover(item, 96.dp, 6.dp); Words(item.title, 13, FontWeight.Medium, if (isNow(item)) Look.accent else Color.White, lines = 2, modifier = Modifier.padding(top = 6.dp)) }
            }
        }
    }
    if (Import.working || Import.finished) item(key = "import") {
        LibraryEntry(if (Import.working) "Importing from Spotify…" else "Spotify import finished", "${Import.matched} of ${Import.total} songs found", cover = { Box(Modifier.size(it).background(Look.surface, RoundedCornerShape(5.dp)), Alignment.Center) { Icon(Icons.Rounded.SaveAlt, null, tint = Look.accent) } }) { Ui.open(Route.More("Import")) }
    }
    item(key = "liked") {
        fun hold() {
            Ui.sheet = {
                OptionHead(Store.likedList)
                val songs = Store.playable(Store.liked); val some = songs.isNotEmpty()
                OptionRow("Play", Icons.Rounded.PlayArrow, enabled = some) { Player.play(songs, 0, "Liked songs", Store.likedList) }
                OptionRow("Shuffle", Icons.Rounded.Shuffle, enabled = some) { Player.shuffle(songs, "Liked songs", Store.likedList) }
                OptionRow("Play next", Icons.AutoMirrored.Rounded.PlaylistPlay, enabled = some) { Player.playNext(songs) }
                OptionRow("Add to queue", Icons.AutoMirrored.Rounded.QueueMusic, enabled = some) { Player.addToQueue(songs) }
            }
        }
        LibraryEntry("Liked songs", "Playlist • ${songs(Store.liked.size)}", pinned = true, playing = isNow(Store.likedList), ready = Store.liked.isNotEmpty() && Store.liked.all { Downloads.contains(it.videoId) }, hold = { hold() }, cover = { ItemCover(Store.likedList, it, 5.dp) }) { Ui.open(Route.Liked) }
    }
}

private fun LazyListScope.mixed(sort: String, grid: Boolean, account: List<Item>) {
    val pins = Store.pins.map { it.listKey }.toSet()
    val phone = Store.playlists.sortedByDescending { it.updated }.filter { it.folder == null || it.pinned }
    val all = (phone.map { it.asItem } + Store.saved + Store.followed + account).filter { it.listKey !in pins }.distinctBy { it.listKey }
    val played = Store.recentLists.mapIndexed { at, item -> item.listKey to at }.toMap(); val first = phone.filter { it.pinned }.map { it.listId }.toSet()
    fun own(item: Item) = item.browseId?.startsWith("phone:") == true
    val sorted = when (sort) {
        "Name" -> all.sortedBy { Item.plain(it.title) }
        "Creator" -> all.sortedWith(compareBy({ if (own(it)) 0 else 1 }, { Item.plain(it.artist.ifEmpty { it.subtitle }) }, { Item.plain(it.title) }))
        else -> all.sortedBy { played[it.listKey] ?: 99 }
    }.sortedBy { if (it.browseId in first) 0 else 1 }
    entries(sorted, grid) { item, side -> val list = Store.ofList(item.browseId); if (list != null) PhoneEntry(list, side) else SavedEntry(item, side) }
    entries(Store.folders, grid) { name, side -> FolderEntry(name, side) }
    entries(Store.smart, grid) { smart, side -> SmartEntry(smart, side) }
}

private fun LazyListScope.playlists(sort: String, grid: Boolean, ready: Boolean, made: String?, account: List<Item>, problem: String?, again: () -> Unit) {
    if (made != "By YouTube Music") {
        top()
        val played = Store.recentLists.mapIndexed { at, item -> item.listKey to at }.toMap()
        fun LazyListScope.mine() {
            val lists = when (sort) {
                "Recently played" -> Store.playlists.sortedBy { played[it.listId] ?: 99 }; "Recently changed" -> Store.playlists.sortedByDescending { it.updated }; "Name" -> Store.playlists.sortedBy { Item.plain(it.name) }; else -> Store.playlists
            }.sortedByDescending { it.pinned }.filter { !ready || it.items.any { song -> Downloads.contains(song.videoId) } }
            entries(lists.filter { it.folder == null }, grid) { list, side -> PhoneEntry(list, side) }
            if (!ready) { entries(Store.folders, grid) { name, side -> FolderEntry(name, side) }; entries(Store.smart, grid) { smart, side -> SmartEntry(smart, side) } }
            else entries(lists.filter { it.folder != null }, grid) { list, side -> PhoneEntry(list, side) }
        }
        mine()
    }
    if (made == "By you" || ready) return
    val saved = Store.saved.filter { it.kind == Kind.playlist }
    entries(saved, grid) { item, side -> SavedEntry(item, side, "Saved playlist" + if (item.subtitle.isEmpty()) "" else " · ${item.subtitle}") }
    entries(account.filter { one -> one.kind == Kind.playlist && saved.none { it.listKey == one.listKey } }, grid) { item, side -> SavedEntry(item, side, "saved in YouTube Music") }
    if (problem != null) item { Problem("Your YouTube Music playlists did not load: $problem", again) }
    else if (made != null && saved.isEmpty() && account.none { it.kind == Kind.playlist }) item { Words("Save a playlist from YouTube Music with + on its page, and it shows here.", 16, color = Look.dim, lines = 3, modifier = Modifier.padding(vertical = 20.dp)) }
}

private fun LazyListScope.albums(sort: String, grid: Boolean, account: List<Item>) {
    fun sorted(all: List<Item>) = when (sort) { "Title" -> all.sortedBy { Item.plain(it.title) }; "Artist" -> all.sortedBy { Item.plain(it.artist.ifEmpty { it.subtitle }) }; else -> all }
    val saved = sorted(Store.saved.filter { it.kind == Kind.album }); val theirs = sorted(account.filter { one -> one.kind == Kind.album && saved.none { it.listKey == one.listKey } })
    for ((title, all) in listOf("Saved in this app" to saved, "In your YouTube Music account" to theirs)) if (all.isNotEmpty()) { item { Header(title) }; entries(all, grid) { item, side -> SavedEntry(item, side, item.artist.ifEmpty { item.subtitle }) } }
    if (saved.isEmpty() && theirs.isEmpty()) item { Words("Save an album with + on its page. Albums saved in your YouTube Music account appear here once you are signed in.", 16, color = Look.dim, lines = 4, modifier = Modifier.padding(vertical = 20.dp)) }
}

private fun LazyListScope.artists(sort: String, grid: Boolean) {
    val following = if (sort == "Name") Store.followed.sortedBy { Item.plain(it.title) } else Store.followed
    if (following.isNotEmpty()) { item { Header("Following") }; entries(following, grid) { artist, side -> SavedEntry(artist, side, "Artist you follow") } }
    val top = Listening.byArtist(Store.history).take(50)
    if (top.isNotEmpty()) {
        item { Header("Played most") }
        entries(top, grid) { (name, plays), side ->
            val song = plays.firstOrNull { it.item.artistId != null }?.item ?: plays.first().item
            val picture = Store.followed.firstOrNull { Item.plain(it.title) == Item.plain(name) }?.thumbnail ?: song.thumbnail
            LibraryEntry(name, Listening.plays(plays.size), side, centered = true, hold = { Ui.sheet = { OptionHead(Item(Kind.artist, name, thumbnail = picture)); TopSongRows(name, song.artistId) } }, cover = { Cover(picture, it, round = true) }) { Ui.openArtist(song.copy(artist = name)) }
        }
    }
    if (following.isEmpty() && top.isEmpty()) item { Words("Artists you follow and the ones you play most appear here. Follow an artist from their page.", 16, color = Look.dim, lines = 3, modifier = Modifier.padding(vertical = 20.dp)) }
}

private fun LazyListScope.downloaded() {
    item { LibraryEntry("Downloads", "${songs(Downloads.count)} ready", cover = { Box(Modifier.size(it).background(Look.surface, RoundedCornerShape(5.dp)), Alignment.Center) { Icon(Icons.Rounded.DownloadForOffline, null, Modifier.size(28.dp), Look.accent) } }) { Ui.open(Route.More("Downloads")) } }
    offlineLists(offlineGroups())
    val songs = Downloads.saved.map { it.item }
    if (songs.isNotEmpty()) { item { Header("Ready to play") }; itemsIndexed(songs) { at, song -> ItemRow(song, seconds = true) { Player.play(songs, at, "Downloads") } } }
}
