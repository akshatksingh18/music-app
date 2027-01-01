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
    Route.History -> HistoryPage()
    Route.Stats -> StatsPage()
    Route.Later -> LaterPage()
    Route.Hidden -> HiddenPage()
    Route.Settings -> SettingsPage()
    Route.MadeForYou -> MadeForYouPage()
    is Route.Browse -> BrowsePage(route)
    is Route.All -> AllOf(route.shelf)
    is Route.ArtistSongs -> ArtistSongsPage(route.name)
    is Route.Card -> CardPage(route.item)
    is Route.Code -> CodePage(route.item)
    is Route.Folder -> FolderPage(route.name)
    Route.LibrarySearch -> LibrarySearch()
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

/** A playlist on the phone. */
@Composable
private fun PhoneList(id: String) {
    val list = Store.playlist(id) ?: return Titled("Playlist") { Column(Modifier.padding(16.dp)) { Empty("This playlist was deleted.") } }
    val source = list.asItem
    val tools = rememberTools(source.listKey)
    val songs = tools.showing(list.items)
    val mover = remember { Mover() }
    var missing by rememberSaveable { mutableStateOf(false) }
    val editing = tools.picked != null
    fun put(items: List<Item>) = Store.change(id) { it.copy(items = items) }
    fun take(at: Set<Int>) { val before = list.items; put(before.filterIndexed { index, _ -> index !in at }); Notice.show(if (at.size == 1) "Removed ${before[at.first()].title}" else "Removed ${songs(at.size)}", "Undo") { put(before) } }
    fun note(song: Item) { val one = song.videoId ?: return
        Ui.naming = Ui.Naming("Song note", list.notes[one] ?: "", "Note", 5, text = "Shown under the song and in Share song list. Leave it empty to remove it.") { text -> Store.change(id) { it.copy(notes = if (text.isBlank()) it.notes - one else it.notes + (one to text.trim())) } } }
    fun add() { Ui.sheet = null; Ui.adding = id }
    val picked = tools.picked ?: emptySet()
    val whole = tools.whole
    val find = list.items.size > 8 || tools.find.isNotEmpty()
    BackHandler(editing) { tools.picked = null }
    val suggested = suggestions(list)
    ListPage(
        source, list.name, tools, if (missing) emptyList() else songs, Hues.paint(hueOf(list.items.firstOrNull()?.artwork(200), list.name)), if (find) "Find in playlist" else null,
        play = if (songs.isEmpty()) null else ({ Player.play(Store.playable(songs), 0, list.name, source) }), shuffle = { Player.shuffle(songs, list.name, source) },
        cover = { ListCover(list, 238.dp) },
        lines = {
            Words(Rules.length(list.items), 13, color = Look.dim)
            if (list.playsPrivate) Marked(Icons.Rounded.VisibilityOff, "Plays kept private")
            if (list.collectsLikes) Marked(Icons.Rounded.FavoriteBorder, "Songs you like go here too")
            list.about?.let { Words(it, 15, color = Look.dim, lines = 20, modifier = Modifier.tap(label = "Edits the description") { describe(list) }) }
        },
        left = { PeekCover(list.items.firstOrNull()?.thumbnail); DownloadTap(list.items, source); IconTap(Icons.Rounded.MoreHoriz, "More", Look.dim) { phonePageMenu(list) } },
        before = listOf(
            { Continue(Store.playable(songs), list.name, source) },
            { if (!editing) Chips {
                IconPill("Add", Icons.Rounded.Add, "Add songs") { add() }
                if (list.items.isNotEmpty()) { IconPill("Edit", Icons.AutoMirrored.Rounded.FormatListBulleted, "Edit songs") { missing = false; tools.picked = emptySet() }; SortPill(tools) }
                IconPill("Name & details", Icons.Rounded.Edit) { Ui.menu(source) { NamingRows(list) } }
                FilterPills(tools, list.items)
            } },
            { Availability(list, missing, editing) { missing = it } },
        ),
        pick = if (!editing) null else ({
            val at = list.items.withIndex().filter { it.value.videoId in picked }.map { it.index }.toSet()
            PickBar(at.map { list.items[it] }, null, id, move = if (!whole) null else ({ top ->
                val (chosen, rest) = list.items.withIndex().partition { it.index in at }; put((if (top) chosen + rest else rest + chosen).map { it.value })
            })) { take(at); tools.picked = emptySet() }
        }),
        done = if (editing) ({ tools.picked = null }) else null, mover = mover,
        row = { index, song ->
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.weight(1f)) {
                    ToolSong(tools, song, note = list.notes[song.videoId], swipes = queueSwipes(song) + Swipe("Note", Icons.AutoMirrored.Rounded.Notes, Color(0xFF5E5CE6)) { note(song) }, left = if (whole) removeSwipe("Delete") { take(setOf(index)) } else null, more = !editing) { Player.play(songs, index, list.name, source) }
                }
                if (editing && whole) Bars(mover, "song", index, songs.size, song.title) { from, to -> if (to in list.items.indices) put(list.items.toMutableList().apply { add(to, removeAt(from)) }) }
            }
        },
    ) {
        if (missing) return@ListPage
        if (list.items.isEmpty()) item { Column(Modifier.padding(vertical = 12.dp), Arrangement.spacedBy(10.dp)) { Words("Add songs here, or choose Add to playlist from a song’s menu.", 16, color = Look.dim, lines = 3); Solid("Add songs") { add() } } }
        else if (songs.isEmpty()) item { Words(if (tools.downloaded && tools.find.isBlank() && tools.artist == null) "No songs downloaded yet." else "No songs match.", 16, color = Look.dim) }
        if (whole && list.items.isNotEmpty() && !Downloads.offline) suggested(this)
    }
}

@Composable
private fun Marked(icon: ImageVector, text: String) = Row(verticalAlignment = Alignment.CenterVertically) { Icon(icon, null, Modifier.size(14.dp), Look.dim); Words(text, 13, color = Look.dim, modifier = Modifier.padding(start = 6.dp)) }

/** Songs that fit a playlist, from the radios of some of its songs. */
@Composable
private fun suggestions(list: Playlist): LazyListScope.() -> Unit {
    var turn by rememberSaveable { mutableIntStateOf(0) }
    val found = load(list.id, turn, list.items.isEmpty()) { if (list.items.isEmpty() || Downloads.offline) emptyList() else Suggest.from(Seeds.spread(list.items), list.items.mapNotNull { it.videoId }.toSet(), 20) }
    val left = found.value?.filter { song -> list.items.none { it.videoId == song.videoId } }?.take(10)
    return {
        item(key = "suggested") { Row(Modifier.fillMaxWidth().padding(top = 24.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) { Words("Recommended songs", 20, FontWeight.Bold, modifier = Modifier.weight(1f)); IconTap(Icons.Rounded.Refresh, "Refresh", Look.accent) { turn++ } } }
        if (left == null) item { found.problem?.let { Words("Suggestions did not load: $it", 13, color = Look.dim, lines = 3) } ?: Loading() }
        else if (left.isEmpty()) item { Words("No suggestions for this playlist yet.", 13, color = Look.dim) }
        items(left ?: emptyList(), key = { "suggest:${it.id}" }) { song -> ItemRow(song, trailing = { IconTap(Icons.Rounded.AddCircleOutline, "Add to ${list.name}", Look.dim) { Store.add(list.id, listOf(song)) } }) { Player.play(song, "Suggested for ${list.name}") } }
        item { Words("From YouTube Music's radios for songs in this playlist.", 12, color = Look.dim, lines = 2, modifier = Modifier.padding(vertical = 8.dp)) }
    }
}

/** How much of a playlist plays offline, and the songs still missing. */
@Composable
private fun Availability(list: Playlist, missing: Boolean, editing: Boolean, show: (Boolean) -> Unit) {
    val all = list.items.distinctBy { it.videoId }
    val (here, gone) = all.partition { Downloads.contains(it.videoId) }
    val coming = gone.filter { Downloads.isQueued(it.videoId) }
    LaunchedEffect(gone.isEmpty()) { if (gone.isEmpty()) show(false) }
    if (here.isEmpty() && coming.isEmpty() && !missing) return
    Column(Modifier.padding(bottom = 6.dp)) {
        Row(Modifier.heightIn(min = 36.dp), verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.weight(1f).tap(label = "Opens downloads") { Ui.open(Route.More("Downloads")) }, verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Rounded.DownloadForOffline, null, Modifier.size(15.dp), Look.accent)
                Words("${here.size} of ${all.size} ready" + if (coming.isEmpty()) "" else " · ${Downloads.reason ?: "${coming.size} downloading"}", 13, color = Look.accent, modifier = Modifier.padding(start = 6.dp))
            }
            if (gone.isNotEmpty()) Words(if (missing) "Show all" else "Missing · ${gone.size}", 13, FontWeight.Bold, Look.dim, modifier = Modifier.tap { if (!editing) show(!missing) }.padding(vertical = 8.dp))
        }
        if (!missing) return@Column
        val known = here.mapNotNull { it.duration }.sum()
        Words(if (here.all { it.duration != null }) "${clock(known)} offline" else if (known > 0) "At least ${clock(known)} offline" else "Duration unavailable", 13, color = Look.dim)
        Row(Modifier.padding(vertical = 8.dp), Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
            val fresh = gone - coming.toSet()
            if (fresh.isNotEmpty()) Solid(if (Downloads.offline) "Queue for later" else "Download missing") { Downloads.add(fresh) }
            if (coming.isNotEmpty()) Words("Cancel ${songs(coming.size)}", 15, color = Look.warn, modifier = Modifier.tap { Downloads.cancel(coming.mapNotNull { it.videoId }) }.padding(vertical = 10.dp))
        }
        for (song in gone) ItemRow(song) { Player.play(song, list.name) }
    }
}

/** Finds songs to put in a playlist; each plus adds one and the sheet stays for the next. */
@Composable
fun ColumnScope.AddSongs(id: String) {
    val list = Store.playlist(id) ?: return
    var text by rememberSaveable { mutableStateOf("") }
    val term = text.trim()
    val found = load(term) { if (term.isEmpty() || Downloads.offline) emptyList() else { delay(400); Music.search(term, Filter.Songs) } }
    val lately = remember { Mixes.recent(Store.history, 30) + Store.liked.take(60) }
    val near = remember(term) { if (term.isEmpty()) lately.distinctBy { it.videoId }.take(60) else Rules.find((Store.liked + lately).distinctBy { it.videoId }, term).take(8) }
    val shown = (near + (found.value ?: emptyList()).filter { it.isTrack }).distinctBy { it.videoId ?: it.id }
    Box(Modifier.fillMaxWidth()) { Words("Add songs", 17, FontWeight.Bold, modifier = Modifier.align(Alignment.Center)); Words("Done", 16, FontWeight.Bold, Look.accent, modifier = Modifier.align(Alignment.CenterEnd).tap { Ui.adding = null }.padding(horizontal = 16.dp, vertical = 8.dp)) }
    FindField("Search for songs", text) { text = it }
    LazyColumn(Modifier.weight(1f), contentPadding = PaddingValues(horizontal = 16.dp)) {
        items(shown, key = { it.id }) { song ->
            val inside = list.items.any { it.videoId == song.videoId }
            fun put() { if (!inside) Store.add(id, listOf(song)) }
            ItemRow(song, more = false, hold = {}, trailing = { IconTap(if (inside) Icons.Rounded.CheckCircle else Icons.Rounded.AddCircleOutline, if (inside) "${song.title} is in the playlist" else "Add ${song.title}", if (inside) Look.accent else Look.dim) { put() } }) { put() }
        }
        if (term.isNotEmpty() && found.value == null && found.problem == null) item { Loading() }
        else if (shown.isEmpty()) item { Words(if (term.isEmpty()) "Search for a song to add." else "No songs match.", 16, color = Look.dim, modifier = Modifier.padding(vertical = 20.dp)) }
    }
}

/** The songs found under an artist's name, when they have no page to open. */
@Composable
private fun ArtistSongsPage(name: String) = Titled(name) {
    val found = load(name) { Music.search(name, Filter.Songs) }
    val all = found.value
    Scrolled {
        if (all == null) item { found.problem?.let { Problem("Songs did not load: $it", found.again) } ?: Loading() }
        else if (all.isEmpty()) item { Empty("No songs found for $name.") }
        else {
            item { Row(Modifier.padding(vertical = 8.dp), Arrangement.spacedBy(10.dp)) { Solid("Play") { Player.play(all, 0, name) }; Soft("Shuffle") { Player.shuffle(all, name) } } }
            itemsIndexed(all) { at, song -> ItemRow(song, seconds = true) { Player.play(all, at, name) } }
        }
    }
}

@Composable
private fun BrowsePage(route: Route.Browse) {
    val page = load(route.id, route.params) { Music.shelves(route.id, route.params) }
    Tinted(Item(Kind.unknown, route.title)) {
        item { Words(route.title, 28, FontWeight.Bold, lines = 2, modifier = Modifier.padding(vertical = 8.dp)) }
        if (page.value == null) item { page.problem?.let { Problem("This page did not load: $it", page.again) } ?: Loading() }
        else if (page.value.isEmpty()) item { Empty("YouTube Music has nothing here right now.") }
        items(page.value ?: emptyList()) { ShelfPart(it) }
    }
}

@Composable
private fun AllOf(shelf: Shelf) = Titled(shelf.title) {
    val link = shelf.more
    val page = load(shelf.id) { if (link == null) emptyList() else Music.shelves(link.browseId, link.params) }
    val shelves = page.value?.filter { it.items.isNotEmpty() }
    val items = shelves?.singleOrNull()?.items ?: shelf.items
    if (page.value == null) { page.problem?.let { Problem("This page did not load: $it", page.again) } ?: Loading(); return@Titled }
    Scrolled {
        if (shelves!!.size > 1) items(shelves) { ShelfPart(it) }
        else if (items.firstOrNull()?.isTrack == true) {
            item { SongsRow(items, shelf.title) }
            itemsIndexed(items) { at, song -> SwipeRow(queueSwipes(song)) { ItemRow(song, seconds = true) { Player.play(items, at, shelf.title) } } }
        } else cards(items)
    }
}

/** The buttons over a page of songs: its first cover, download, more, shuffle and play. */
@Composable
fun SongsRow(songs: List<Item>, name: String) = Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), Arrangement.spacedBy(4.dp), Alignment.CenterVertically) {
    PeekCover(songs.firstOrNull()?.thumbnail); DownloadTap(songs, null)
    IconTap(Icons.Rounded.MoreHoriz, "More", Look.dim) {
        Ui.sheet = { SheetTitle(name); OptionRow("Play next", Icons.AutoMirrored.Rounded.PlaylistPlay) { Player.playNext(songs) }; OptionRow("Add to queue", Icons.AutoMirrored.Rounded.QueueMusic) { Player.addToQueue(songs) } }
    }
    Spacer(Modifier.weight(1f)); PlayButtons(null, { Player.shuffle(songs, name) }) { Player.play(songs, 0, name) }
}

/** Two cards a row. */
fun LazyListScope.cards(items: List<Item>) = items(items.chunked(2)) { row ->
    BoxWithConstraints(Modifier.padding(bottom = 16.dp)) {
        val side = (maxWidth - 14.dp) / 2
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) { for (item in row) ItemCard(item, side) { Ui.openOrPlay(item) } }
    }
}

