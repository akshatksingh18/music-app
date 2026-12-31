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

/** The sheets from the bottom: an item's options, its playlists, the queue, the sleep timer; and the questions. */
@Composable
fun Sheets() {
    Ui.options?.let { item -> Sheet({ Ui.options = null }) { Options(item) } }
    Ui.saving?.let { items -> Sheet({ Ui.saving = null }) { Saving(items) } }
    if (Ui.queue) Sheet({ Ui.queue = false }, true) { QueueSheet() }
    if (Ui.sleeping) Sheet({ Ui.sleeping = false }) { SleepTimes() }
    if (Ui.speeding) Sheet({ Ui.speeding = false }) { Speeds() }
    Ui.sheet?.let { shown -> Sheet({ if (Ui.sheet === shown) Ui.sheet = null }) { shown() } }
    Ui.full?.let { shown -> Full({ Ui.full = null }) { shown() } }
    Ui.naming?.let { ask ->
        var name by remember(ask) { mutableStateOf(ask.start) }
        AlertDialog(
            { Ui.naming = null }, { TextButton({ Ui.naming = null; ask.done(name) }) { Words("Save", 15, FontWeight.Bold, Look.accent) } }, dismissButton = { TextButton({ Ui.naming = null }) { Words("Cancel", 15) } },
            title = { Words(ask.title, 19, FontWeight.Bold) },
            text = { OutlinedTextField(name, { name = it }, singleLine = ask.lines == 1, maxLines = ask.lines, label = { Words(ask.label, 13) }) }, containerColor = Look.surface,
        )
    }
    Ui.asking?.let { ask ->
        AlertDialog(
            { Ui.asking = null }, { TextButton({ Ui.asking = null; ask.run() }) { Words(ask.action, 15, FontWeight.Bold, Color(0xFFFF6B6B)) } }, dismissButton = { TextButton({ Ui.asking = null }) { Words("Cancel", 15) } },
            title = { Words(ask.title, 19, FontWeight.Bold, lines = 2) }, text = { Words(ask.text, 14, color = Look.dim, lines = 6) }, containerColor = Look.surface,
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Sheet(close: () -> Unit, whole: Boolean = false, content: @Composable ColumnScope.() -> Unit) = ModalBottomSheet(
    close, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = whole), containerColor = Look.sheet, contentColor = Color.White,
) { if (whole) Column(Modifier.fillMaxHeight(0.92f), content = content) else Column(Modifier.verticalScroll(rememberScrollState()).padding(bottom = 16.dp), content = content) }

@Composable
fun OptionRow(title: String, icon: ImageVector? = null, on: Boolean = false, detail: String? = null, action: () -> Unit) = Row(Modifier.fillMaxWidth().tap(action = action).heightIn(min = 54.dp).padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
    if (icon != null) Icon(icon, null, Modifier.padding(end = 16.dp).size(24.dp), Look.dim)
    Column(Modifier.weight(1f)) { Words(title, 16); if (detail != null) Words(detail, 13, color = Look.dim, lines = 2) }
    if (on) Icon(Icons.Rounded.Check, "On", tint = Look.accent)
}

@Composable
fun SheetTitle(text: String) = Words(text, 17, FontWeight.Bold, lines = 2, modifier = Modifier.padding(16.dp))

@Composable
private fun SleepTimes() {
    fun pick(run: () -> Unit) { Ui.sleeping = false; run() }
    SheetTitle("Sleep timer")
    if (Player.sleeps) {
        OptionRow(if (Player.sleepAt != null) "10 more minutes" else "One more song", Icons.Rounded.Add) { pick { Player.sleepLonger() } }
        OptionRow("Turn off the timer", Icons.Rounded.Close) { pick { Extras.timerOff(); Player.sleep(null) } }
        Line()
    }
    for (minutes in listOf(5, 10, 15, 30, 45, 60, 90)) OptionRow(when (minutes) { 60 -> "1 hour"; 90 -> "1 hour 30 minutes"; else -> "$minutes minutes" }, Icons.Rounded.Bedtime) { pick { Player.sleep(minutes) } }
    OptionRow("End of this song", Icons.Rounded.MusicNote, Player.sleepSongs == 1) { pick { Player.sleepAfter(1) } }
    for (count in listOf(3, 5)) OptionRow("After $count songs", Icons.Rounded.MusicNote, Player.sleepSongs == count) { pick { Player.sleepAfter(count) } }
    if (Player.queued.isEmpty() && Player.context.isNotEmpty()) OptionRow("End of this list", Icons.AutoMirrored.Rounded.QueueMusic) { pick { Player.sleepAfter(Player.context.size + 1) } }
}

@Composable
private fun Speeds() {
    SheetTitle("Speed")
    var only by remember { mutableStateOf(Extras.songSpeed(Player.now) != null) }
    for (speed in listOf(0.75f, 1f, 1.25f, 1.5f, 2f)) OptionRow(if (speed == 1f) "Normal" else "$speed×", Icons.Rounded.Speed, Player.speed == speed) { Ui.speeding = false; Player.changeSpeed(speed, only) }
    Line()
    OptionRow("Only for this song", Icons.Rounded.MusicNote, only) { only = !only; if (!only) { Extras.keepSpeed(Player.now, 1f, false); Player.applySpeed() } }
    var follows by remember { mutableStateOf(Encore.prefs.getBoolean("pitchFollows", false)) }
    OptionRow("Pitch follows speed", Icons.Rounded.GraphicEq, follows) { follows = !follows; Encore.prefs.edit().putBoolean("pitchFollows", follows).apply(); Player.applySpeed() }
}

@Composable
private fun Saving(items: List<Item>) {
    val song = items.singleOrNull()
    var find by remember { mutableStateOf("") }
    SheetTitle(if (song != null) "Save in" else "Save ${songs(items.size)} in")
    OptionRow("New playlist", Icons.Rounded.Add) { Ui.saving = null; Ui.newPlaylist(items) }
    if (Store.playlists.size >= 8) FindField("Find a playlist", find) { find = it }
    val liked = items.all { Store.isLiked(it.videoId) }
    if (find.isBlank()) Row(Modifier.fillMaxWidth().tap { if (song != null) Store.setLiked(song, !liked) else { val count = Store.like(items); Ui.saving = null; Notice.show("Added ${songs(count)} to Liked songs") } }.padding(horizontal = 16.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        ItemCover(Store.likedList, 48.dp); Words("Liked songs", 16, modifier = Modifier.weight(1f).padding(start = 12.dp)); Tick(liked)
    }
    for (list in Store.playlists.filter { it.asItem.matches(find) }) {
        val inside = items.all { song -> list.items.any { it.videoId == song.videoId } }
        Row(Modifier.fillMaxWidth().tap { if (song != null) Store.toggleIn(list.id, song) else { val count = Store.add(list.id, items); Ui.saving = null; Notice.show("Added ${songs(count)} to ${list.name}") } }.padding(horizontal = 16.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            ListCover(list, 48.dp)
            Column(Modifier.weight(1f).padding(start = 12.dp)) { Words(list.name, 16); Words(listOfNotNull(songs(list.items.size), list.folder).joinToString(" • "), 13, color = Look.dim) }
            Tick(inside)
        }
    }
}

@Composable
fun Tick(on: Boolean) = Icon(if (on) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked, if (on) "Chosen" else "Not chosen", tint = if (on) Look.accent else Look.dim)
