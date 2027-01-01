package com.akshat.encore

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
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
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.*
import java.time.*
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import kotlinx.coroutines.*

/** A group of settings on one panel, with its heading above and its note below. */
@Composable
fun Panel(title: String? = null, note: String? = null, content: @Composable ColumnScope.() -> Unit) = Column(Modifier.padding(top = 20.dp)) {
    if (title != null) Words(title, 15, FontWeight.Bold, Look.dim, modifier = Modifier.padding(start = 16.dp, bottom = 8.dp))
    Column(Modifier.fillMaxWidth().background(Look.surface, RoundedCornerShape(10.dp)).padding(vertical = 4.dp), content = content)
    if (note != null) Words(note, 13, color = Look.dim, lines = 12, modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp))
}

@Composable
private fun Cell(modifier: Modifier = Modifier, content: @Composable RowScope.() -> Unit) = Row(modifier.fillMaxWidth().heightIn(min = 46.dp).padding(horizontal = 16.dp, vertical = 8.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically, content)

@Composable
fun SwitchRow(title: String, detail: String = "", on: Boolean, change: (Boolean) -> Unit) = Cell(Modifier.semantics(mergeDescendants = true) {}.clickable { change(!on) }) {
    Column(Modifier.weight(1f)) { Words(title, 16, lines = 2); if (detail.isNotEmpty()) Words(detail, 13, color = Look.dim, lines = 4) }
    Switch(on, { change(it) }, colors = SwitchDefaults.colors(checkedTrackColor = Look.accent, checkedThumbColor = Color.Black))
}

/** A switch kept under [key]. */
@Composable
fun KeptSwitch(title: String, detail: String, key: String, start: Boolean, flip: Boolean = false, changed: (Boolean) -> Unit = {}) {
    var on by remember { mutableStateOf(Encore.prefs.getBoolean(key, start) != flip) }
    SwitchRow(title, detail, on) { on = it; Encore.prefs.edit().putBoolean(key, it != flip).apply(); changed(it) }
}

/** Something to press. */
@Composable
fun PressRow(title: String, warn: Boolean = false, enabled: Boolean = true, press: () -> Unit) = Cell(if (enabled) Modifier.clickable(onClick = press) else Modifier.alpha(0.4f)) { Words(title, 16, color = if (warn) Look.warn else Look.accent, lines = 2) }

/** A name with its value; pressing it, when it can change, picks another. */
@Composable
fun ValueRow(title: String, value: String, press: (() -> Unit)? = null) = Cell(if (press == null) Modifier else Modifier.clickable(onClick = press)) {
    Words(title, 16, modifier = Modifier.weight(1f)); Words(value, 16, color = if (press == null) Look.dim else Look.accent)
}

@Composable
fun OpenRow(title: String, detail: String = "", press: () -> Unit) = Cell(Modifier.clickable(onClick = press)) {
    Column(Modifier.weight(1f)) { Words(title, 16); if (detail.isNotEmpty()) Words(detail, 13, color = Look.dim, lines = 4) }
    Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = Look.dim)
}

@Composable
fun NoteRow(text: String, color: Color = Look.dim) = Words(text, 13, color = color, lines = 8, modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp))

private val clockTime = DateTimeFormatter.ofPattern("h:mm a")

/** A time of day, in minutes, picked on a clock. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TimeRow(title: String, at: Int, set: (Int) -> Unit) {
    var picking by remember { mutableStateOf(false) }
    ValueRow(title, LocalTime.of(at / 60, at % 60).format(clockTime)) { picking = true }
    if (!picking) return
    val state = rememberTimePickerState(at / 60, at % 60, false)
    AlertDialog({ picking = false }, { TextButton({ picking = false; set(state.hour * 60 + state.minute) }) { Words("Set", 15, FontWeight.Bold, Look.accent) } }, dismissButton = { TextButton({ picking = false }) { Words("Cancel", 15) } }, text = { TimePicker(state) }, containerColor = Look.surface)
}

@Composable
fun BedtimeRows() {
    SwitchRow("Bedtime sleep timer", "Starts by itself when music plays at night. Turned off, it stays off until the next night.", Bedtime.on) { Bedtime.change(on = it) }
    if (!Bedtime.on) return
    TimeRow("From", Bedtime.from) { Bedtime.change(from = it) }
    TimeRow("Until", Bedtime.until) { Bedtime.change(until = it) }
    ValueRow("Pause after", "${Bedtime.minutes} minutes") { Ui.choose("Pause after", listOf(15, 30, 45, 60, 90).map { one -> Ui.Choice("$one minutes", on = one == Bedtime.minutes) { Bedtime.change(minutes = one) } }) }
}

/** The switches that keep parts of Home or of the side menu. */
@Composable
fun ShownPanel(title: String, place: String, parts: List<String>, note: String, order: Boolean = false) = Panel(title, note) {
    val off = ShownParts.hidden(place)
    for (part in parts) SwitchRow(part, on = part !in off) { ShownParts.toggle(place, part) }
    if (parts.any { it in off }) PressRow("Show all") { ShownParts.showAll(place) }
    if (order) OpenRow("Order of sections") { Ui.open(Route.More("Home order")) }
}

@Composable
fun HomeOrderPage() = Titled("Home order", { if (ShownParts.isOrdered("home")) Words("Reset", 16, FontWeight.Medium, Look.accent, modifier = Modifier.tap { ShownParts.resetOrder("home") }.padding(12.dp)) }) {
    val mover = remember { Mover() }
    val parts = ShownParts.ordered("home", homeParts)
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = dockSpace)) {
        Panel(note = "Drag a section to move it.") {
            for ((at, part) in mover.shown("home", parts.withIndex().toList())) key(part) {
                Row(Modifier.fillMaxWidth().heightIn(min = 46.dp).padding(start = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                    Words(part, 16, modifier = Modifier.weight(1f)); Bars(mover, "home", at, parts.size, part) { from, to -> ShownParts.move("home", homeParts, parts[from], to - from) }
                }
            }
        }
    }
}

@Composable
fun SyncPanel() = Panel("Account sync", "Likes, playlists and saved albums go to the signed-in account, so YouTube Music on a laptop shows them; the account's new likes come here. Playlists go up as private copies, without order, notes or covers; playlists with private plays stay on the phone. Changes go out a few seconds apart, at most 200 a day, while the app is open. Nothing on the phone is removed because of the account, and large removals wait for you.") {
    SwitchRow("Sync likes and playlists with the account", on = AccountSync.on) { AccountSync.turn(it) }
    if (AccountSync.on) {
        ValueRow("Waiting to send", "${AccountSync.pending}")
        AccountSync.status?.let { if (it == "In step") ValueRow(it, AccountSync.stepAt.format(clockTime)) else ValueRow("Now", it) }
        AccountSync.held?.let { NoteRow(it, Color.White); PressRow("Apply to the account", true) { AccountSync.allowRemovals() }; PressRow("Keep the account's") { AccountSync.keepAccount() } }
        PressRow("Sync now") { AccountSync.now() }
        PressRow("Start over", true) { Ui.asking = Ui.Asking("Compare everything again?", "The app forgets what the account holds and sends only what is missing. Phone playlists get new copies on the account; delete the old ones there.", "Start over") { AccountSync.forget() } }
    }
    AccountSync.problem?.let { NoteRow(it, Color(0xFFFF9F0A)) }
}

@Composable
fun ScrobblePanel() = Panel("Scrobbling", "Paste the user token from listenbrainz.org → Settings. A song counts once half of it, or 4 minutes, has played; each one sends its title, artist, album, length, start time and YouTube Music link. Nothing is sent in a private session. Disconnect forgets the token and listens not yet sent.") {
    val user = Scrobbler.user
    if (user != null) {
        SwitchRow("Send listens to ListenBrainz", on = Scrobbler.on) { Scrobbler.turn(it) }
        ValueRow("Account", user); ValueRow("Waiting to send", "${Scrobbler.waiting}")
        if (Scrobbler.waiting > 0) PressRow("Send now") { Scrobbler.flush() }
        PressRow("Disconnect", true) { Scrobbler.disconnect() }
    } else {
        var token by remember { mutableStateOf("") }
        var checking by remember { mutableStateOf(false) }
        Box(Modifier.fillMaxWidth().padding(16.dp)) {
            if (token.isEmpty()) Words("ListenBrainz user token", 16, color = Look.dim)
            BasicTextField(token, { token = it }, Modifier.fillMaxWidth().semantics { contentDescription = "ListenBrainz user token" }, singleLine = true, textStyle = TextStyle(Color.White, 16.sp), cursorBrush = SolidColor(Look.accent), visualTransformation = androidx.compose.ui.text.input.PasswordVisualTransformation())
        }
        PressRow(if (checking) "Checking…" else "Connect", enabled = token.isNotBlank() && !checking) { checking = true; Encore.scope.launch { Scrobbler.connect(token.trim()); checking = false } }
    }
    Scrobbler.problem?.let { NoteRow(it, Color(0xFFFF9F0A)) }
}

private fun day(text: String?) = text?.let { runCatching { LocalDateTime.parse(it).format(DateTimeFormatter.ofPattern("d MMM yyyy, h:mm a")) }.getOrDefault(it) } ?: "Never"

@Composable
fun BackupPanels() {
    var last by remember { mutableStateOf(Encore.prefs.getString("backupLast", null)) }
    Panel("Library backup", "Likes, playlists and history live only on this phone. Deleting the app deletes them, so keep a copy in Files or in a folder another app backs up. Restoring adds to what is here and removes nothing.") {
        PressRow("Back up to Files") {
            Files.save("encore-library-${LocalDate.now()}.json", "application/json", "Saved: ${Store.liked.size} liked songs, ${Store.playlists.size} playlists, ${Store.history.size} plays.", { last = LocalDateTime.now().truncatedTo(ChronoUnit.MINUTES).toString(); Encore.prefs.edit().putString("backupLast", last).apply() }) { Store.backup() }
        }
        PressRow("Restore from a backup") { Files.open(arrayOf("application/json", "text/*", "application/octet-stream")) { uri -> Encore.scope.launch { Notice.show(runCatching { Store.restore(Files.read(uri) ?: "") }.getOrElse { it.message ?: "That file did not open." }) } } }
        ValueRow("Last backup", day(last))
    }
    Panel("Automatic backup", "Once a day, when you leave the app, it saves \"Encore library backup.json\" in this folder, replacing the last copy. Pick a folder another app backs up so the copy outlives the app.") {
        if (AutoBackup.folder == null) PressRow("Choose a folder for daily copies") { AutoBackup.choose() }
        else {
            ValueRow("Folder", AutoBackup.folderName); ValueRow("Last copy", day(AutoBackup.last))
            PressRow("Back up now") { AutoBackup.run("Saved to ${AutoBackup.folderName}.") }
            PressRow("Change folder") { AutoBackup.choose() }
            PressRow("Turn off", true) { AutoBackup.stop() }
        }
    }
}

/** The days an alarm rings on, in words. */
private fun repeats(days: Set<Int>) = when (days) {
    emptySet<Int>() -> ""; (1..7).toSet() -> "Every day"; (1..5).toSet() -> "Weekdays"; setOf(6, 7) -> "Weekends"
    else -> days.sorted().joinToString(", ") { DayOfWeek.of(it).getDisplayName(java.time.format.TextStyle.SHORT, java.util.Locale.getDefault()) }
}

@Composable
fun AlarmPanel() = Panel("Wake-up alarm (experimental)", "Plays the playlist at that time, once or on the days chosen. Turn the volume up before you sleep: if the music has not started after half a minute, the phone's own alarm sound rings instead. Downloaded songs need no connection.") {
    if (Alarm.rings) PressRow("Stop the alarm sound", true) { Alarm.quiet() }
    if (Alarm.on) {
        val next = Alarm.next(); val left = Duration.between(LocalDateTime.now(), next).toMinutes() + 1
        ValueRow("Rings ${next.format(clockTime)}", Mine.name(Alarm.list))
        NoteRow(listOf(repeats(Alarm.days), if (Alarm.shuffle) "Shuffled" else "", "in " + listOf(if (left >= 1440) "${left / 1440} d" else "", if (left % 1440 >= 60) "${left % 1440 / 60} h" else "", if (left < 1440 && left % 60 > 0) "${left % 60} min" else "").filter { it.isNotEmpty() }.joinToString(" ").ifEmpty { "0 min" }).filter { it.isNotEmpty() }.joinToString(" · "))
        PressRow("Cancel alarm", true) { Alarm.change(on = false) }
    } else {
        TimeRow("Time", Alarm.time.toSecondOfDay() / 60) { Alarm.change(time = LocalTime.of(it / 60, it % 60)) }
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp), Arrangement.SpaceBetween) {
            val first = java.time.temporal.WeekFields.of(java.util.Locale.getDefault()).firstDayOfWeek
            for (day in (0L..6L).map { first.plus(it) }) {
                val on = day.value in Alarm.days
                val name = day.getDisplayName(java.time.format.TextStyle.FULL, java.util.Locale.getDefault())
                Box(Modifier.size(36.dp).clip(CircleShape).background(if (on) Look.accent else Color(0x33FFFFFF)).semantics { contentDescription = name; selected = on }.clickable { Alarm.change(days = if (on) Alarm.days - day.value else Alarm.days + day.value) }, Alignment.Center) { Words(name.take(1), 13, FontWeight.Bold, if (on) Color.Black else Color.White) }
            }
        }
        ValueRow("Playlist", if (Alarm.list.isEmpty()) "Choose" else Mine.name(Alarm.list)) { Ui.choose("Playlist", (Store.playlists.map { it.asItem } + Store.smart.map { it.asItem } + Store.likedList).map { one -> Ui.Choice(one.title, on = one.browseId == Alarm.list) { Alarm.change(list = one.browseId!!) } }) }
        SwitchRow("Shuffle", on = Alarm.shuffle) { Alarm.change(shuffle = it) }
        PressRow("Set alarm", enabled = Alarm.list.isNotEmpty()) { Alarm.change(on = true) }
    }
}
