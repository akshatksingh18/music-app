package com.akshat.encore

import androidx.activity.compose.BackHandler
import androidx.compose.animation.*
import androidx.compose.animation.core.Animatable
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.relocation.bringIntoViewRequester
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

/** The sheets from the bottom: an item's options, its playlists, the queue, the sleep timer; and the questions. */
@Composable
fun Sheets() {
    if (Ui.queue) Sheet({ Ui.queue = false }, true) { QueueSheet() }
    Ui.options?.let { item -> Sheet({ Ui.closeOptions() }) { Options(item, Ui.optionsAt) } }
    Ui.saving?.let { items -> Sheet({ Ui.saving = null }, true) { items.firstOrNull()?.let { Saving(it) } } }
    Ui.adding?.let { id -> Sheet({ Ui.adding = null }, true) { AddSongs(id) } }
    if (Ui.sleeping) Sheet({ Ui.sleeping = false }) { SheetTitle("Sleep timer"); SleepRows() }
    Ui.sheet?.let { shown -> Sheet({ if (Ui.sheet === shown) Ui.sheet = null }) { shown() } }
    Ui.full?.let { shown -> Full({ Ui.full = null }) { shown() } }
    Ui.naming?.let { ask ->
        var name by remember(ask) { mutableStateOf(ask.start) }
        AlertDialog(
            { Ui.naming = null }, { TextButton({ Ui.naming = null; ask.done(name) }) { Words(ask.action, 15, FontWeight.Bold, Look.accent) } }, dismissButton = { TextButton({ Ui.naming = null }) { Words("Cancel", 15) } },
            title = { Words(ask.title, 19, FontWeight.Bold) },
            text = { Column {
                if (ask.text != null) Words(ask.text, 14, color = Look.dim, lines = 3, modifier = Modifier.padding(bottom = 10.dp))
                OutlinedTextField(name, { name = it }, singleLine = ask.lines == 1, maxLines = ask.lines, label = { Words(ask.label, 13) })
            } }, containerColor = Look.surface,
        )
    }
    Ui.asking?.let { ask ->
        AlertDialog(
            { Ui.asking = null }, { TextButton({ Ui.asking = null; ask.run() }) { Words(ask.action, 15, FontWeight.Bold, Look.warn) } }, dismissButton = { TextButton({ Ui.asking = null }) { Words("Cancel", 15) } },
            title = { Words(ask.title, 19, FontWeight.Bold, lines = 2) }, text = if (ask.text.isEmpty()) null else ({ Words(ask.text, 14, color = Look.dim, lines = 6) }), containerColor = Look.surface,
        )
    }
}

/** Closes the sheet a row is in, before the row acts. */
val LocalClose = compositionLocalOf<() -> Unit> { {} }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Sheet(close: () -> Unit, whole: Boolean = false, content: @Composable ColumnScope.() -> Unit) = ModalBottomSheet(
    close, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = whole), containerColor = Look.sheet, contentColor = Color.White,
    dragHandle = { Box(Modifier.padding(vertical = 10.dp).size(36.dp, 5.dp).background(Color(0x4DFFFFFF), CircleShape)) },
    properties = ModalBottomSheetProperties(shouldDismissOnBackPress = false),
) {
    // The sheet's own Back only makes a tall one smaller first.
    BackHandler { close() }
    CompositionLocalProvider(LocalClose provides close) {
        if (whole) Column(Modifier.fillMaxHeight(0.94f), content = content) else Column(Modifier.heightIn(max = (LocalConfiguration.current.screenHeightDp * 0.9f).dp).verticalScroll(rememberScrollState()).padding(bottom = 16.dp), content = content)
    }
}

/** What a menu is for, at the top of its sheet. */
@Composable
fun OptionHead(item: Item, note: String? = null) {
    Row(Modifier.padding(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 14.dp).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
        ItemCover(item, 48.dp)
        Column(Modifier.padding(start = 12.dp)) {
            Words(item.title, 16, FontWeight.Medium)
            val line = (if (item.isTrack) listOf(item.artist, item.album).filter { it.isNotEmpty() }.joinToString(" • ") else item.subtitle).ifEmpty { item.artist }
            if (line.isNotEmpty()) Words(line, 13, color = Look.dim)
            if (note != null) Words(note, 12, color = Look.dim)
        }
    }
    Line()
    Spacer(Modifier.height(6.dp))
}

/** A row of a sheet: it closes the sheet and acts, or stays with [keep] (a switch, ticked while on). */
@Composable
fun OptionRow(title: String, icon: ImageVector? = null, on: Boolean = false, detail: String? = null, keep: Boolean = false, enabled: Boolean = true, action: () -> Unit) {
    val close = LocalClose.current
    Row(Modifier.fillMaxWidth().alpha(if (enabled) 1f else 0.4f).clickable(enabled) { if (!keep) close(); action() }.heightIn(min = 54.dp).padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
        if (icon != null) Box(Modifier.padding(end = 16.dp).width(26.dp), Alignment.Center) { Icon(icon, null, Modifier.size(24.dp), Look.dim) }
        Column(Modifier.weight(1f)) { Words(title, 16, lines = 2); if (detail != null) Words(detail, 13, color = Look.dim, lines = 2) }
        if (on) Icon(Icons.Rounded.Check, "On", tint = Look.accent)
    }
}

/** A group among the rows: a tap opens its choices under it, in the same sheet. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun OptionGroup(title: String, icon: ImageVector, content: @Composable ColumnScope.() -> Unit) {
    var open by rememberSaveable(title) { mutableStateOf(false) }
    val seen = remember { androidx.compose.foundation.relocation.BringIntoViewRequester() }
    LaunchedEffect(open) { if (open) { delay(60); seen.bringIntoView() } }
    val turn by androidx.compose.animation.core.animateFloatAsState(if (open) 180f else 0f, label = "group")
    Column(Modifier.bringIntoViewRequester(seen)) {
        Row(Modifier.fillMaxWidth().clickable(onClickLabel = if (open) "Close its choices" else "Show its choices") { open = !open }.heightIn(min = 54.dp).padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.padding(end = 16.dp).width(26.dp), Alignment.Center) { Icon(icon, null, Modifier.size(24.dp), Look.dim) }
            Words(title, 16, modifier = Modifier.weight(1f))
            Icon(Icons.Rounded.KeyboardArrowDown, null, Modifier.size(20.dp).rotate(turn), Look.dim)
        }
        if (open) Column(Modifier.padding(start = 26.dp), content = content)
    }
}

@Composable
fun SheetTitle(text: String) { Words(text, 16, FontWeight.Medium, lines = 2, modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 14.dp)); Line(); Spacer(Modifier.height(6.dp)) }

/** When the music pauses. */
@Composable
fun SleepRows() {
    for (minutes in listOf(5, 10, 15, 30, 45, 60, 90)) OptionRow("$minutes minutes") { Player.sleep(minutes) }
    OptionRow("End of this song") { Player.sleepAfter(1) }
    for (count in listOf(3, 5)) OptionRow("After $count songs") { Player.sleepAfter(count) }
    // A radio YouTube Music keeps adding to has no end.
    if (Player.radio == null && Player.context.isNotEmpty()) OptionRow("End of ${Player.from ?: "this list"}") { Player.sleepAtEnd() }
    if (Player.sleepAt != null) OptionRow("Add 10 minutes", Icons.Rounded.Add) { Player.sleepLonger() }
    else if (Player.sleepSongs > 0) OptionRow("One more song", Icons.Rounded.Add) { Player.sleepLonger() }
    if (Player.sleeps) OptionRow("Turn off") { Extras.timerOff(); Player.sleep(null) }
}

/** The playlists a song is in: ticks change a draft, which Done saves. */
@Composable
private fun ColumnScope.Saving(song: Item) {
    val inside = remember(song.id) { Store.playlists.filter { list -> list.items.any { it.videoId == song.videoId } }.map { it.id }.toSet() }
    var liked by remember(song.id) { mutableStateOf(Store.isLiked(song.videoId)) }
    var draft by remember(song.id) { mutableStateOf(inside) }
    var making by remember { mutableStateOf(false) }
    var name by remember { mutableStateOf("") }
    var find by remember { mutableStateOf("") }
    val ready = !making || name.isNotBlank()
    Box(Modifier.fillMaxWidth().padding(horizontal = 4.dp)) {
        Words("Cancel", 16, modifier = Modifier.align(Alignment.CenterStart).tap { Ui.saving = null }.padding(12.dp))
        Words("Save to", 17, FontWeight.Bold, modifier = Modifier.align(Alignment.Center))
        Words("Done", 16, FontWeight.Bold, if (ready) Look.accent else Look.dim, modifier = Modifier.align(Alignment.CenterEnd).tap { if (ready) { Ui.saving = null; Store.commit(song, liked, draft, name) } }.padding(12.dp))
    }
    LazyColumn(Modifier.weight(1f), contentPadding = PaddingValues(horizontal = 16.dp, vertical = 6.dp)) {
        item { Row(Modifier.padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) { Cover(song.thumbnail, 52.dp, 5.dp); Column(Modifier.padding(start = 12.dp)) { Words(song.title, 17, FontWeight.Bold); Words(song.artist, 15, color = Look.dim) } } }
        item {
            if (making) Row(verticalAlignment = Alignment.CenterVertically) {
                val ask = remember { FocusRequester() }
                LaunchedEffect(Unit) { ask.requestFocus() }
                OutlinedTextField(name, { name = it }, Modifier.weight(1f).focusRequester(ask), singleLine = true, label = { Words("New playlist name", 13) })
                IconTap(Icons.Rounded.Cancel, "Cancel new playlist", Look.dim) { making = false; name = "" }
            } else Row(Modifier.fillMaxWidth().tap { making = true }.heightIn(min = 52.dp), verticalAlignment = Alignment.CenterVertically) { Icon(Icons.Rounded.Add, null); Words("New playlist", 16, modifier = Modifier.padding(start = 12.dp)) }
        }
        item { Row(Modifier.fillMaxWidth().tap { liked = !liked }.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) { ItemCover(Store.likedList, 48.dp, 5.dp); Words("Liked songs", 16, modifier = Modifier.weight(1f).padding(start = 12.dp)); Tick(liked) } }
        if (Encore.prefs.getBoolean("autoLike", false)) item { Words("Songs added to playlists are also liked.", 13, color = Look.dim) }
        if (Store.playlists.size > 8) item { Box(Modifier.wide()) { FindField("Find a playlist", find) { find = it } } }
        items(Store.playlists.filter { it.name.contains(find.trim(), true) }.sortedByDescending { it.updated }, key = { it.id }) { list ->
            Row(Modifier.fillMaxWidth().tap { draft = if (list.id in draft) draft - list.id else draft + list.id }.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                ListCover(list, 48.dp)
                Column(Modifier.weight(1f).padding(start = 12.dp)) { Words(list.name, 16, lines = 2); Words(if (list.playsPrivate) "Private plays" else list.folder ?: "Playlist", 13, color = Look.dim) }
                Tick(list.id in draft)
            }
        }
    }
}

@Composable
fun Tick(on: Boolean) = Icon(if (on) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked, if (on) "Selected" else "Not selected", tint = if (on) Look.accent else Look.dim)
