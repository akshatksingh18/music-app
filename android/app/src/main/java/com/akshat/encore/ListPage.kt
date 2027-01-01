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
import androidx.compose.ui.semantics.*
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

/**
 * A list's page: its find field hidden over the cover until pulled down, the cover, name and lines,
 * its buttons, then the songs. The name and Play come into the bar as the cover leaves, with the way
 * back to the song playing while its row is out of sight.
 */
@Composable
fun ListPage(
    source: Item, title: String, tools: ListTools, songs: List<Item>?, wash: Color, hint: String? = null, size: Int = 24, bar: Boolean = true,
    play: (() -> Unit)? = null, shuffle: () -> Unit = {}, cover: (@Composable () -> Unit)? = null, lines: @Composable ColumnScope.() -> Unit = {}, left: @Composable RowScope.() -> Unit = {},
    before: List<@Composable () -> Unit> = emptyList(), pick: (@Composable () -> Unit)? = null, done: (() -> Unit)? = null, mover: Mover = remember { Mover() },
    row: @Composable (Int, Item) -> Unit, foot: LazyListScope.() -> Unit = {},
) {
    val state = rememberLazyListState(if (hint != null) 1 else 0)
    val scope = rememberCoroutineScope()
    LaunchedEffect(hint != null, songs != null) { if (hint != null && songs != null && tools.find.isEmpty() && state.firstVisibleItemIndex == 0) state.scrollToItem(1) }
    val ready by rememberUpdatedState(songs != null)
    val past by remember { derivedStateOf { val info = state.layoutInfo; ready && info.totalItemsCount > 0 && info.visibleItemsInfo.none { (it.key == "head" && it.offset + it.size > 0) || it.key == "find" } } }
    val keys = remember(songs) { rowKeys("song", songs ?: emptyList()) }
    val at = songs?.indexOfFirst { isNow(it) } ?: -1
    val first = (if (hint != null) 1 else 0) + 2 + before.size
    val nowKey by rememberUpdatedState(keys.getOrNull(at))
    val away by remember { derivedStateOf { nowKey != null && state.layoutInfo.totalItemsCount > 0 && state.layoutInfo.visibleItemsInfo.none { it.key == nowKey } } }
    val body: LazyListScope.() -> Unit = {
        if (songs != null) {
            if (hint != null) item(key = "find") { Box(Modifier.wide()) { FindField(hint, tools.find) { tools.find = it } } }
            item(key = "head") {
                Column(Modifier.fillMaxWidth().padding(top = if (cover == null) 24.dp else 8.dp)) {
                    if (cover != null) Box(Modifier.fillMaxWidth().padding(bottom = 18.dp), Alignment.Center) { Box(Modifier.shadow(20.dp)) { cover() } }
                    if (bar) Words(title, size, FontWeight.Bold, lines = 3)
                }
            }
            item(key = "buttons") {
                Column {
                    Column(Modifier.padding(top = 6.dp), Arrangement.spacedBy(6.dp), content = lines)
                    Row(Modifier.fillMaxWidth().padding(top = 4.dp, bottom = 4.dp), Arrangement.spacedBy(4.dp), Alignment.CenterVertically) {
                        left(); Spacer(Modifier.weight(1f))
                        Box(Modifier.alpha(if (play == null) 0.4f else 1f)) { Row(verticalAlignment = Alignment.CenterVertically) { PlayButtons(source, { if (play != null) shuffle() }) { play?.invoke() } } }
                    }
                }
            }
            before.forEachIndexed { index, part -> item(key = "before$index") { part() } }
            itemsIndexed(mover.shown("song", songs.withIndex().toList()), key = { _, it -> keys.getOrElse(it.index) { _ -> "song$it" } }) { _, one -> Box(Modifier.animateItem()) { row(one.index, one.value) } }
        }
        foot()
    }
    Column(Modifier.fillMaxSize().then(if (!bar) Modifier else Modifier.drawBehind {
        val top = state.layoutInfo.visibleItemsInfo.firstOrNull { it.key == "head" }?.offset?.toFloat()?.coerceAtMost(0f) ?: if (ready) return@drawBehind else 0f
        translate(top = top) { drawRect(Brush.verticalGradient(listOf(wash, Look.page), 0f, 420.dp.toPx()), size = this.size.copy(height = 420.dp.toPx())) }
    })) {
        if (bar) Row(Modifier.fillMaxWidth().background(if (past || pick != null) wash else Color.Transparent).statusBarsPadding().height(48.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconTap(Icons.AutoMirrored.Rounded.ArrowBack, "Back") { goBack() }
            if (past) Words(title, 16, FontWeight.Bold, modifier = Modifier.weight(1f)) else Spacer(Modifier.weight(1f))
            if (pick == null && away) IconTap(Icons.Rounded.GraphicEq, "Go to the song playing", Look.accent) { scope.launch { state.scrollToItem(first + at, -300) } }
            if (pick == null && past && play != null) PlayCircleSmall(source) { play() }
            if (done != null) Words("Done", 16, FontWeight.Bold, modifier = Modifier.tap { done() }.padding(12.dp))
        }
        pick?.invoke()
        LazyColumn(Modifier.weight(1f).fillMaxWidth(), state, PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace), content = body)
    }
}

/** A list from the phone carries on from the song it was at. */
@Composable
fun Continue(songs: List<Item>, name: String, source: Item) {
    val id = remember(songs, Player.now?.videoId) { Progress.of(source) } ?: return
    val at = songs.indexOfFirst { it.videoId == id }
    if (at < 1 || Player.fromList?.listKey == source.listKey && Player.now != null) return
    Row(Modifier.fillMaxWidth().tap { Player.play(songs, at, name, source) }.heightIn(min = 32.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(Icons.AutoMirrored.Rounded.Redo, null, Modifier.size(18.dp), Look.accent); Words("Continue: ${songs[at].title}", 13, FontWeight.Medium, Look.accent, modifier = Modifier.padding(start = 6.dp))
    }
}

/** Liked songs: a page of its own, and Library's Songs. */
@Composable
fun LikedPage(page: Boolean = true) {
    val context = LocalContext.current
    val all = Store.liked; val source = Store.likedList
    val tools = rememberTools(Store.LIKED)
    val songs = tools.showing(all)
    val name = tools.artist?.let { "Liked songs: $it" } ?: "Liked songs"
    val wash = Color(0xFF3D338F)
    if (all.isEmpty()) {
        val nothing: @Composable () -> Unit = { Nothing(Icons.Rounded.FavoriteBorder, "No liked songs yet", "Use the plus in the player or Save to liked songs in any song's menu, or import them from Spotify with +.") }
        return if (page) Titled("Liked songs") { nothing() } else nothing()
    }
    fun leave() { tools.picked = null }
    val chosen = tools.picked?.let { ids -> songs.filter { it.videoId in ids } }
    ListPage(
        source, "Liked songs", tools, songs, wash, "Find in liked songs", 28, page,
        play = if (songs.isEmpty()) null else ({ Player.play(Store.playable(songs), 0, name, source) }), shuffle = { Player.shuffle(songs, name, source) },
        lines = { Words(Rules.length(songs), 13, color = Look.dim) },
        left = {
            PeekCover(songs.firstOrNull()?.thumbnail); DownloadTap(songs, source)
            IconTap(Icons.Rounded.MoreHoriz, "More", Look.dim) {
                Ui.menu(source) {
                    OptionRow(if (tools.picked != null) "Done selecting" else "Select songs", Icons.Rounded.CheckCircleOutline) { tools.picked = if (tools.picked == null) emptySet() else null }
                    OptionRow("Share song list", Icons.Rounded.IosShare) { Share.text(context, Rules.text("Liked songs", null, all, emptyMap())) }
                    OptionRow("Share as picture", Icons.Rounded.Image) { Ui.open(Route.Card(source)) }
                    OptionRow("Export as CSV", Icons.Rounded.TableChart) { exportCsv(context, "Liked songs", all) }
                    val copies = Rules.duplicates(all)
                    if (copies.isNotEmpty()) OptionRow("Remove ${copies.size} duplicate${if (copies.size == 1) "" else "s"}", Icons.Rounded.FilterList) { Store.setLikedOrder(all.filterIndexed { at, _ -> at !in copies }); Notice.show("Removed ${copies.size} duplicate${if (copies.size == 1) "" else "s"}", "Undo") { Store.setLikedOrder(all) } }
                    ListPlayRows(source, songs)
                }
            }
        },
        before = listOf({ Continue(Store.playable(songs), name, source) }, { Chips { SortPill(tools, "Recently liked", unplayed = true); FilterPills(tools, all) } }),
        pick = chosen?.let { { PickBar(it, ::leave, removeName = "Remove from liked songs") { if (it.size == all.size) leave() else tools.picked = emptySet(); Store.unlike(it.mapNotNull { one -> one.videoId }.toSet()) } } },
        row = { index, song -> ToolSong(tools, song) { Player.play(songs, index, name, source) } },
    ) { if (songs.isEmpty()) item { Words("No liked songs match.", 16, color = Look.dim, modifier = Modifier.padding(vertical = 20.dp)) } }
}

/** An album or playlist from YouTube Music. */
@Composable
fun CollectionPage(item: Item) {
    if (item.browseId == null) return Titled(item.title) { Empty("This list has no page on YouTube Music.") }
    val page = load(item.browseId) {
        // Without a connection, what was kept of a downloaded list.
        if (Downloads.offline) Downloads.list(item.listKey)?.let { return@load Collection(it.item.kind, it.item.title, artist = it.item.artist, thumbnail = it.item.thumbnail, playlistId = it.item.playlistId, tracks = it.songs) }
        val page = Music.collection(item.browseId)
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
    val sorted = tools.showing(shown?.tracks ?: emptyList())
    val artistPicture = shown?.artistId?.let { id -> Store.followed.firstOrNull { it.browseId == id }?.thumbnail ?: load(id) { Music.artist(id).thumbnail }.value }
    fun leave() { tools.picked = null }
    val whole = remember(shown, tools.sort) { Rules.sorted(shown?.tracks ?: emptyList(), tools.sort) }
    val chosen = tools.picked?.let { ids -> sorted.filter { it.videoId in ids } }
    ListPage(
        list, list.title, tools, if (shown == null) null else sorted, Hues.paint(hueOf(list.artwork(200), list.title)),
        if ((shown?.tracks?.size ?: 0) >= 15) "Find in ${if (album) "album" else "playlist"}" else null,
        play = if (whole.isEmpty()) null else ({ Player.play(whole, 0, list.title, list) }), shuffle = { Player.shuffle(whole, list.title, list) },
        cover = { Cover(list.artwork(600), 248.dp) },
        lines = {
            if (!shown?.artist.isNullOrEmpty()) Row(Modifier.then(if (shown?.artistId == null) Modifier else Modifier.tap { Ui.open(Route.ArtistPage(Item(Kind.artist, shown.artist, browseId = shown.artistId))) }).heightIn(min = 28.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                if (artistPicture != null) Cover(artistPicture, 20.dp, round = true)
                Words(shown!!.artist, 13, FontWeight.Bold)
            }
            val plays = if (!album || shown == null) 0 else remember(shown, Store.history) { shown.tracks.mapNotNull { it.videoId }.toSet().let { ids -> Store.history.count { it.item.videoId in ids } } }
            Words(listOf(shown?.subtitle ?: "", shown?.detail ?: "", if (plays > 0) "you played it $plays×" else "").filter { it.isNotEmpty() }.joinToString(" • "), 13, color = Look.dim, lines = 2)
        },
        left = {
            val saved = Store.isSaved(list)
            PeekCover(list.thumbnail)
            IconTap(if (saved) Icons.Rounded.CheckCircle else Icons.Rounded.AddCircleOutline, if (saved) "Remove from Library" else "Save to Library", if (saved) Look.accent else Look.dim) { Store.toggleSaved(list) }
            DownloadTap(shown?.tracks ?: emptyList(), list)
            IconTap(Icons.Rounded.MoreHoriz, "More", Look.dim) { Ui.menu(list) { OptionRow(if (tools.picked != null) "Done selecting" else "Select songs", Icons.Rounded.CheckCircleOutline) { tools.picked = if (tools.picked == null) emptySet() else null }; ListActions(list) } }
        },
        before = if (album || (shown?.tracks?.size ?: 0) < 15 && tools.sort == Rules.Sort.Own) emptyList() else listOf({ Chips { SortPill(tools, "Playlist order", listOf(Rules.Sort.Own, Rules.Sort.Title, Rules.Sort.Artist, Rules.Sort.Album), filters = false) } }),
        pick = chosen?.let { { PickBar(it, ::leave) } },
        row = { _, song -> ToolSong(tools, song, cover = !album, trailing = { if (album && Store.isLiked(song.videoId)) Icon(Icons.Rounded.CheckCircle, "Liked", Modifier.size(20.dp), Look.accent) }) { Player.play(whole, whole.indexOf(song).coerceAtLeast(0), list.title, list) } },
    ) {
        if (shown == null) item { page.problem?.let { Problem("This list did not load: $it", page.again) } ?: Loading() }
        else {
            if (shown.tracks.isEmpty()) item { Empty("This list has no songs to show.") } else if (sorted.isEmpty()) item { Empty("No songs match.") }
            items(shown.more) { ShelfPart(it) }
        }
    }
}

/** Nothing to show yet: what goes here, and how. */
@Composable
fun Nothing(icon: ImageVector, title: String, text: String) = Column(Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 80.dp), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
    Icon(icon, null, Modifier.size(48.dp), Look.dim); Words(title, 22, FontWeight.Bold)
    Text(text, color = Look.dim, fontSize = 14.sp, lineHeight = 19.sp, textAlign = TextAlign.Center)
}
