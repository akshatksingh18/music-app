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
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.*
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlinx.coroutines.*

/** What plays next, in two parts: added by hand, then the list or radio. Rows swipe right to the top and left away. */
@Composable
fun ColumnScope.QueueSheet() {
    var editing by remember { mutableStateOf(false) }
    var picked by remember { mutableStateOf(setOf<String>()) }
    var past by remember { mutableStateOf(false) }
    val after = Player.context.ifEmpty { Player.upcomingRadio }
    val coming = Player.coming
    Row(Modifier.padding(start = 16.dp, end = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Words(if (editing && picked.isNotEmpty()) "${picked.size} selected" else "Queue", 19, FontWeight.Bold)
            val left = (Player.length - Player.position).coerceAtLeast(0.0) + (Player.queued + Player.context).sumOf { it.duration ?: 0.0 }
            val ends = java.time.LocalTime.now().plusSeconds((left / Player.speed).toLong()).format(java.time.format.DateTimeFormatter.ofLocalizedTime(java.time.format.FormatStyle.SHORT))
            Words(if (coming.isEmpty() || Player.queued.isEmpty() && Player.context.isEmpty()) "Playing ${Player.from ?: "YouTube Music"}" else "${Rules.length(Player.queued + Player.context)} • ends $ends", 13, color = Look.dim)
        }
        if (coming.isNotEmpty()) Words(if (editing) "Done" else "Edit", 15, FontWeight.Bold, modifier = Modifier.tap { editing = !editing; picked = emptySet() }.padding(12.dp))
        IconTap(Icons.Rounded.MoreHoriz, "Queue options") { Ui.sheet = { QueueOptions() } }
    }
    LazyColumn(Modifier.weight(1f), contentPadding = PaddingValues(horizontal = 16.dp, vertical = 8.dp)) {
        val before = Player.passed.takeLast(20)
        if (before.isNotEmpty()) {
            item { Row(Modifier.fillMaxWidth().tap { past = !past }.padding(vertical = 8.dp)) { Words(if (past) "Hide played songs" else "Show ${before.size} played", 13, FontWeight.Bold, Look.dim) } }
            if (past) items(before) { Box(Modifier.alpha(0.6f)) { ItemRow(it) { Player.play(it) } } }
        }
        Player.now?.let { now -> item { Words("Now playing", 13, FontWeight.Bold, Look.dim); ItemRow(now, more = false) { Ui.queue = false } } }
        @Composable
        fun Song(song: Item, first: Boolean, last: Boolean) {
            val id = song.videoId ?: song.id
            SwipeRow({ Player.toTop(listOf(song)) }, { Player.drop(setOf(id), "Removed ${song.title}") }) {
                if (editing) Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.tap { picked = if (id in picked) picked - id else picked + id }.padding(end = 10.dp)) { Tick(id in picked) }
                    Box(Modifier.weight(1f)) { ItemRow(song, more = false, trailing = {
                        if (!first) IconTap(Icons.Rounded.KeyboardArrowUp, "Move up", Look.dim, box = 38.dp) { Player.moveComing(song, -1) }
                        if (!last) IconTap(Icons.Rounded.KeyboardArrowDown, "Move down", Look.dim, box = 38.dp) { Player.moveComing(song, 1) }
                    }) { picked = if (id in picked) picked - id else picked + id } }
                } else ItemRow(song, trailing = {
                    if (song.videoId in Player.suggested) IconTap(Icons.Rounded.AutoAwesome, "Suggested: add to playlist", Look.accent, 18.dp, 38.dp) { Player.keepSuggestion(song); Ui.saving = listOf(song) }
                    song.duration?.takeIf { it > 0 }?.let { Words(clock(it), 12, color = Look.dim) }
                }) { Player.jump(song) }
            }
        }
        if (Player.queued.isNotEmpty()) item { Header("Next in queue", "Clear") { Player.clearQueue() } }
        itemsIndexed(Player.queued) { index, song -> Song(song, index == 0, index == Player.queued.lastIndex) }
        if (after.isNotEmpty()) item {
            Header("Next from: ${Player.from ?: "YouTube Music"}")
            val kinds = Player.radio?.tunings ?: emptyList()
            if (kinds.isNotEmpty() && Player.fromList == null) LazyRow(Modifier.wide(), contentPadding = PaddingValues(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) { items(kinds) { kind -> Pill(kind.title, kind.on) { if (!kind.on) Player.tune(kind) } } }
        }
        itemsIndexed(after.take(200)) { index, song -> Song(song, index == 0, index == after.lastIndex) }
    }
    if (editing && picked.isNotEmpty()) {
        val chosen = coming.filter { it.videoId in picked }
        Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), Arrangement.SpaceEvenly) {
            QueueTool("Play next", Icons.AutoMirrored.Rounded.PlaylistPlay, false) { Player.toTop(chosen); picked = emptySet() }
            QueueTool("Add to list", Icons.Rounded.AddCircleOutline, false) { Ui.saving = chosen; picked = emptySet() }
            QueueTool("Remove", Icons.Rounded.Delete, false) { Player.drop(picked, "Removed ${songs(picked.size)}"); picked = emptySet() }
        }
    } else Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), Arrangement.SpaceEvenly) {
        QueueTool("Shuffle", Icons.Rounded.Shuffle, Player.shuffled) { Player.toggleShuffle() }
        QueueTool("Repeat", if (Player.repeat == "one") Icons.Rounded.RepeatOne else Icons.Rounded.Repeat, Player.repeat != "off") { Player.cycleRepeat() }
        QueueTool("Timer", Icons.Rounded.Bedtime, Player.sleeps) { Ui.sleeping = true }
    }
}

@Composable
private fun QueueOptions() {
    fun act(run: () -> Unit) { Ui.sheet = null; run() }
    val coming = Player.coming
    SheetTitle("Queue")
    OptionRow("Save as playlist", Icons.AutoMirrored.Rounded.PlaylistAdd) { act { val songs = listOfNotNull(Player.now) + coming; Ui.naming = Ui.Naming("Save queue as playlist", Player.from ?: "Queue") { Store.create(it, songs.distinctBy { song -> song.id }); Notice.show("Saved in Your Library") } } }
    if (coming.size > 1) {
        OptionRow("Shuffle again", Icons.Rounded.Shuffle) { act { Player.shuffleAgain() } }
        OptionRow("Sort", Icons.Rounded.SwapVert) { act { Ui.choose("Sort the queue", listOf<Pair<String, (List<Item>) -> List<Item>>>(
            "Title" to { Rules.sorted(it, Rules.Sort.Title) }, "Artist" to { Rules.sorted(it, Rules.Sort.Artist) }, "Albums together" to { songs -> songs.groupBy { Item.plain(it.album) }.values.flatten() },
            "Shortest first" to { songs -> songs.sortedBy { it.duration ?: 1e9 } }, "Reverse" to { it.reversed() },
        ).map { (name, order) -> Ui.Choice(name) { Player.arrange(name, order) } }) } }
        val artists = coming.groupBy { Rules.mainArtist(it) }.filter { it.key.isNotEmpty() && it.value.size > 1 }.toList().sortedByDescending { it.second.size }.take(12)
        val albums = coming.groupBy { it.album }.filter { it.key.isNotEmpty() && it.value.size > 1 }.toList().sortedByDescending { it.second.size }.take(12)
        if (artists.isNotEmpty() || albums.isNotEmpty()) OptionRow("Remove an artist or album", Icons.Rounded.RemoveCircleOutline) { act { Ui.choose("Remove from the queue", (artists + albums).map { (name, songs) -> Ui.Choice("$name (${songs.size})") { Player.drop(songs.mapNotNull { it.videoId }.toSet(), "Removed $name") } }) } }
    }
    if (Player.queued.isNotEmpty()) OptionRow("Clear songs you added", Icons.Rounded.ClearAll) { act { Player.clearQueue() } }
    if (Player.now != null) OptionRow(Player.asideName?.let { "Swap with $it" } ?: "Set this queue aside", Icons.Rounded.SwapHoriz, detail = "Keeps the song, its place and what is next for later") { act { Player.swapAside() } }
}

@Composable
private fun QueueTool(title: String, icon: ImageVector, on: Boolean, action: () -> Unit) = Column(Modifier.width(92.dp).clip(RoundedCornerShape(8.dp)).clickable(onClick = action).padding(vertical = 6.dp), horizontalAlignment = Alignment.CenterHorizontally) {
    Icon(icon, null, tint = if (on) Look.accent else Color.White); Words(title, 12, color = if (on) Look.accent else Color.White, modifier = Modifier.padding(top = 4.dp))
}

/** A row pulled right for one thing and left for another. */
@Composable
fun SwipeRow(right: (() -> Unit)?, left: (() -> Unit)? = null, rightIcon: ImageVector = Icons.AutoMirrored.Rounded.PlaylistPlay, content: @Composable () -> Unit) {
    val pull = remember { Animatable(0f) }
    val scope = rememberCoroutineScope()
    val goRight by rememberUpdatedState(right); val goLeft by rememberUpdatedState(left)
    Box(Modifier.fillMaxWidth().pointerInput(Unit) {
        detectHorizontalDragGestures(onDragEnd = {
            val moved = pull.value
            if (moved > size.width * 0.25f) goRight?.invoke() else if (moved < -size.width * 0.25f) goLeft?.invoke()
            scope.launch { pull.animateTo(0f) }
        }, onDragCancel = { scope.launch { pull.animateTo(0f) } }) { _, by ->
            val next = pull.value + by
            if (next > 0 && goRight != null || next < 0 && goLeft != null) scope.launch { pull.snapTo(next.coerceIn(-size.width * 0.4f, size.width * 0.4f)) }
        }
    }) {
        if (pull.value != 0f) Icon(if (pull.value > 0) rightIcon else Icons.Rounded.Delete, null, Modifier.align(if (pull.value > 0) Alignment.CenterStart else Alignment.CenterEnd), Look.accent)
        Box(Modifier.graphicsLayer { translationX = pull.value }) { content() }
    }
}
