@file:OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)

package com.akshat.encore

import androidx.activity.compose.BackHandler
import androidx.compose.animation.*
import androidx.compose.animation.core.Animatable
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
import androidx.compose.material.icons.outlined.DownloadForOffline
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
import kotlin.math.roundToInt
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import kotlinx.coroutines.*

/** Finding, sorting, filtering and picking songs in a list, the same in every one. */
class ListTools(private val key: String) {
    var find by mutableStateOf("")
    var artist by mutableStateOf<String?>(null)
    var downloaded by mutableStateOf(false)
    var unplayed by mutableStateOf(false)
    /** The songs picked; null while none are being picked. */
    var picked by mutableStateOf<Set<String>?>(null)
    var sort by mutableStateOf(Rules.Sort.entries.firstOrNull { it.name == Encore.prefs.getString("sort:$key", null) } ?: Rules.Sort.Own); private set
    fun sortBy(to: Rules.Sort) { sort = to; Encore.prefs.edit().putString("sort:$key", to.name).apply() }
    fun toggle(song: Item) { val id = song.videoId ?: return; picked = picked?.let { if (id in it) it - id else it + id } }
    /** Whether the list shows whole and in its own order, so it can be rearranged. */
    val whole: Boolean get() = sort == Rules.Sort.Own && find.isBlank() && !downloaded && !unplayed && artist == null
    fun shown(songs: List<Item>): List<Item> {
        val known = if (unplayed) (Store.history.map { it.item.videoId } + (Store.months + Store.spotifyMonths).flatMap { month -> month.songs.map { it.first.videoId } }).toSet() else emptySet()
        val some = songs.filter { song -> (artist == null || Rules.isBy(song, artist!!)) && (!downloaded || Downloads.contains(song.videoId)) && (!unplayed || song.videoId !in known) }
        return Rules.sorted(Rules.find(some, find), sort, Store.history)
    }
}

@Composable
fun rememberTools(key: String) = remember(key) { ListTools(key) }

/** The songs a list shows now, kept up with what they depend on. */
@Composable
fun ListTools.showing(songs: List<Item>) = remember(songs, find, sort, artist, downloaded, unplayed, Store.history, Downloads.saved) { shown(songs) }

private val ownSorts = Rules.Sort.entries.filter { it != Rules.Sort.Album }

/** The chip with a list's order and filters; [own] names its own order. */
@Composable
fun SortPill(tools: ListTools, own: String = "Your order", sorts: List<Rules.Sort> = ownSorts, filters: Boolean = true, unplayed: Boolean = false) {
    fun name(one: Rules.Sort) = if (one == Rules.Sort.Own) own else one.title
    IconPill(if (tools.sort == Rules.Sort.Own) "Sort" else name(tools.sort), Icons.Rounded.SwapVert, if (filters) "Sort and filter" else "Sort songs") {
        Ui.sheet = {
            SheetTitle(if (filters) "Sort and filter" else "Sort")
            for (one in sorts) OptionRow(name(one), on = tools.sort == one) { tools.sortBy(one) }
            if (filters) OptionRow("Downloaded only", Icons.Outlined.DownloadForOffline, tools.downloaded, keep = true) { tools.downloaded = !tools.downloaded }
            if (unplayed) OptionRow("Not played yet", Icons.Rounded.AutoAwesome, tools.unplayed, keep = true) { tools.unplayed = !tools.unplayed }
        }
    }
}

/** What is filtered now, each with its ✕, then the list's artists. */
@Composable
fun FilterPills(tools: ListTools, songs: List<Item>) {
    val chips = remember(songs) { Rules.chips(songs) }
    if (tools.downloaded) PickedPill("Downloaded") { tools.downloaded = false }
    if (tools.unplayed) PickedPill("Not played yet") { tools.unplayed = false }
    tools.artist?.let { PickedPill(it) { tools.artist = null } } ?: chips.forEach { name -> Pill(name, false) { tools.artist = name } }
}

@Composable
fun Chips(content: @Composable RowScope.() -> Unit) = Row(Modifier.wide().horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 8.dp), Arrangement.spacedBy(8.dp), content = content)

/** What to do with the songs picked. Lists on the phone can [remove] them; the others keep them instead. */
@Composable
fun PickBar(chosen: List<Item>, done: (() -> Unit)?, except: String? = null, removeName: String = "Remove", move: ((Boolean) -> Unit)? = null, remove: (() -> Unit)? = null) {
    val some = chosen.isNotEmpty()
    if (done != null) BackHandler(onBack = done)
    @Composable fun Do(icon: ImageVector, label: String, tint: Color = Color.White, run: () -> Unit) = Box(Modifier.alpha(if (some) 1f else 0.35f)) { IconTap(icon, label, tint, box = 40.dp) { if (some) run() } }
    Row(Modifier.fillMaxWidth().background(Look.surface).padding(start = if (done == null) 16.dp else 4.dp, end = 4.dp, top = 4.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        if (done != null) IconTap(Icons.Rounded.Close, "Done selecting", box = 40.dp, action = done)
        Words(if (some) "${chosen.size} picked" else "Pick songs", 15, FontWeight.Bold, modifier = Modifier.weight(1f))
        Do(Icons.AutoMirrored.Rounded.PlaylistPlay, "Play next") { Player.playNext(chosen) }
        Do(Icons.AutoMirrored.Rounded.QueueMusic, "Add to queue") { Player.addToQueue(chosen) }
        if (remove != null) Do(Icons.Rounded.Radio, "Start a radio from these") { radioFrom(chosen, if (chosen.size == 1) "${chosen[0].title} radio" else "Radio from ${songs(chosen.size)}") }
        if (move != null) Do(Icons.Rounded.SwapVert, "Move") { Ui.choose("Move ${songs(chosen.size)}", listOf(Ui.Choice("Move to top", Icons.Rounded.VerticalAlignTop) { move(true) }, Ui.Choice("Move to bottom", Icons.Rounded.VerticalAlignBottom) { move(false) })) }
        Do(Icons.AutoMirrored.Rounded.PlaylistAdd, "Add to playlist") { Ui.addTo(chosen, except) }
        if (remove != null) Do(Icons.Rounded.DeleteOutline, removeName, Look.warn, remove)
        else {
            Do(Icons.Outlined.DownloadForOffline, "Download") { Downloads.add(chosen); Notice.show("Downloading ${songs(chosen.size)}") }
            Do(Icons.Rounded.AddCircleOutline, "Save to liked songs") { val count = Store.like(chosen); Notice.show(if (count == 0) "Already in your liked songs" else "Liked ${songs(count)}") }
        }
    }
}

fun radioFrom(items: List<Item>, name: String) {
    if (Downloads.offline) return Notice.show("A radio needs a connection")
    val from = items.filter { it.videoId != null }
    if (from.isEmpty()) return Notice.show("No songs to start a radio from")
    Notice.show("Making $name…")
    Encore.scope.launch {
        val picks = Suggest.from(Seeds.spread(from), items.mapNotNull { it.videoId }.toSet(), 50)
        if (picks.isEmpty()) Notice.show("No radio for these songs right now") else Player.play(picks, 0, name)
    }
}

/** A song in a list: a tap plays or picks it, a swipe queues it. [note] is its own line. */
@Composable
fun ToolSong(tools: ListTools, song: Item, cover: Boolean = true, note: String? = null, swipes: List<Swipe> = queueSwipes(song), left: Swipe? = null, more: Boolean = true, trailing: @Composable () -> Unit = {}, play: () -> Unit) {
    val picked = tools.picked
    @Composable fun Body() = Column(Modifier.alpha(if (Store.isBlocked(song)) 0.45f else 1f)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (picked != null) Box(Modifier.tap { tools.toggle(song) }.padding(end = 10.dp)) { Tick(song.videoId in picked) }
            Box(Modifier.weight(1f)) { ItemRow(song, cover, more, trailing = trailing) { if (picked != null) tools.toggle(song) else play() } }
        }
        if (note != null) Words(note, 13, color = Look.onTile, lines = 4, modifier = Modifier.padding(start = if (cover) 60.dp else 0.dp, bottom = 8.dp))
    }
    if (Ui.path.isEmpty() || picked != null) Body() else SwipeRow(swipes, left) { Body() }
}

// Rows pulled sideways

class Swipe(val title: String, val icon: ImageVector, val color: Color, val run: () -> Unit)

fun nextSwipe(run: () -> Unit) = Swipe("Play next", Icons.AutoMirrored.Rounded.PlaylistPlay, Color(0xFF1E8A74), run)
fun removeSwipe(name: String = "Remove", run: () -> Unit) = Swipe(name, Icons.Rounded.DeleteOutline, Color(0xFFD70015), run)

fun queueSwipes(song: Item) = listOf(
    nextSwipe { Player.playNext(listOf(song)) },
    Swipe("Add to queue", Icons.AutoMirrored.Rounded.QueueMusic, Color(0xFF6B6B70)) { Player.addToQueue(listOf(song)) },
)

/** A row pulled right for [right]'s buttons and left for [left]'s; all the way does the first at once. */
@Composable
fun SwipeRow(right: List<Swipe>, left: Swipe? = null, content: @Composable () -> Unit) {
    val pull = remember { Animatable(0f) }
    val scope = rememberCoroutineScope()
    val ahead by rememberUpdatedState(right); val back by rememberUpdatedState(left)
    fun act(swipe: Swipe) { swipe.run(); scope.launch { pull.animateTo(0f) } }
    Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(4.dp)).semantics { customActions = (right + listOfNotNull(left)).map { one -> CustomAccessibilityAction(one.title) { one.run(); true } } }.pointerInput(Unit) {
        val wide = 76.dp.toPx()
        detectHorizontalDragGestures(onDragEnd = {
            val at = pull.value
            when {
                at > size.width * 0.55f && ahead.isNotEmpty() -> act(ahead[0])
                at < -size.width * 0.55f && back != null -> act(back!!)
                else -> scope.launch { pull.animateTo(if (at > wide * 0.6f) wide * ahead.size else if (at < -wide * 0.6f) -wide else 0f) }
            }
        }, onDragCancel = { scope.launch { pull.animateTo(0f) } }) { _, by ->
            val next = pull.value + by
            scope.launch { pull.snapTo(next.coerceIn(if (back == null) 0f else -size.width * 0.9f, if (ahead.isEmpty()) 0f else size.width * 0.9f)) }
        }
    }) {
        @Composable fun Press(one: Swipe) = Column(Modifier.width(76.dp).fillMaxHeight().background(one.color).clickable { act(one) }, Arrangement.Center, Alignment.CenterHorizontally) {
            Icon(one.icon, null, Modifier.size(22.dp), Color.White); Words(one.title, 11, FontWeight.Medium)
        }
        if (pull.value > 0) Row(Modifier.matchParentSize().background(right.first().color)) { for (one in right) Press(one) }
        else if (pull.value < 0 && left != null) Row(Modifier.matchParentSize().background(left.color), Arrangement.End) { Press(left) }
        Box(Modifier.graphicsLayer { translationX = pull.value }.then(if (pull.value != 0f) Modifier.background(Look.page) else Modifier)) {
            content()
            if (pull.value != 0f && !pull.isRunning) Box(Modifier.matchParentSize().pointerInput(Unit) { detectTapGestures { scope.launch { pull.animateTo(0f) } } })
        }
    }
}

// Rows moved by their bars

/** Keys that stay with songs as others move; a song twice has two. */
fun rowKeys(list: String, items: List<Item>): List<String> {
    val seen = HashMap<String, Int>()
    return items.map { item -> val n = (seen[item.id] ?: 0) + 1; seen[item.id] = n; "$list:${item.id}#$n" }
}

/** The row being moved: its list, place and how many places it has gone. */
class Mover {
    var moving by mutableStateOf<Triple<String, Int, Int>?>(null)
    fun <T> shown(list: String, all: List<T>): List<T> = moving?.takeIf { it.first == list }?.let { (_, from, by) -> all.toMutableList().apply { if (from in indices) add((from + by).coerceIn(0, lastIndex), removeAt(from)) } } ?: all
}

@Composable
fun Bars(mover: Mover, list: String, index: Int, count: Int, title: String, move: (Int, Int) -> Unit) {
    val now by rememberUpdatedState(index); val size by rememberUpdatedState(count); val put by rememberUpdatedState(move)
    var held by remember { mutableStateOf(false) }
    Box(Modifier.size(44.dp, 48.dp).semantics {
        contentDescription = "Reorder $title"
        customActions = listOfNotNull(CustomAccessibilityAction("Move up") { put(now, now - 1); true }.takeIf { index > 0 }, CustomAccessibilityAction("Move down") { put(now, now + 1); true }.takeIf { index < count - 1 })
    }.pointerInput(Unit) {
        var gone = 0f
        detectVerticalDragGestures(onDragStart = { gone = 0f; held = true }, onDragCancel = { held = false; mover.moving = null }, onDragEnd = {
            held = false
            val by = mover.moving?.third ?: 0; mover.moving = null
            if (by != 0) put(now, now + by)
        }) { change, by -> change.consume(); gone += by; val steps = (gone / 64.dp.toPx()).roundToInt().coerceIn(-now, size - 1 - now); if (mover.moving?.third != steps) mover.moving = Triple(list, now, steps) }
    }, Alignment.Center) { Icon(Icons.Rounded.DragHandle, null, tint = if (held) Color.White else Look.dim) }
}

/** A sheet to drag a few things into order and let them go; it closes with the last one. */
@Composable
fun ColumnScope.EditOrder(title: String, items: List<Item>, put: (List<Item>) -> Unit, note: (Int) -> String) {
    val mover = remember { Mover() }
    LaunchedEffect(items.isEmpty()) { if (items.isEmpty()) Ui.sheet = null }
    Box(Modifier.fillMaxWidth()) { Words(title, 17, FontWeight.Bold, modifier = Modifier.align(Alignment.Center)); Words("Done", 16, FontWeight.Bold, Look.accent, modifier = Modifier.align(Alignment.CenterEnd).tap { Ui.sheet = null }.padding(horizontal = 16.dp, vertical = 8.dp)) }
    for ((at, item) in mover.shown("order", items.withIndex().toList())) key(item.listKey) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            IconTap(Icons.Rounded.RemoveCircle, "Delete ${item.title}", Look.warn) { put(items - item) }
            ItemCover(item, 44.dp, 6.dp)
            Words(item.title, 16, modifier = Modifier.weight(1f).padding(start = 12.dp))
            Bars(mover, "order", at, items.size, item.title) { from, to -> if (to in items.indices) put(items.toMutableList().apply { add(to, removeAt(from)) }) }
        }
    }
    Words(note(items.size), 13, color = Look.dim, lines = 3, modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp))
}

// A list's buttons

@Composable
fun PlayCircle(playing: Boolean, action: () -> Unit) = Box(Modifier.size(48.dp).clip(CircleShape).background(Look.accent).clickable(onClick = action), Alignment.Center) {
    Icon(if (playing) Icons.Rounded.Pause else Icons.Rounded.PlayArrow, if (playing) "Pause" else "Play", Modifier.size(30.dp), Color.Black)
}

@Composable
fun PlayButtons(source: Item?, shuffle: (() -> Unit)?, play: () -> Unit) {
    val mine = source != null && Player.fromList?.listKey == source.listKey && Player.now != null
    if (shuffle != null) IconTap(Icons.Rounded.Shuffle, "Shuffle", Look.accent, 26.dp, action = shuffle)
    Spacer(Modifier.width(10.dp))
    PlayCircle(mine && Player.playing) { if (mine) Player.toggle() else play() }
}

@Composable
fun PlayCircleSmall(source: Item, play: () -> Unit) {
    val mine = Player.fromList?.listKey == source.listKey && Player.now != null
    IconTap(if (mine && Player.playing) Icons.Rounded.PauseCircle else Icons.Rounded.PlayCircle, if (mine && Player.playing) "Pause" else "Play", Look.accent, 34.dp) { if (mine) Player.toggle() else play() }
}

/** Keeps a list on the phone, stops that, or takes it off again. */
@Composable
fun DownloadTap(songs: List<Item>, source: Item?) {
    val ids = songs.mapNotNull { it.videoId }.distinct()
    val here = ids.count { Downloads.contains(it) }; val waiting = ids.any { Downloads.isQueued(it) }; val all = ids.isNotEmpty() && here == ids.size
    val label = if (all) "Downloaded" else if (waiting) "Cancel download" else if (here > 0) "Download the rest" else "Download"
    IconTap(if (all) Icons.Rounded.DownloadForOffline else if (waiting) Icons.Rounded.StopCircle else Icons.Outlined.DownloadForOffline, label, if (all || waiting) Look.accent else Look.dim) {
        when {
            ids.isEmpty() -> {}
            all -> Ui.asking = Ui.Asking("Remove these ${ids.size} downloads from this phone?", "", "Remove downloads") { source?.let { Downloads.forgetList(it.listKey) }; Downloads.remove(ids) }
            waiting -> { source?.let { Downloads.forgetList(it.listKey) }; Downloads.cancel(ids) }
            else -> Downloads.add(songs, source = source)
        }
    }
}
