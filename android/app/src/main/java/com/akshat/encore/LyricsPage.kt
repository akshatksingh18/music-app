package com.akshat.encore

import android.content.Intent
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.*
import androidx.compose.foundation.interaction.collectIsDraggedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.*
import androidx.compose.ui.window.*
import kotlinx.coroutines.delay
import org.json.JSONArray
import org.json.JSONObject

/** What was chosen for a song's lyrics: another version, a nudge in time, or none. */
object LyricsKept {
    private val file get() = java.io.File(Encore.app.filesDir, "lyrics.json")
    private val all by lazy { runCatching { JSONObject(file.readText()) }.getOrDefault(JSONObject()) }
    var changes by mutableIntStateOf(0); private set

    private fun set(id: String, key: String, value: Any?) {
        val one = all.obj(id) ?: JSONObject().also { all.put(id, it) }
        if (value == null) one.remove(key) else one.put(key, value)
        runCatching { file.writeText(all.toString()) }
        changes++
    }

    fun nudge(id: String?): Double = id?.let { all.obj(it)?.optDouble("nudge", 0.0) } ?: 0.0
    fun nudge(id: String, by: Double) = set(id, "nudge", (nudge(id) + by).takeIf { kotlin.math.abs(it) > 0.01 })
    fun hidden(id: String?): Boolean = id?.let { all.obj(it)?.optBoolean("hidden") } ?: false
    fun hide(id: String, on: Boolean) = set(id, "hidden", if (on) true else null)
    fun pick(id: String): Music.Lyrics? = all.obj(id)?.let { read(it.obj("pick")) }
    fun keep(id: String, lyrics: Music.Lyrics?) { set(id, "hidden", null); set(id, "nudge", null); set(id, "pick", lyrics?.let { write(it) }) }

    fun write(lyrics: Music.Lyrics): JSONObject = JSONObject().put("plain", lyrics.plain).put("source", lyrics.source).put("lines", JSONArray(lyrics.lines.map { JSONArray(listOf(it.time, it.text)) }))
    fun read(json: JSONObject?): Music.Lyrics? = json?.str("plain")?.let { plain ->
        Music.Lyrics(json.arr("lines").mapNotNull { (it as? JSONArray)?.let { line -> Music.Line(line.optDouble(0), line.optString(1)) } }, plain, json.str("source") ?: "")
    }
    /** A song's kept words: the version picked for it, or its download's. */
    fun text(id: String): String? = words(id) ?: if (Downloads.contains(id)) texts[id] ?: Downloads.lyrics(id)?.plain?.also { texts[id] = it } else null
    private val texts = HashMap<String, String>()
    private fun words(id: String): String? = all.obj(id)?.obj("pick")?.str("plain")
}

@Composable
fun LyricsCard(song: Item, card: Color) {
    val changes = LyricsKept.changes
    var words by remember(song.videoId) { mutableStateOf<Music.Lyrics?>(null) }
    var asked by remember(song.videoId) { mutableStateOf(false) }
    var picking by remember { mutableStateOf(false) }
    LaunchedEffect(song.videoId, changes) { if (words == null) delay(700); words = Music.lyrics(song); asked = true }
    val hidden = LyricsKept.hidden(song.videoId)
    val shown = words.takeIf { !hidden }
    Column(Modifier.padding(horizontal = 12.dp).fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(lerp(card, Color.White, 0.18f)).tap { if (shown != null) Ui.lyrics = true }.padding(16.dp)) {
        Words("Lyrics preview", 16, FontWeight.Bold, modifier = Modifier.padding(bottom = 10.dp))
        if (shown == null) {
            Words(if (hidden) "Lyrics are hidden for this song." else if (asked) "No lyrics found for this song." else "Looking for lyrics…", 16, FontWeight.Medium, Look.onTile)
            if (hidden) Words("Show them", 13, FontWeight.Bold, modifier = Modifier.tap { LyricsKept.hide(song.videoId!!, false) }.padding(top = 12.dp))
            else if (asked) Words("Look for other lyrics", 13, FontWeight.Bold, modifier = Modifier.tap { picking = true }.padding(top = 12.dp))
        } else {
            val at = if (shown.lines.isEmpty()) -1 else currentLine(shown.lines, song)
            val lines = if (shown.lines.isEmpty()) shown.plain.lines().filter { it.isNotBlank() } else shown.lines.map { it.text }
            val from = (at - 1).coerceAtLeast(0)
            lines.drop(from).take(5).forEachIndexed { index, line -> Words(line.ifEmpty { "♪" }, 20, FontWeight.Bold, if (at < 0 || from + index == at) Color.White else Color(0x80FFFFFF), 2, Modifier.padding(vertical = 4.dp)) }
            Words(if (shown.lines.isEmpty()) "Show lyrics · not timed" else "Show lyrics", 13, FontWeight.Bold, modifier = Modifier.padding(top = 10.dp))
        }
    }
    if (Ui.lyrics) LyricsScreen(song, shown, asked, card) { picking = true }
    if (picking) Versions(song) { picking = false }
}

@Composable
private fun currentLine(lines: List<Music.Line>, song: Item): Int {
    var at by remember(lines) { mutableIntStateOf(-1) }
    LaunchedEffect(lines) { while (true) { at = lines.indexOfLast { it.time <= Player.position + 0.2 - LyricsKept.nudge(song.videoId) }; delay(150) } }
    return at
}

@Composable
fun Full(close: () -> Unit, content: @Composable () -> Unit) = Dialog(close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) { content() }

/** Keeps the screen on while its page shows. */
@Composable
fun StayAwake() {
    val view = androidx.compose.ui.platform.LocalView.current
    DisposableEffect(view) { view.keepScreenOn = true; onDispose { view.keepScreenOn = false } }
}

@Composable
private fun LyricsScreen(song: Item, lyrics: Music.Lyrics?, asked: Boolean, card: Color, pick: () -> Unit) = Full({ Ui.lyrics = false }) {
    StayAwake()
    val context = LocalContext.current
    val lines = lyrics?.lines ?: emptyList()
    val at = currentLine(lines, song)
    val list = rememberLazyListState()
    val moving by list.interactionSource.collectIsDraggedAsState()
    var following by remember { mutableStateOf(true) }
    var menu by remember { mutableStateOf(false) }
    var sharing by remember { mutableStateOf(false) }
    var spoken by remember { mutableStateOf(Encore.prefs.getBoolean("pronounce", false)) }
    var alone by remember { mutableStateOf(Encore.prefs.getBoolean("pronounceAlone", false)) }
    LaunchedEffect(moving) { if (moving) following = false else { delay(3000); following = true } }
    LaunchedEffect(at, following) { if (at >= 0 && following) list.animateScrollToItem(at, -500) }
    Column(Modifier.fillMaxSize().background(lerp(card, Color.Black, 0.1f)).safeDrawingPadding()) {
        Row(Modifier.padding(horizontal = 8.dp).height(56.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f).padding(start = 12.dp)) { Words(song.title, 15, FontWeight.Bold); Words(song.artist, 13, color = Look.onTile) }
            IconTap(Icons.Rounded.IosShare, "Share lyrics", size = 21.dp) { if (lyrics != null) sharing = true }
            IconTap(Icons.Rounded.MoreHoriz, "Lyrics options") { menu = true }
            IconTap(Icons.Rounded.KeyboardArrowDown, "Close lyrics", size = 30.dp) { Ui.lyrics = false }
        }
        @Composable
        fun Line(text: String, tint: Color, size: Int, tap: Modifier) {
            val latin = if (spoken) remember(text) { Pronounce.line(text) } else null
            Column(tap.fillMaxWidth().padding(vertical = 8.dp)) {
                if (latin == null || !alone) Words(text.ifEmpty { "♪" }, size, FontWeight.Bold, tint, 5)
                if (latin != null) Words(latin, if (alone) size else 16, if (alone) FontWeight.Bold else FontWeight.Medium, if (alone) tint else tint.copy(alpha = tint.alpha * 0.8f), 5)
            }
        }
        LazyColumn(Modifier.weight(1f), list, PaddingValues(20.dp)) {
            if (lyrics == null) item { Words(if (asked) "No lyrics to show for this song." else "Looking for lyrics…", 20, FontWeight.Bold, Look.onTile, 3) }
            else if (lines.isEmpty()) items(lyrics.plain.lines()) { Line(it, Color.White, 21, Modifier) }
            itemsIndexed(lines) { index, line -> Line(line.text, if (index <= at) Color.White.copy(alpha = if (index == at) 1f else 0.7f) else Color(0x73000000), 25, Modifier.tap { Player.seek((line.time + LyricsKept.nudge(song.videoId)).coerceAtLeast(0.0)) }) }
            if (lyrics != null) item { Words("Lyrics from ${lyrics.source}" + if (lines.isEmpty()) " · not timed" else "", 12, color = Look.onTile, modifier = Modifier.padding(top = 20.dp)) }
        }
        Column(Modifier.padding(horizontal = 24.dp, vertical = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Scrubber()
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(24.dp)) {
                IconTap(Icons.Rounded.SkipPrevious, "Previous", size = 36.dp) { Player.skipPrevious() }; WhitePlay(56.dp); IconTap(Icons.Rounded.SkipNext, "Next", size = 36.dp) { Player.next() }
            }
        }
    }
    val id = song.videoId ?: return@Full
    if (menu) Sheet({ menu = false }) {
        if (lines.isNotEmpty()) {
            val now = LyricsKept.changes.let { LyricsKept.nudge(id) }
            Row(Modifier.padding(horizontal = 16.dp).heightIn(min = 54.dp), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) { Words("Timing", 16); Words(if (now == 0.0) "As published" else "%+.2f s".format(now), 13, color = Look.dim) }
                IconTap(Icons.Rounded.Remove, "Lyrics earlier") { LyricsKept.nudge(id, -0.25) }; IconTap(Icons.Rounded.Add, "Lyrics later") { LyricsKept.nudge(id, 0.25) }
            }
        }
        if (lyrics != null) {
            if (lyrics.texts.any { Pronounce.applies(it) }) {
                OptionRow("Pronunciation", Icons.Rounded.RecordVoiceOver, spoken) { spoken = !spoken; Encore.prefs.edit().putBoolean("pronounce", spoken).apply() }
                if (spoken) OptionRow("Hide the original lines", Icons.Rounded.VisibilityOff, alone) { alone = !alone; Encore.prefs.edit().putBoolean("pronounceAlone", alone).apply() }
            }
            OptionRow("Translate in the phone's translator", Icons.Rounded.Translate) {
                menu = false
                val text = lyrics.texts.joinToString("\n")
                val open = Intent(if (android.os.Build.VERSION.SDK_INT >= 29) Intent.ACTION_TRANSLATE else Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
                runCatching { context.startActivity(open) }.onFailure { runCatching { context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), "Translate with")) } }
            }
            OptionRow("Wrong lyrics: hide them", Icons.Rounded.Block) { menu = false; Ui.lyrics = false; LyricsKept.hide(id, true); Notice.show("Lyrics hidden for this song", "Undo") { LyricsKept.hide(id, false) } }
        }
        OptionRow("Other lyrics", Icons.Rounded.ManageSearch) { menu = false; pick() }
    }
    if (sharing && lyrics != null) LyricsShare(song, lyrics, lines.getOrNull(at)?.text) { sharing = false }
}

/** Every version found for the song; the one picked stays with it. */
@Composable
private fun Versions(song: Item, close: () -> Unit) = Full(close) {
    val found = load(song.id) { Music.versions(song) }
    Column(Modifier.fillMaxSize().background(Look.page).safeDrawingPadding()) {
        Row(Modifier.height(48.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) { IconTap(Icons.Rounded.Close, "Close") { close() }; Words("Other lyrics", 19, FontWeight.Bold) }
        LazyColumn(contentPadding = PaddingValues(16.dp)) {
            item { Row(Modifier.fillMaxWidth().tap { LyricsKept.keep(song.videoId!!, null); close() }.padding(vertical = 12.dp)) { Words("Choose by itself", 16, FontWeight.Medium) } }
            if (found.value == null) item { found.problem?.let { Problem(it, found.again) } ?: Loading() }
            else if (found.value.isEmpty()) item { Words("LRCLIB has no lyrics for this title and artist.", 14, color = Look.dim, lines = 3) }
            items(found.value ?: emptyList()) { one ->
                Column(Modifier.fillMaxWidth().tap { LyricsKept.keep(song.videoId!!, one.lyrics); close(); Notice.show("Lyrics kept for this song") }.padding(vertical = 10.dp)) {
                    Words("${one.title} · ${one.artist}", 15, FontWeight.Medium)
                    Words(listOf(clock(one.length), one.album, if (one.lyrics.lines.isEmpty()) "not timed" else "timed").filter { it.isNotEmpty() }.joinToString(" • "), 13, color = Look.dim)
                    Words(one.lyrics.texts.filter { it.isNotBlank() }.take(2).joinToString(" / "), 13, color = Look.dim, lines = 2)
                }
            }
        }
    }
}

/** Up to five lines in a row, as a picture with the song's cover. */
@Composable
private fun LyricsShare(song: Item, lyrics: Music.Lyrics, sung: String?, close: () -> Unit) = Full(close) {
    val context = LocalContext.current
    val lines = remember(lyrics) { lyrics.texts.map { it.trim() }.filter { it.isNotEmpty() } }
    var from by remember { mutableIntStateOf(lines.indexOf(sung).coerceAtLeast(0)) }
    var to by remember { mutableIntStateOf(from) }
    val hue = hueOf(song.artwork(200), song.title)
    Column(Modifier.fillMaxSize().background(Look.page).safeDrawingPadding()) {
        Row(Modifier.height(48.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconTap(Icons.Rounded.Close, "Close") { close() }; Words("Share lyrics", 19, FontWeight.Bold, modifier = Modifier.weight(1f))
            Solid("Share") { Share.picture(context, song.title) { Share.card(song, lines.subList(from, to + 1), song.title, song.artist, hue) } }
        }
        Words("Pick up to five lines", 13, color = Look.dim, modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp))
        LazyColumn(state = rememberLazyListState((from - 2).coerceAtLeast(0)), contentPadding = PaddingValues(16.dp)) {
            itemsIndexed(lines) { at, line ->
                val on = at in from..to
                Box(Modifier.fillMaxWidth().padding(vertical = 3.dp).clip(RoundedCornerShape(8.dp)).background(if (on) Hues.card(hue) else Look.surface).tap {
                    when { on && from == to -> {}; at == from -> from++; at == to -> to--; at == from - 1 && to - from < 4 -> from--; at == to + 1 && to - from < 4 -> to++; else -> { from = at; to = at } }
                }.padding(14.dp)) { Words(line, 17, FontWeight.Bold, if (on) Color.White else Look.dim, 4) }
            }
        }
    }
}
