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
import androidx.compose.ui.graphics.drawscope.translate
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
fun RoutePage(route: Route) = when (route) {
    is Route.List -> CollectionPage(route.item)
    is Route.ArtistPage -> ArtistScreen(route.item)
    is Route.Phone -> PhoneList(route.id)
    is Route.Smart -> SmartPage(route.id)
    is Route.More -> MorePage(route.page, route.arg)
    Route.Liked -> LikedPage()
    Route.History -> Titled("Listening history") { History() }
    Route.Stats -> StatsPage()
    Route.Later -> LaterPage()
    Route.Hidden -> HiddenPage()
    Route.Settings -> SettingsPage()
    Route.MadeForYou -> Titled("Made for you") { MixGrid() }
    is Route.Browse -> BrowsePage(route)
    is Route.All -> Titled(route.shelf.title) { AllOf(route.shelf) }
}

fun goBack() { Ui.path.let { if (it.isNotEmpty()) it.removeAt(it.lastIndex) } }

@Composable
fun Titled(title: String, action: @Composable () -> Unit = {}, content: @Composable ColumnScope.() -> Unit) = Column(Modifier.fillMaxSize().statusBarsPadding()) {
    Row(Modifier.height(48.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        IconTap(Icons.AutoMirrored.Rounded.ArrowBack, "Back") { goBack() }
        Words(title, 19, FontWeight.Bold, modifier = Modifier.weight(1f))
        action()
    }
    content()
}

/** The usual page body: a margin at the sides, and room for the player at the end. */
@Composable
fun Scrolled(content: LazyListScope.() -> Unit) = LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace), content = content)

@Composable
fun Empty(text: String) = Words(text, 14, color = Look.dim, lines = 4, modifier = Modifier.padding(vertical = 30.dp))

@Composable
private fun LikedPage() = Titled("Liked songs", { if (Store.liked.isNotEmpty()) IconTap(Icons.Rounded.MoreHoriz, "More") { Ui.options = Store.likedList } }) {
    SongList(Store.liked, "Liked songs", Store.likedList, "Songs you like show here.", removeName = "Remove from Liked songs", remove = { Store.unlike(it) })
}

/** An album or playlist from YouTube Music. */
@Composable
private fun CollectionPage(item: Item) {
    val page = load(item.browseId) {
        // Without a connection, what was kept of a downloaded list.
        if (Downloads.offline) Downloads.list(item.listKey)?.let { return@load Collection(it.item.kind, it.item.title, artist = it.item.artist, thumbnail = it.item.thumbnail, playlistId = it.item.playlistId, tracks = it.songs) }
        val page = Music.collection(item.browseId!!)
        // Music videos in place of songs: the album's own playlist names the recordings.
        if (page.kind != Kind.album || page.playlistId == null || page.tracks.none { it.kind == Kind.video }) return@load page
        val own = runCatching { Music.collection("VL${page.playlistId}").tracks }.getOrDefault(emptyList())
        page.copy(tracks = Rules.recordings(page.tracks, own, page.tracks.mapNotNull { it.videoId }.filter { Store.isLiked(it) || Downloads.contains(it) }.toSet()))
    }
    val shown = page.value
    val list = item.copy(title = shown?.title ?: item.title, thumbnail = shown?.thumbnail ?: item.thumbnail, playlistId = shown?.playlistId ?: item.playlistId, artist = shown?.artist ?: item.artist,
        subtitle = item.subtitle.ifEmpty { shown?.artist ?: "" }, kind = shown?.kind ?: item.kind)
    val album = list.kind == Kind.album
    val tools = rememberTools(list.listKey)
    val tracks = remember(shown, tools.find, tools.sort, tools.artist, tools.only, Downloads.saved) { shown?.let { tools.shown(it.tracks) } ?: emptyList() }
    val state = rememberLazyListState()
    Box {
        Tinted(list, state, { if (shown != null) PlayCircleSmall(list) { Player.play(tracks, 0, shown.title, list) } }) {
            if (shown == null) item { page.problem?.let { Problem(it, page.again) } ?: Loading() }
            else {
                item {
                    Column(Modifier.fillMaxWidth()) {
                        Box(Modifier.fillMaxWidth().padding(bottom = 18.dp), Alignment.Center) { Cover(list.artwork(600), 248.dp, modifier = Modifier.shadow(20.dp)) }
                        Words(shown.title, 24, FontWeight.Bold, lines = 3)
                        if (shown.artist.isNotEmpty()) Words(shown.artist, 14, FontWeight.Bold, modifier = Modifier.tap { shown.artistId?.let { Ui.open(Route.ArtistPage(Item(Kind.artist, shown.artist, browseId = it))) } }.padding(vertical = 6.dp))
                        val plays = remember(shown, Store.history) { shown.tracks.mapNotNull { it.videoId }.toSet().let { ids -> Store.history.count { it.item.videoId in ids } } }
                        Words(listOf(shown.subtitle, shown.detail, if (plays > 0) "${Listening.plays(plays)} by you" else "").filter { it.isNotEmpty() }.joinToString(" • "), 13, color = Look.dim, lines = 2)
                        Row(Modifier.padding(vertical = 6.dp).offset((-8).dp), verticalAlignment = Alignment.CenterVertically) {
                            val saved = Store.isSaved(list)
                            IconTap(if (saved) Icons.Rounded.CheckCircle else Icons.Rounded.AddCircleOutline, if (saved) "Remove from library" else "Save to library", if (saved) Look.accent else Color.White) {
                                Store.toggleSaved(list); Notice.show(if (saved) "Removed from Your Library" else "Added to Your Library")
                            }
                            DownloadTap(shown.tracks, list)
                            IconTap(Icons.Rounded.MoreHoriz, "More") { Ui.options = list }
                            Spacer(Modifier.weight(1f))
                            PlayButtons(list, { Player.shuffle(tracks, shown.title, list) }) { Player.play(tracks, 0, shown.title, list) }
                        }
                    }
                }
                item { if (shown.tracks.size >= 15) Box(Modifier.wide()) { FindField("Find in ${kindName(list).lowercase()}", tools.find) { tools.find = it } } }
                if (shown.tracks.isNotEmpty()) stickyHeader { if (tools.picked != null) ChosenBar(tools, tracks) else ToolRow(tools, if (album) emptyList() else shown.tracks, Rules.Sort.entries.filter { it != Rules.Sort.Recent }) }
                itemsIndexed(tracks) { index, track ->
                    ToolSong(tools, track, cover = !album, number = if (album) shown.tracks.indexOf(track) + 1 else null) { Player.play(tracks, index, shown.title, list) }
                }
                if (shown.tracks.isEmpty()) item { Empty("This list has no songs to show.") } else if (tracks.isEmpty()) item { Empty("No matches.") }
                items(shown.more) { ShelfPart(it) }
            }
        }
        if (shown != null) GoToPlaying(state, tracks, 3)
    }
}

@Composable
fun PlayCircleSmall(source: Item, play: () -> Unit) {
    val mine = Player.fromList?.listKey == source.listKey && Player.now != null
    IconTap(if (mine && Player.playing) Icons.Rounded.PauseCircle else Icons.Rounded.PlayCircle, if (mine && Player.playing) "Pause" else "Play", Look.accent, 34.dp) { if (mine) Player.toggle() else play() }
}

/** Keeps a list on the phone, or takes it off again. */
@Composable
fun DownloadTap(songs: List<Item>, source: Item) {
    val name = source.title
    val ids = songs.mapNotNull { it.videoId }
    if (ids.isEmpty()) return
    val all = ids.all { Downloads.contains(it) }; val waiting = ids.any { Downloads.isQueued(it) }
    IconTap(if (all) Icons.Rounded.DownloadDone else if (waiting) Icons.Rounded.Downloading else Icons.Rounded.Download, if (all) "Remove the download" else if (waiting) "Cancel the download" else "Download", if (all || waiting) Look.accent else Color.White) {
        if (all) Ui.asking = Ui.Asking("Remove the download?", "$name stays in your library; its ${songs(ids.size)} leave this phone.", "Remove") { Downloads.forgetList(source.listKey); Downloads.remove(ids) } else if (waiting) Downloads.cancel(ids) else Downloads.add(songs, name, source)
    }
}

/** A page whose top takes the cover's colour, with the back button over it. */
@Composable
fun Tinted(item: Item, list: LazyListState = rememberLazyListState(), bar: @Composable () -> Unit = {}, content: LazyListScope.() -> Unit) {
    val color = Hues.paint(hueOf(item.artwork(200), item.title))
    val past by remember { derivedStateOf { list.firstVisibleItemIndex > 0 || list.firstVisibleItemScrollOffset > 700 } }
    val top = WindowInsets.statusBars.asPaddingValues().calculateTopPadding() + 48.dp
    Column(Modifier.fillMaxSize().drawBehind {
        val moved = if (list.firstVisibleItemIndex == 0) list.firstVisibleItemScrollOffset.toFloat() else 9999f
        translate(top = -moved) { drawRect(Brush.verticalGradient(listOf(color, Look.page), 0f, 420.dp.toPx()), size = size.copy(height = 420.dp.toPx())) }
    }) {
        Row(Modifier.fillMaxWidth().background(if (past) color else Color.Transparent).height(top).statusBarsPadding().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconTap(Icons.AutoMirrored.Rounded.ArrowBack, "Back") { goBack() }
            if (past) { Words(item.title, 16, FontWeight.Bold, modifier = Modifier.weight(1f)); bar() }
        }
        LazyColumn(Modifier.fillMaxSize(), list, PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace), content = content)
    }
}

@Composable
private fun PhoneList(id: String) {
    val list = Store.playlist(id) ?: return Titled("Playlist") { Column(Modifier.padding(16.dp)) { Empty("This playlist was deleted.") } }
    var editing by rememberSaveable { mutableStateOf(false) }
    Titled("", { if (list.items.isNotEmpty()) Words(if (editing) "Done" else "Edit", 15, FontWeight.Bold, modifier = Modifier.tap { editing = !editing }.padding(12.dp)); IconTap(Icons.Rounded.MoreHoriz, "More") { Ui.options = list.asItem } }) {
        if (editing) EditSongs(list) else SongList(
            list.items, list.name, list.asItem, "Add songs with Add songs above, or a song's ⋯ menu.", list.notes, "Remove from this playlist", { Store.removeFrom(id, it) }, { if (list.items.isNotEmpty()) item { Suggested(list) } },
        ) {
            Column {
                Box(Modifier.fillMaxWidth().padding(bottom = 18.dp), Alignment.Center) { ListCover(list, 232.dp) }
                Words(list.name, 24, FontWeight.Bold, lines = 3)
                list.about?.let { Words(it, 13, color = Look.dim, lines = 4) }
                Row(Modifier.padding(top = 10.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                    Pill("Add songs", false) { Ui.open(Route.More("Add songs", id)) }
                    Pill("Rename", false) { Ui.naming = Ui.Naming("Rename playlist", list.name) { name -> if (name.isNotBlank()) Store.change(id) { it.copy(name = name.trim()) } } }
                    Spacer(Modifier.weight(1f)); DownloadTap(list.items, list.asItem)
                }
                val here = list.items.count { Downloads.contains(it.videoId) }
                if (here in 1 until list.items.size) Row(Modifier.fillMaxWidth().tap { Downloads.add(list.items, list.name, list.asItem) }.padding(top = 8.dp)) { Words("$here of ${list.items.size} on this phone. ", 13, color = Look.dim); Words("Get the rest", 13, FontWeight.Bold, Look.accent) }
            }
        }
    }
}

@Composable
private fun EditSongs(list: Playlist) = LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 4.dp, bottom = dockSpace)) {
    fun put(items: List<Item>) = Store.change(list.id) { it.copy(items = items) }
    itemsIndexed(list.items) { index, song ->
        fun move(to: Int) { if (to in list.items.indices) put(list.items.toMutableList().apply { add(to, removeAt(index)) }) }
        ItemRow(song, more = false, trailing = {
            IconTap(Icons.Rounded.VerticalAlignTop, "Move to the top", box = 38.dp, size = 20.dp) { move(0) }
            IconTap(Icons.Rounded.KeyboardArrowUp, "Move up", box = 38.dp) { move(index - 1) }
            IconTap(Icons.Rounded.KeyboardArrowDown, "Move down", box = 38.dp) { move(index + 1) }
            IconTap(Icons.Rounded.RemoveCircleOutline, "Remove", Look.warn, box = 38.dp) {
                val before = list.items
                put(before.filterIndexed { at, _ -> at != index })
                Notice.show("Removed ${song.title}", "Undo") { put(before) }
            }
        }) {}
    }
}

/** Songs that fit a playlist, from the radios of its three newest. */
@Composable
private fun Suggested(list: Playlist) {
    var turn by remember { mutableIntStateOf(0) }
    val found = load(list.id, turn) {
        val newest = (if (list.addsToTop) list.items else list.items.reversed()).drop(turn * 3).take(3).ifEmpty { list.items.shuffled().take(3) }
        Suggest.from(newest, list.items.mapNotNull { it.videoId }.toSet(), 20)
    }
    val left = (found.value ?: return).filter { song -> list.items.none { it.videoId == song.videoId } }.take(6)
    if (left.isEmpty()) return
    Column {
        Header("Suggested songs", "Refresh") { turn++ }
        for (song in left) ItemRow(song, trailing = { IconTap(Icons.Rounded.AddCircleOutline, "Add ${song.title}") { Store.add(list.id, listOf(song)); Notice.show("Added to ${list.name}") } }) { Player.play(song) }
    }
}

/** Finds songs to put in a playlist, without leaving it. */
@Composable
fun AddSongs(id: String) {
    val list = Store.playlist(id) ?: return
    var text by rememberSaveable { mutableStateOf("") }
    val term = text.trim()
    val found = load(term) { if (term.length < 2) emptyList() else { delay(400); Music.search(term, Filter.Songs) } }
    val mine = remember(term, Store.liked, Store.history) { Rules.find((Mixes.recent(Store.history, 60) + Store.liked).distinctBy { it.videoId }, term) }
    Titled("Add to ${list.name}", { Words("Done", 15, FontWeight.Bold, Look.accent, modifier = Modifier.tap { goBack() }.padding(12.dp)) }) {
        FindField("Search songs", text) { text = it }
        Scrolled {
            @Composable fun Choice(song: Item) { val inside = list.items.any { it.videoId == song.videoId }; ItemRow(song, more = false, trailing = { IconTap(if (inside) Icons.Rounded.CheckCircle else Icons.Rounded.AddCircleOutline, if (inside) "Remove" else "Add", if (inside) Look.accent else Color.White) { Store.toggleIn(id, song) } }) { Store.toggleIn(id, song) } }
            if (mine.isNotEmpty()) item { Header("Liked and played") }
            items(mine.take(if (term.isEmpty()) 60 else 6)) { Choice(it) }
            if (term.isNotEmpty()) item { Header("YouTube Music") }
            items(found.value ?: emptyList()) { Choice(it) }
            if (term.isNotEmpty() && found.value == null) item { found.problem?.let { Problem(it, found.again) } ?: Loading() }
        }
    }
}

@Composable
private fun BrowsePage(route: Route.Browse) {
    val page = load(route.id, route.params) { Music.shelves(route.id, route.params) }
    Tinted(Item(Kind.unknown, route.title)) {
        item { Words(route.title, 28, FontWeight.Bold, lines = 2, modifier = Modifier.padding(vertical = 8.dp)) }
        if (page.value == null) item { page.problem?.let { Problem(it, page.again) } ?: Loading() }
        items(page.value ?: emptyList()) { ShelfPart(it) }
    }
}

@Composable
private fun AllOf(shelf: Shelf) {
    val link = shelf.more
    val page = load(shelf.id) { if (link == null) emptyList() else Music.shelves(link.browseId, link.params) }
    val items = page.value?.flatMap { it.items }?.takeIf { it.isNotEmpty() } ?: shelf.items
    if (page.value == null && page.problem == null) Loading()
    else if (items.firstOrNull()?.isTrack == true) SongList(items.filter { it.isTrack }, shelf.title, null, "")
    else Scrolled { cards(items) }
}

/** Two cards a row. */
fun LazyListScope.cards(items: List<Item>) = items(items.chunked(2)) { row ->
    BoxWithConstraints(Modifier.padding(bottom = 16.dp)) {
        val side = (maxWidth - 14.dp) / 2
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) { for (item in row) ItemCard(item, side) { Ui.openOrPlay(item) } }
    }
}

@Composable
private fun MixGrid() {
    val mixes = remember(Store.history, Store.liked, Suggest.discover) { Mixes.all(Store.history, Store.liked) }
    Scrolled {
        if (mixes.isEmpty()) item { Empty("Play some music first: mixes are made from what you listen to.") }
        items(mixes.chunked(2)) { row ->
            BoxWithConstraints(Modifier.padding(bottom = 16.dp)) {
                val side = (maxWidth - 14.dp) / 2
                Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) { for (mix in row) MixCard(mix, side) }
            }
        }
    }
}
