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

/** One song in the queue: its place, and a key that stays with it as others move. */
private data class QueueRow(val key: String, val index: Int, val item: Item)

private fun rows(list: String, items: List<Item>): List<QueueRow> = rowKeys(list, items).let { keys -> items.mapIndexed { at, item -> QueueRow(keys[at], at, item) } }

/** The song playing, the songs queued by hand, then what plays after them. Rows swipe right to the top and left away, and move by their bars. */
@Composable
fun ColumnScope.QueueSheet() {
    var editing by remember { mutableStateOf(false) }
    var past by remember { mutableStateOf(false) }
    var picked by remember { mutableStateOf(setOf<String>()) }
    val queued = Player.queued
    val after = Player.context.ifEmpty { Player.upcomingRadio }.take(200)
    LaunchedEffect(queued) { picked = emptySet(); if (queued.isEmpty()) editing = false }
    Row(Modifier.padding(start = 16.dp, end = 8.dp, top = 6.dp, bottom = 4.dp)) {
        Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) {
            Words(if (past) "History" else "Queue", 20, FontWeight.Bold)
            Words(if (past) "Songs played before this one" else "Playing ${Player.from ?: "YouTube Music"}", 13, color = Look.dim)
        }
        if (editing) Words("Done", 16, FontWeight.Bold, Look.accent, modifier = Modifier.tap { editing = false }.padding(12.dp))
        else IconTap(Icons.Rounded.MoreHoriz, "Queue options") { Ui.sheet = { QueueOptions(past) { editing = true } } }
    }
    val chosen = rows("q", queued).filter { it.key in picked }
    if (editing) Row(Modifier.fillMaxWidth().background(Look.surface).padding(start = 16.dp, end = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Words(if (picked.isEmpty()) "Pick songs" else "${picked.size} picked", 15, FontWeight.Bold, modifier = Modifier.weight(1f))
        IconTap(Icons.AutoMirrored.Rounded.PlaylistPlay, "Play next", if (picked.isEmpty()) Look.dim else Look.accent) { if (chosen.isNotEmpty()) Player.queueFirst(chosen.map { it.index }) }
        IconTap(Icons.Rounded.DeleteOutline, "Remove", if (picked.isEmpty()) Look.dim else Look.warn) { if (chosen.isNotEmpty()) Player.removeQueued(chosen.map { it.index }) }
    }
    val mover = remember { Mover() }
    Box(Modifier.weight(1f)) {
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(horizontal = 16.dp, vertical = 4.dp)) {
            if (past) {
                val before = Mixes.recent(Store.history, 21).filter { it.videoId != Player.now?.videoId }.take(20)
                if (before.isEmpty()) item { Empty("No previous songs yet.") }
                items(before) { ItemRow(it) { Player.playNext(listOf(it)); past = false } }
                return@LazyColumn
            }
            item(key = "now") {
                val now = Player.now
                if (now == null) Words(if (Player.ad) "Skipping an ad…" else "Nothing playing", 16, color = Look.dim, modifier = Modifier.padding(vertical = 12.dp))
                else ItemRow(now, more = Player.left != null, trailing = { if (Player.left == null) WhitePlay(32.dp) }) { if (Player.left != null) Player.resume() else { Ui.queue = false; Ui.player = true } }
            }
            if (queued.isNotEmpty()) item(key = "queued") {
                Row(Modifier.padding(top = 14.dp).heightIn(min = 32.dp), verticalAlignment = Alignment.CenterVertically) {
                    Words("Next in queue • ${Rules.length(queued)}", 13, color = Look.dim, modifier = Modifier.weight(1f))
                    if (queued.size > 1) Words("Sort", 13, modifier = Modifier.tap { sortQueue() }.padding(horizontal = 10.dp, vertical = 7.dp))
                    Words("Clear", 13, modifier = Modifier.tap { Player.clearQueue() }.padding(vertical = 7.dp))
                }
            }
            val mine = rows("q", queued)
            items(mover.shown("q", mine), key = { it.key }) { row ->
                fun pick() { picked = if (row.key in picked) picked - row.key else picked + row.key }
                Box(Modifier.animateItem()) { SwipeRow(listOf(nextSwipe { Player.queueFirst(listOf(row.index)) }), removeSwipe { Player.removeQueued(listOf(row.index)) }) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        if (editing) Box(Modifier.tap { pick() }.padding(end = 10.dp)) { Tick(row.key in picked) }
                        Box(Modifier.weight(1f)) { ItemRow(row.item, more = false) { if (editing) pick() else Player.jump(row.item) } }
                        if (!editing) Bars(mover, "q", row.index, mine.size, row.item.title) { from, to -> Player.moveIn(true, from, to) }
                    }
                } }
            }
            val aside = Player.aside.size
            if (!editing && (queued.isNotEmpty() || aside > 0)) item(key = "aside") {
                Column(Modifier.padding(vertical = 10.dp)) {
                    Row(Modifier.fillMaxWidth().tap { Player.swapAside() }.heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Rounded.SwapHoriz, null, Modifier.padding(end = 10.dp), Look.accent)
                        Words(if (aside == 0) "Set this queue aside" else if (queued.isEmpty()) "Bring back your other queue" else "Switch to your other queue", 16, color = Look.accent)
                    }
                    Words(if (aside == 0) "Keeps these songs for later and empties the queue." else "${songs(aside)} waiting${if (queued.isEmpty()) "" else "; these ${queued.size} take their place"}.", 13, color = Look.dim, lines = 2)
                }
            }
            if (after.isNotEmpty()) item(key = "after") { Words("Next from: ${Player.from ?: "YouTube Music"} • ${Rules.length(after)}", 13, color = Look.dim, modifier = Modifier.padding(top = 14.dp, bottom = 4.dp)) }
            val rest = rows("a", after)
            items(mover.shown("a", rest), key = { it.key }) { row ->
                Box(Modifier.animateItem()) { SwipeRow(listOf(nextSwipe { Player.toTop(listOf(row.item)) }), removeSwipe { Player.removeAfter(row.index) }) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.weight(1f)) { ItemRow(row.item, more = false) { if (!editing) Player.jump(row.item) } }
                        if (row.item.videoId in Player.suggested) {
                            val list = Store.ofList(Player.fromList?.browseId)
                            if (list != null) IconTap(Icons.Rounded.AddCircleOutline, "Add to ${list.name}", Look.accent) { Player.keepSuggestion(row.item); Store.add(list.id, listOf(row.item)); Notice.show("Added to ${list.name}") }
                            else Icon(Icons.Rounded.AutoAwesome, "Suggested", Modifier.size(18.dp), Look.accent)
                        }
                        if (!editing) Bars(mover, "a", row.index, rest.size, row.item.title) { from, to -> Player.moveIn(false, from, to) }
                    }
                } }
            }
            if (Player.context.isNotEmpty() && Player.radio == null && Player.repeat == "off" && Player.length > 0) item(key = "ends") {
                val left = (Player.length - Player.position).coerceAtLeast(0.0) + (queued + Player.context).sumOf { it.duration ?: 0.0 }
                Words("Ends at ${java.time.LocalTime.now().plusSeconds((left / Player.speed).toLong()).format(java.time.format.DateTimeFormatter.ofLocalizedTime(java.time.format.FormatStyle.SHORT))}", 13, color = Look.dim, modifier = Modifier.padding(vertical = 8.dp))
            }
        }
        Box(Modifier.align(Alignment.BottomCenter)) { NoticeBar() }
    }
    if (!editing) Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 10.dp), Arrangement.spacedBy(8.dp)) {
        QueueTool("Shuffle", Icons.Rounded.Shuffle, Player.shuffled) { Player.toggleShuffle() }
        QueueTool("Repeat", if (Player.repeat == "one") Icons.Rounded.RepeatOne else Icons.Rounded.Repeat, Player.repeat != "off") { Player.cycleRepeat() }
        QueueTool("Timer", Icons.Rounded.Bedtime, Player.sleeps) { Ui.sleeping = true }
        val kinds = if (Downloads.offline) emptyList() else Player.radio?.tunings ?: emptyList()
        QueueTool("Tune", Icons.Rounded.Tune, false, kinds.size > 1) { Ui.choose("Tune this radio", kinds.map { kind -> Ui.Choice(kind.title, on = kind.on) { if (!kind.on) Player.tune(kind) } }) }
        QueueTool("History", Icons.Rounded.Schedule, past) { past = !past; editing = false }
    }
}

private fun sortQueue() = Ui.choose("Sort what is next in queue", listOfNotNull(
    Ui.Choice("Shuffle", Icons.Rounded.Shuffle) { Player.arrange("Shuffled") { it.shuffled() } }.takeIf { Player.queued.size > 2 },
) + listOf<Pair<String, (List<Item>) -> List<Item>>>(
    "Title" to { Rules.sorted(it, Rules.Sort.Title) }, "Artist" to { Rules.sorted(it, Rules.Sort.Artist) }, "Albums together" to { all -> all.groupBy { Item.plain(it.album) }.values.flatten() },
    "Shortest first" to { all -> all.sortedBy { it.duration ?: 1e9 } }, "Longest first" to { all -> all.sortedByDescending { it.duration ?: 0.0 } }, "Reverse" to { it.reversed() },
).map { (name, order) -> Ui.Choice(name) { Player.arrange(name, order) } })

@Composable
private fun QueueOptions(past: Boolean, edit: () -> Unit) {
    SheetTitle("Queue")
    if (!past && Player.queued.isNotEmpty()) OptionRow("Edit queue", Icons.Rounded.CheckCircleOutline, action = edit)
    if (!past && Player.shuffled && Player.context.size > 2) OptionRow("Shuffle again", Icons.Rounded.Shuffle) { Player.shuffleAgain() }
    OptionRow("Save as playlist", Icons.AutoMirrored.Rounded.PlaylistAdd) {
        Ui.naming = Ui.Naming("Save queue as playlist", Player.from ?: "Queue", text = "The song playing and everything after it, as a playlist on this phone.") { name ->
            Store.create(name.ifBlank { "Queue" }, (listOfNotNull(Player.now) + Player.coming).distinctBy { it.id }); Notice.show("Saved in Library")
        }
    }
}

@Composable
private fun RowScope.QueueTool(title: String, icon: ImageVector, on: Boolean, enabled: Boolean = true, action: () -> Unit) = Column(
    Modifier.weight(1f).heightIn(min = 56.dp).alpha(if (enabled) 1f else 0.4f).clip(RoundedCornerShape(6.dp)).background(Look.chip).clickable(enabled, onClick = action).padding(vertical = 6.dp), Arrangement.Center, Alignment.CenterHorizontally,
) {
    val tint = if (on) Look.accent else Color.White
    Icon(icon, null, Modifier.size(24.dp), tint); Words(title, 11, color = tint, modifier = Modifier.padding(top = 4.dp))
}
