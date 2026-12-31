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

/** Finding, sorting, filtering and choosing songs in a list, the same in every one. */
class ListTools(private val key: String) {
    var find by mutableStateOf("")
    var artist by mutableStateOf<String?>(null)
    var only by mutableStateOf<String?>(null)
    var picked by mutableStateOf<Set<String>?>(null)
    var sort by mutableStateOf(Rules.Sort.entries.firstOrNull { it.name == Encore.prefs.getString("sort:$key", null) } ?: Rules.Sort.Own); private set
    fun sortBy(to: Rules.Sort) { sort = to; Encore.prefs.edit().putString("sort:$key", to.name).apply() }
    fun toggle(song: Item) { val id = song.videoId ?: return; picked = picked?.let { if (id in it) it - id else it + id } }
    fun shown(songs: List<Item>): List<Item> {
        val known = if (only == "Not played yet") (Store.history.map { it.item.videoId } + (Store.months + Store.spotifyMonths).flatMap { month -> month.songs.map { it.first.videoId } }).toSet() else emptySet()
        val some = songs.filter { song -> (artist == null || Item.plain(Rules.mainArtist(song)) == Item.plain(artist!!)) && when (only) { "Downloaded" -> Downloads.contains(song.videoId); "Not played yet" -> song.videoId !in known; else -> true } }
        return Rules.sorted(Rules.find(some, find), sort, Store.history)
    }
}

@Composable
fun rememberTools(key: String) = remember(key) { ListTools(key) }

@Composable
fun ToolRow(tools: ListTools, songs: List<Item>, sorts: List<Rules.Sort> = Rules.Sort.entries) {
    val chips = remember(songs) { Rules.chips(songs) }
    Row(Modifier.wide().background(Look.page).horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Pill(if (tools.sort == Rules.Sort.Own) "Sort" else tools.sort.title, tools.sort != Rules.Sort.Own) { Ui.choose("Sort by", sorts.map { one -> Ui.Choice(one.title, on = tools.sort == one) { tools.sortBy(one) } }) }
        Pill("Select", false) { tools.picked = emptySet() }
        tools.artist?.let { Pill(it, true) { tools.artist = null } }
        tools.only?.let { Pill(it, true) { tools.only = null } }
        if (tools.only == null) for (name in listOf("Downloaded", "Not played yet")) if (name != "Downloaded" || Downloads.count > 0) Pill(name, false) { tools.only = name }
        if (tools.artist == null) for (name in chips) Pill(name, false) { tools.artist = name }
    }
}

/** What to do with the chosen songs, kept at the top while choosing. */
@Composable
fun ChosenBar(tools: ListTools, songs: List<Item>, removeName: String? = null, remove: ((Set<String>) -> Unit)? = null) {
    val picked = tools.picked ?: return
    val chosen = songs.filter { it.videoId in picked }
    fun act(run: () -> Unit) { if (chosen.isEmpty()) return Notice.show("Choose some songs first"); run(); tools.picked = null }
    BackHandler { tools.picked = null }
    Column(Modifier.fillMaxWidth().background(Look.page)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Words(if (chosen.isEmpty()) "Choose songs" else "${chosen.size} chosen", 15, FontWeight.Bold, modifier = Modifier.weight(1f))
            Words(if (chosen.size == songs.size) "None" else "All", 14, FontWeight.Bold, modifier = Modifier.tap { tools.picked = if (chosen.size == songs.size) emptySet() else songs.mapNotNull { it.videoId }.toSet() }.padding(10.dp))
            Words("Done", 14, FontWeight.Bold, Look.accent, modifier = Modifier.tap { tools.picked = null }.padding(10.dp))
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            IconTap(Icons.AutoMirrored.Rounded.PlaylistPlay, "Play next") { act { Player.playNext(chosen) } }
            IconTap(Icons.AutoMirrored.Rounded.QueueMusic, "Add to queue") { act { Player.addToQueue(chosen) } }
            IconTap(Icons.AutoMirrored.Rounded.PlaylistAdd, "Add to a playlist") { act { Ui.saving = chosen } }
            IconTap(Icons.Rounded.FavoriteBorder, "Like them") { act { Notice.show("Added ${songs(Store.like(chosen))} to Liked songs") } }
            IconTap(Icons.Rounded.Download, "Download them") { act { Downloads.add(chosen, songs(chosen.size)) } }
            IconTap(Icons.Rounded.Radio, "Start a radio from them") { act { radioFrom(chosen, "Radio from ${songs(chosen.size)}") } }
            if (remove != null) IconTap(Icons.Rounded.RemoveCircleOutline, removeName ?: "Remove", Look.warn) { act { remove(picked) } }
        }
    }
}

fun radioFrom(items: List<Item>, name: String) {
    Notice.show("Making the radio…")
    Encore.scope.launch {
        val picks = Suggest.from(items.filter { it.videoId != null }.shuffled().take(4), items.mapNotNull { it.videoId }.toSet(), 50)
        if (picks.isEmpty()) Notice.show("The radio did not load") else Player.play(picks, 0, name)
    }
}

/** A song in a list: a tap plays or chooses it, a swipe right plays it next. */
@Composable
fun ToolSong(tools: ListTools, song: Item, cover: Boolean = true, number: Int? = null, note: String? = null, play: () -> Unit) {
    val picked = tools.picked
    @Composable fun Body() = Column {
        ItemRow(song, cover, number, more = picked == null, trailing = { if (picked != null) Tick(song.videoId in picked) }) { if (picked != null) tools.toggle(song) else play() }
        if (note != null) Words(note, 13, color = Look.onTile, lines = 4, modifier = Modifier.padding(start = if (cover) 60.dp else 30.dp, bottom = 6.dp))
    }
    if (Ui.path.isEmpty() || picked != null) Body() else SwipeRow({ Player.playNext(listOf(song)) }) { Body() }
}

/** The way back to the song playing, while its row is out of sight. */
@Composable
fun BoxScope.GoToPlaying(state: LazyListState, songs: List<Item>, first: Int) {
    val at = songs.indexOfFirst { isNow(it) }
    val scope = rememberCoroutineScope()
    val away by remember(at, first) { derivedStateOf { at >= 0 && state.layoutInfo.visibleItemsInfo.none { it.index == first + at } } }
    if (away) Box(Modifier.align(Alignment.BottomEnd).padding(end = 16.dp, bottom = dockSpace).size(44.dp).clip(CircleShape).background(Look.chip).clickable { scope.launch { state.scrollToItem(first + at, -300) } }, Alignment.Center) { Icon(Icons.Rounded.MyLocation, "Go to the song playing", Modifier.size(22.dp), Look.accent) }
}

/** A list of songs from the phone, with its buttons, find, sort and filters. */
@Composable
fun SongList(
    songs: List<Item>, name: String, source: Item?, empty: String, notes: Map<String, String> = emptyMap(), removeName: String? = null, remove: ((Set<String>) -> Unit)? = null,
    foot: LazyListScope.() -> Unit = {}, head: (@Composable () -> Unit)? = null,
) {
    val tools = rememberTools(source?.listKey ?: name)
    val shown = remember(songs, tools.find, tools.sort, tools.artist, tools.only, Store.history, Downloads.saved) { tools.shown(songs) }
    val state = rememberLazyListState()
    val left = remember(songs, Player.now?.videoId) { Progress.of(source)?.let { id -> songs.firstOrNull { it.videoId == id } } }
    val going = source != null && Player.fromList?.listKey == source.listKey
    val first = 2 + (if (head != null) 1 else 0) + if (songs.size >= 15) 1 else 0
    Box(Modifier.fillMaxSize()) {
        LazyColumn(Modifier.fillMaxSize(), state, PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
            if (head != null) item { head() }
            if (songs.isEmpty()) item { Words(empty, 14, color = Look.dim, lines = 3, modifier = Modifier.padding(vertical = 30.dp)) }
            else {
                item {
                    Column {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Words(Rules.length(shown), 13, color = Look.dim, modifier = Modifier.weight(1f))
                            PlayButtons(source, { Player.shuffle(shown, name, source) }) { Player.play(shown, 0, name, source) }
                        }
                        if (left != null && !going) Row(Modifier.fillMaxWidth().tap { Player.play(songs, songs.indexOf(left), name, source) }.padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Rounded.PlayCircleOutline, null, Modifier.size(20.dp), Look.accent); Words("Continue: ${left.title}", 14, FontWeight.Medium, Look.accent, modifier = Modifier.padding(start = 8.dp))
                        }
                    }
                }
                if (songs.size >= 15) item { Box(Modifier.wide()) { FindField("Find in this list", tools.find) { tools.find = it } } }
                stickyHeader { if (tools.picked != null) ChosenBar(tools, shown, removeName, remove) else ToolRow(tools, songs) }
                if (shown.isEmpty()) item { Words("No matches.", 14, color = Look.dim, modifier = Modifier.padding(vertical = 30.dp)) }
            }
            itemsIndexed(shown) { index, song -> ToolSong(tools, song, note = notes[song.videoId]) { Player.play(shown, index, name, source) } }
            foot()
        }
        GoToPlaying(state, shown, first)
    }
}

@Composable
fun PlayCircle(playing: Boolean, action: () -> Unit) = Box(Modifier.size(48.dp).clip(CircleShape).background(Look.accent).clickable(onClick = action), Alignment.Center) {
    Icon(if (playing) Icons.Rounded.Pause else Icons.Rounded.PlayArrow, if (playing) "Pause" else "Play", Modifier.size(30.dp), Color.Black)
}

@Composable
fun PlayButtons(source: Item?, shuffle: () -> Unit, play: () -> Unit) {
    val mine = source != null && Player.fromList?.listKey == source.listKey && Player.now != null
    IconTap(Icons.Rounded.Shuffle, "Shuffle", if (mine && Player.shuffled) Look.accent else Color.White, 26.dp) { if (mine) Player.toggleShuffle() else shuffle() }
    Spacer(Modifier.width(10.dp))
    PlayCircle(mine && Player.playing) { if (mine) Player.toggle() else play() }
}
