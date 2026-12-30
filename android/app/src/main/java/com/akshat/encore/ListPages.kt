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
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.*
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.*
import androidx.compose.foundation.gestures.*
import kotlinx.coroutines.*

@Composable
fun RoutePage(route: Route) = when (route) {
    is Route.List -> CollectionPage(route.item)
    is Route.ArtistPage -> ArtistScreen(route.item)
    is Route.Phone -> PhoneList(route.id)
    Route.Liked -> Titled("Liked songs") { SongList(Store.liked, "Liked songs", Store.likedList, "Songs you like show here.") }
    Route.History -> Titled("Listening history") { History() }
    Route.Stats -> Titled("Your stats") { Stats() }
    Route.Later -> Titled("Listen later") { Rows(Store.later, "Songs, albums and playlists kept for later show here.") }
    Route.Hidden -> Titled("Hidden") { Rows(Store.hidden, "Hidden songs are skipped. None are hidden.") }
    Route.Settings -> Titled("Settings") { Settings() }
    Route.MadeForYou -> Titled("Made for you") { MixGrid() }
    is Route.Browse -> BrowsePage(route)
    is Route.All -> Titled(route.shelf.title) { AllOf(route.shelf) }
}

private fun back() { Ui.path.let { if (it.isNotEmpty()) it.removeAt(it.lastIndex) } }

@Composable
fun Titled(title: String, action: @Composable () -> Unit = {}, content: @Composable ColumnScope.() -> Unit) = Column(Modifier.fillMaxSize().statusBarsPadding()) {
    Row(Modifier.height(48.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        IconTap(Icons.AutoMirrored.Rounded.ArrowBack, "Back") { back() }
        Words(title, 19, FontWeight.Bold, modifier = Modifier.weight(1f))
        action()
    }
    content()
}

@Composable
private fun Rows(items: List<Item>, empty: String) = LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
    if (items.isEmpty()) item { Words(empty, 14, color = Look.dim, lines = 3, modifier = Modifier.padding(vertical = 30.dp)) }
    items(items) { ItemRow(it) { Ui.openOrPlay(it) } }
}

/** A list of songs from the phone, with its buttons and a find field when it is long. */
@Composable
fun SongList(songs: List<Item>, name: String, source: Item?, empty: String, head: (@Composable () -> Unit)? = null) {
    var find by rememberSaveable { mutableStateOf("") }
    LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
        if (head != null) item { head() }
        if (songs.isEmpty()) item { Words(empty, 14, color = Look.dim, lines = 3, modifier = Modifier.padding(vertical = 30.dp)) }
        else item {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Words(songs(songs.size), 13, color = Look.dim, modifier = Modifier.weight(1f))
                PlayButtons(source, { Player.shuffle(songs, name, source) }) { Player.play(songs, 0, name, source) }
            }
        }
        if (songs.size >= 15) item { Box(Modifier.wide()) { FindField("Find in this list", find) { find = it } } }
        itemsIndexed(songs) { index, song -> if (song.matches(find)) ItemRow(song) { Player.play(songs, index, name, source) } }
    }
}

@Composable
fun PlayCircle(playing: Boolean, action: () -> Unit) = Box(Modifier.size(48.dp).clip(CircleShape).background(Look.accent).clickable(onClick = action), Alignment.Center) {
    Icon(if (playing) Icons.Rounded.Pause else Icons.Rounded.PlayArrow, if (playing) "Pause" else "Play", Modifier.size(30.dp), Color.Black)
}

@Composable
private fun PlayButtons(source: Item?, shuffle: () -> Unit, play: () -> Unit) {
    val mine = source != null && Player.fromList?.listKey == source.listKey && Player.now != null
    IconTap(Icons.Rounded.Shuffle, "Shuffle", if (mine && Player.shuffled) Look.accent else Color.White, 26.dp) { if (mine) Player.toggleShuffle() else shuffle() }
    Spacer(Modifier.width(10.dp))
    PlayCircle(mine && Player.playing) { if (mine) Player.toggle() else play() }
}

/** An album or playlist from YouTube Music. */
@Composable
private fun CollectionPage(item: Item) {
    val page = load(item.browseId) { Music.collection(item.browseId!!) }
    val shown = page.value
    val list = item.copy(title = shown?.title ?: item.title, thumbnail = shown?.thumbnail ?: item.thumbnail, playlistId = shown?.playlistId ?: item.playlistId, artist = shown?.artist ?: item.artist,
        subtitle = item.subtitle.ifEmpty { shown?.artist ?: "" }, kind = shown?.kind ?: item.kind)
    var find by rememberSaveable { mutableStateOf("") }
    Tinted(list) {
        if (shown == null) item { page.problem?.let { Problem(it, page.again) } ?: Loading() }
        else {
            item {
                Column(Modifier.fillMaxWidth()) {
                    Box(Modifier.fillMaxWidth().padding(bottom = 18.dp), Alignment.Center) { Cover(list.artwork(600), 248.dp, modifier = Modifier.shadow(20.dp)) }
                    Words(shown.title, 24, FontWeight.Bold, lines = 3)
                    if (shown.artist.isNotEmpty()) Words(shown.artist, 14, FontWeight.Bold, modifier = Modifier.tap { shown.artistId?.let { Ui.open(Route.ArtistPage(Item(Kind.artist, shown.artist, browseId = it))) } }.padding(vertical = 6.dp))
                    Words(listOf(shown.subtitle, shown.detail).filter { it.isNotEmpty() }.joinToString(" • "), 13, color = Look.dim, lines = 2)
                    Row(Modifier.padding(vertical = 6.dp).offset((-8).dp), verticalAlignment = Alignment.CenterVertically) {
                        val saved = Store.isSaved(list)
                        IconTap(if (saved) Icons.Rounded.CheckCircle else Icons.Rounded.AddCircleOutline, if (saved) "Remove from library" else "Save to library", if (saved) Look.accent else Color.White) {
                            Store.toggleSaved(list); Notice.show(if (saved) "Removed from Your Library" else "Added to Your Library")
                        }
                        IconTap(Icons.Rounded.MoreHoriz, "More") { Ui.options = list }
                        Spacer(Modifier.weight(1f))
                        PlayButtons(list, { Player.shuffle(shown.tracks, shown.title, list) }) { Player.play(shown.tracks, 0, shown.title, list) }
                        Spacer(Modifier.width((-8).dp.coerceAtLeast(0.dp)))
                    }
                }
            }
            if (shown.tracks.size >= 15) item { Box(Modifier.wide()) { FindField("Find in ${shown.kind}", find) { find = it } } }
            itemsIndexed(shown.tracks) { index, track ->
                if (track.matches(find)) ItemRow(track, cover = shown.kind != Kind.album, number = if (shown.kind == Kind.album) index + 1 else null) { Player.play(shown.tracks, index, shown.title, list) }
            }
            if (shown.tracks.isEmpty()) item { Words("This list has no songs to show.", color = Look.dim, modifier = Modifier.padding(vertical = 30.dp)) }
            items(shown.more) { ShelfPart(it) }
        }
    }
}

/** A page whose top takes the cover's colour, with the back button over it. */
@Composable
private fun Tinted(item: Item, content: LazyListScope.() -> Unit) {
    val color = Hues.paint(hueOf(item.artwork(200), item.title))
    val list = rememberLazyListState()
    val past by remember { derivedStateOf { list.firstVisibleItemIndex > 0 || list.firstVisibleItemScrollOffset > 700 } }
    Box(Modifier.fillMaxSize()) {
        LazyColumn(Modifier.fillMaxSize().drawBehind {
            val top = if (list.firstVisibleItemIndex == 0) list.firstVisibleItemScrollOffset.toFloat() else 9999f
            translate(top = -top) { drawRect(Brush.verticalGradient(listOf(color, Look.page), 0f, 420.dp.toPx()), size = size.copy(height = 420.dp.toPx())) }
        }, list, PaddingValues(start = 16.dp, end = 16.dp, top = WindowInsets.statusBars.asPaddingValues().calculateTopPadding() + 48.dp, bottom = dockSpace), content = content)
        Row(Modifier.fillMaxWidth().background(if (past) color else Color.Transparent).statusBarsPadding().height(48.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconTap(Icons.AutoMirrored.Rounded.ArrowBack, "Back") { back() }
            if (past) Words(item.title, 16, FontWeight.Bold, modifier = Modifier.weight(1f))
        }
    }
}

@Composable
private fun PhoneList(id: String) {
    val list = Store.playlist(id) ?: return Titled("Playlist") { Words("This playlist was deleted.", color = Look.dim, modifier = Modifier.padding(16.dp)) }
    var editing by rememberSaveable { mutableStateOf(false) }
    Titled("", { if (list.items.isNotEmpty()) Words(if (editing) "Done" else "Edit", 15, FontWeight.Bold, modifier = Modifier.tap { editing = !editing }.padding(12.dp)); IconTap(Icons.Rounded.MoreHoriz, "More") { Ui.options = list.asItem } }) {
        if (editing) LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 4.dp, bottom = dockSpace)) {
            itemsIndexed(list.items) { index, song ->
                fun move(by: Int) = Store.change(id) { it.copy(items = it.items.toMutableList().apply { if (index + by in indices) add(index + by, removeAt(index)) }) }
                ItemRow(song, more = false, trailing = {
                    IconTap(Icons.Rounded.KeyboardArrowUp, "Move up") { move(-1) }
                    IconTap(Icons.Rounded.KeyboardArrowDown, "Move down") { move(1) }
                    IconTap(Icons.Rounded.RemoveCircleOutline, "Remove", Color(0xFFFF6B6B)) {
                        val before = list.items
                        Store.change(id) { it.copy(items = it.items.filterIndexed { at, _ -> at != index }) }
                        Notice.show("Removed ${song.title}", "Undo") { Store.change(id) { it.copy(items = before) } }
                    }
                }) {}
            }
        } else SongList(list.items, list.name, list.asItem, "Add songs with a song's ⋯ menu, Add to playlist.") {
            Box(Modifier.fillMaxWidth().padding(bottom = 18.dp), Alignment.Center) { ListCover(list, 232.dp) }
            Words(list.name, 24, FontWeight.Bold, lines = 3)
            list.about?.let { Words(it, 13, color = Look.dim, lines = 4) }
        }
    }
}

@Composable
private fun ArtistScreen(item: Item) {
    val page = load(item.browseId) { Music.artist(item.browseId!!) }
    val artist = page.value
    val list = rememberLazyListState()
    val past by remember { derivedStateOf { list.firstVisibleItemIndex > 0 } }
    val shownItem = item.copy(title = artist?.name ?: item.title, thumbnail = artist?.thumbnail ?: item.thumbnail)
    Box(Modifier.fillMaxSize()) {
        LazyColumn(state = list, contentPadding = PaddingValues(bottom = dockSpace)) {
            item {
                BoxWithConstraints(Modifier.fillMaxWidth().height(320.dp)) {
                    Cover(shownItem.artwork(900), maxWidth, 0.dp)
                    Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0.3f to Color.Transparent, 1f to Look.page)))
                    Column(Modifier.align(Alignment.BottomStart).padding(horizontal = 16.dp)) {
                        Words(shownItem.title, 40, FontWeight.Black, lines = 2)
                        Words(artist?.detail ?: "", 13, color = Look.onTile)
                    }
                }
            }
            if (artist == null) item { page.problem?.let { Problem(it, page.again) } ?: Loading() }
            else {
                item {
                    Row(Modifier.padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                        val on = Store.isFollowed(shownItem)
                        Box(Modifier.border(1.dp, Color(0x80FFFFFF), CircleShape).clip(CircleShape).clickable { Store.toggleFollow(shownItem) }.padding(horizontal = 16.dp, vertical = 7.dp)) { Words(if (on) "Following" else "Follow", 13, FontWeight.Bold) }
                        IconTap(Icons.Rounded.MoreHoriz, "More") { Ui.options = shownItem }
                        artist.radio?.let { mix -> IconTap(Icons.Rounded.Radio, "Artist mix") { Player.play(mix) } }
                        Spacer(Modifier.weight(1f))
                        val songs = artist.shelves.firstOrNull { it.rows }?.items ?: emptyList()
                        PlayButtons(shownItem, { artist.shuffle?.let { Player.play(it) } ?: Player.shuffle(songs, artist.name, shownItem) }) {
                            if (songs.isEmpty()) artist.radio?.let { Player.play(it) } else Player.play(songs, 0, artist.name, shownItem)
                        }
                    }
                }
                items(artist.shelves) { Column(Modifier.padding(horizontal = 16.dp)) { ShelfPart(it) } }
                if (artist.about.isNotEmpty()) item { Column(Modifier.padding(horizontal = 16.dp)) { Header("About"); var open by remember { mutableStateOf(false) }; Words(artist.about, 14, color = Look.dim, lines = if (open) 200 else 4, modifier = Modifier.tap { open = !open }) } }
            }
        }
        Row(Modifier.fillMaxWidth().background(if (past) Look.page else Color.Transparent).statusBarsPadding().height(48.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconTap(Icons.AutoMirrored.Rounded.ArrowBack, "Back") { back() }
            if (past) Words(shownItem.title, 16, FontWeight.Bold)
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
    LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
        if (page.value == null && page.problem == null) item { Loading() }
        else if (items.first().isTrack) itemsIndexed(items) { index, item -> ItemRow(item) { Player.play(items, index, shelf.title) } }
        else items(items.chunked(2)) { row ->
            BoxWithConstraints(Modifier.padding(bottom = 16.dp)) {
                val side = (maxWidth - 14.dp) / 2
                Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) { for (item in row) ItemCard(item, side) { Ui.openOrPlay(item) } }
            }
        }
    }
}

@Composable
private fun MixGrid() {
    val mixes = Mixes.all(Store.history, Store.liked)
    LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
        if (mixes.isEmpty()) item { Words("Play some music first: mixes are made from what you listen to.", 14, color = Look.dim, lines = 3, modifier = Modifier.padding(vertical = 30.dp)) }
        items(mixes.chunked(2)) { row ->
            BoxWithConstraints(Modifier.padding(bottom = 16.dp)) {
                val side = (maxWidth - 14.dp) / 2
                Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) { for (mix in row) MixCard(mix, side) }
            }
        }
    }
}
