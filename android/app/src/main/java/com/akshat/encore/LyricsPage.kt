package com.akshat.encore

import android.content.Intent
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.*
import androidx.compose.foundation.interaction.collectIsDraggedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.Undo
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.Icon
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
    fun chosen(id: String?) = id != null && all.obj(id)?.obj("pick") != null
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

/** The song's colour a little lighter, so black waiting lines read on it. */
private fun lyricsColor(card: Color) = lerp(card, Color.White, 0.22f)

/** The lines being sung, on the song's colour; a tap opens them full screen. */
@Composable
fun LyricsCard(song: Item, card: Color) {
    val changes = LyricsKept.changes
    var words by remember(song.videoId) { mutableStateOf<Music.Lyrics?>(null) }
    var asked by remember(song.videoId) { mutableStateOf(false) }
    var picking by remember { mutableStateOf(false) }
    LaunchedEffect(song.videoId, changes) { if (words == null) delay(700); words = Music.lyrics(song); asked = true }
    val hidden = LyricsKept.hidden(song.videoId)
    val shown = words.takeIf { !hidden }
    PlayerCard("Lyrics preview", fill = lyricsColor(card), modifier = Modifier.tap { if (shown != null && !shown.instrumental) Ui.lyrics = true }) {
        if (shown != null && !shown.instrumental) {
            val at = if (shown.lines.isEmpty()) -1 else currentLine(shown.lines, song)
            val lines = if (shown.lines.isEmpty()) shown.plain.lines().filter { it.isNotBlank() } else shown.lines.map { it.text }
            val from = at.coerceIn(0, (lines.size - 4).coerceAtLeast(0))
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                lines.drop(from).take(4).forEachIndexed { index, line -> Words(line.ifEmpty { "♪" }, 24, FontWeight.Bold, if (shown.lines.isEmpty() || from + index <= at) Color.White else Color(0xB3000000), 2) }
                Box(Modifier.padding(top = 6.dp).height(34.dp).clip(RoundedCornerShape(17.dp)).background(Color.White).clickable { Ui.lyrics = true }.padding(horizontal = 16.dp), Alignment.Center) { Words("Show lyrics", 13, FontWeight.Bold, Color.Black) }
            }
        } else if (shown == null && !asked && !hidden) Loading()
        else {
            Words(if (shown != null) "Instrumental" else if (hidden) "Lyrics are hidden for this song." else "No lyrics found for this song.", 16, color = Color(0xCCFFFFFF), lines = 2)
            Row(Modifier.padding(top = 14.dp), Arrangement.spacedBy(24.dp)) {
                if (hidden) Words("Show them again", 13, FontWeight.Bold, modifier = Modifier.tap { LyricsKept.hide(song.videoId!!, false) })
                if (!Downloads.offline && Encore.prefs.getBoolean("syncedLyrics", true)) Words("Other lyrics", 13, FontWeight.Bold, modifier = Modifier.tap { picking = true })
            }
        }
    }
    if (Ui.lyrics) LyricsScreen(song, shown, asked, card) { picking = true }
    if (picking) Versions(song) { picking = false }
}

@Composable
private fun currentLine(lines: List<Music.Line>, song: Item): Int {
    var at by remember(lines) { mutableIntStateOf(-1) }
    LaunchedEffect(lines) { while (true) { at = lines.indexOfLast { it.time <= Player.position + 0.15 - LyricsKept.nudge(song.videoId) }; delay(150) } }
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
    var timing by remember { mutableStateOf(false) }
    var sharing by remember { mutableStateOf(false) }
    var spoken by remember { mutableStateOf(Encore.prefs.getBoolean("pronounce", false)) }
    var alone by remember { mutableStateOf(Encore.prefs.getBoolean("pronounceAlone", false)) }
    LaunchedEffect(moving) { if (moving) following = false else { delay(3000); following = true } }
    LaunchedEffect(at, following) { if (at >= 0 && following) list.animateScrollToItem(at, -list.layoutInfo.viewportSize.height * 3 / 10) }
    val id = song.videoId
    val canPick = id != null && !Downloads.offline && Encore.prefs.getBoolean("syncedLyrics", true)
    @Composable fun Menu() {
        SheetTitle(song.title)
        if (lyrics != null && !lyrics.instrumental) OptionGroup("Translation and pronunciation", Icons.Rounded.Translate) {
            OptionRow("Lyrics only", on = !spoken) { spoken = false; Encore.prefs.edit().putBoolean("pronounce", false).apply() }
            if (lyrics.texts.any { Pronounce.applies(it) }) OptionRow("Pronunciation", on = spoken) { spoken = true; Encore.prefs.edit().putBoolean("pronounce", true).apply() }
            OptionRow("Translation", detail = "In this phone's translator") {
                val text = lyrics.texts.joinToString("\n")
                val open = Intent(if (android.os.Build.VERSION.SDK_INT >= 29) Intent.ACTION_TRANSLATE else Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
                runCatching { context.startActivity(open) }.onFailure { runCatching { context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), "Translate with")) } }
            }
            if (spoken) OptionRow("Hide the original lines", Icons.Rounded.VisibilityOff, alone, keep = true) { alone = !alone; Encore.prefs.edit().putBoolean("pronounceAlone", alone).apply() }
        }
        if (lines.isNotEmpty()) OptionRow("Lyrics timing", Icons.Rounded.Timer) { timing = true }
        if (lyrics != null && !lyrics.instrumental) OptionRow("Share lyrics", Icons.Rounded.IosShare) { sharing = true }
        if (canPick) OptionRow("Other lyrics", Icons.Rounded.ManageSearch, action = pick)
        if (lyrics != null && id != null) OptionRow("Wrong lyrics: hide them", Icons.Rounded.VisibilityOff) { Ui.lyrics = false; LyricsKept.hide(id, true); Notice.show("Lyrics hidden for this song", "Undo") { LyricsKept.hide(id, false) } }
    }
    Column(Modifier.fillMaxSize().background(lyricsColor(card)).safeDrawingPadding()) {
        Row(Modifier.padding(horizontal = 14.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconTap(Icons.Rounded.KeyboardArrowDown, "Close", size = 30.dp) { Ui.lyrics = false }
            Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) { Words(song.title, 13, FontWeight.Bold); Words(song.artist, 13, color = Look.onTile) }
            IconTap(Icons.Rounded.MoreHoriz, "Lyrics options") { if (lyrics != null || canPick) Ui.sheet = { Menu() } }
        }
        @Composable
        fun Line(text: String, tint: Color, tap: Modifier) {
            val latin = if (spoken) remember(text) { Pronounce.line(text) } else null
            Column(tap.fillMaxWidth().padding(vertical = 11.dp)) {
                Words(if (alone && latin != null) latin else text.ifEmpty { "♪" }, 25, FontWeight.Bold, tint, 6)
                if (latin != null && !alone) Words(latin, 20, FontWeight.Medium, if (tint == Color.White) Look.onTile else tint, 5)
            }
        }
        Box(Modifier.weight(1f)) {
            LazyColumn(Modifier.fillMaxSize(), list, PaddingValues(start = 24.dp, end = 24.dp, top = 14.dp, bottom = 200.dp)) {
                if (lyrics == null) item { if (asked) Words("No lyrics found for this song.", 16, color = Look.onTile, lines = 3, modifier = Modifier.padding(top = 60.dp)) else Loading() }
                else if (lyrics.instrumental) item { Words("Instrumental", 20, FontWeight.SemiBold, Look.onTile) }
                else if (lines.isEmpty()) { item { Words("These lyrics are not timed to the song.", 12, color = Look.onTile) }; items(lyrics.plain.lines()) { Line(it, Color.White, Modifier) } }
                itemsIndexed(lines) { index, line -> Line(line.text, if (index == at) Color.White else if (index < at) Color(0xE6FFFFFF) else Color(0xB3000000), Modifier.tap(label = "Play from this line") { Player.seek((line.time + LyricsKept.nudge(id)).coerceAtLeast(0.0)) }) }
                if (lyrics != null) item { Words("Source: ${lyrics.source}", 12, color = Look.onTile, modifier = Modifier.padding(top = 20.dp)) }
            }
            if (timing && id != null) Row(Modifier.align(Alignment.BottomEnd).padding(10.dp).background(Look.raised.copy(alpha = 0.92f), RoundedCornerShape(22.dp)), verticalAlignment = Alignment.CenterVertically) {
                val now = LyricsKept.changes.let { LyricsKept.nudge(id) }
                IconTap(Icons.Rounded.Remove, "Earlier", size = 18.dp) { if (now > -5) LyricsKept.nudge(id, -0.25) }
                Words(if (now == 0.0) "In time" else "%+.2f s".format(now), 12, FontWeight.SemiBold, modifier = Modifier.tap(label = "Reset the timing") { LyricsKept.nudge(id, -now) }.padding(horizontal = 8.dp, vertical = 12.dp))
                IconTap(Icons.Rounded.Add, "Later", size = 18.dp) { if (now < 5) LyricsKept.nudge(id, 0.25) }
                IconTap(Icons.Rounded.Close, "Hide timing", Look.dim, 18.dp) { timing = false }
            }
        }
        Column(Modifier.padding(horizontal = 24.dp, vertical = 8.dp)) {
            Scrubber()
            Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
                Spacer(Modifier.size(44.dp))
                IconTap(Icons.Rounded.SkipPrevious, "Previous", size = 36.dp) { Player.skipPrevious() }; WhitePlay(64.dp); IconTap(Icons.Rounded.SkipNext, "Next", size = 36.dp) { Player.next() }
                IconTap(Icons.Rounded.IosShare, "Share lyrics", size = 21.dp) { if (lyrics?.instrumental == false) sharing = true }
            }
        }
    }
    if (sharing && lyrics != null) LyricsShare(song, lyrics, lines.getOrNull(at)?.text) { sharing = false }
}

/** Every version found for the song; the one picked stays with it. */
@Composable
private fun Versions(song: Item, close: () -> Unit) = Sheet(close, true) {
    val found = load(song.id) { Music.versions(song) }
    Box(Modifier.fillMaxWidth().padding(bottom = 6.dp)) { Words("Close", 16, modifier = Modifier.align(Alignment.CenterStart).tap { close() }.padding(horizontal = 16.dp, vertical = 8.dp)); Words("Other lyrics", 17, FontWeight.Bold, modifier = Modifier.align(Alignment.Center)) }
    LazyColumn(contentPadding = PaddingValues(16.dp)) {
        if (LyricsKept.chosen(song.videoId)) item { Row(Modifier.fillMaxWidth().tap { LyricsKept.keep(song.videoId!!, null); close() }.padding(vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) { Icon(Icons.AutoMirrored.Rounded.Undo, null, Modifier.padding(end = 12.dp), Look.accent); Words("Use the usual lyrics", 16) } }
        if (found.value == null) item { found.problem?.let { Problem("Other lyrics did not load: $it", found.again) } ?: Loading() }
        else if (found.value.isEmpty()) item { Words("LRCLIB has no lyrics for this title and artist.", 16, color = Look.dim, lines = 3) }
        items(found.value ?: emptyList()) { one ->
            Column(Modifier.fillMaxWidth().tap { LyricsKept.keep(song.videoId!!, one.lyrics); close() }.padding(vertical = 10.dp), Arrangement.spacedBy(3.dp)) {
                Words(one.title.ifEmpty { song.title }, 16)
                Words(listOf(if (one.lyrics.lines.isEmpty()) "Not timed" else "Timed", clock(one.length), one.album).filter { it.isNotEmpty() }.joinToString(" · "), 13, color = Look.dim)
                Words(one.lyrics.texts.filter { it.isNotBlank() }.take(2).joinToString(" / "), 13, color = Look.dim, lines = 2)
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
    suspend fun made() = Share.card(song, lines.subList(from, to + 1), song.title, song.artist, hue)
    Column(Modifier.fillMaxSize().background(Look.page).safeDrawingPadding(), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.fillMaxWidth().padding(horizontal = 4.dp)) {
            Words("Cancel", 16, modifier = Modifier.align(Alignment.CenterStart).tap { close() }.padding(12.dp)); Words("Share lyrics", 17, FontWeight.Bold, modifier = Modifier.align(Alignment.Center))
            Words("Share", 16, FontWeight.Bold, Look.accent, modifier = Modifier.align(Alignment.CenterEnd).tap { Share.picture(context, song.title) { made() } }.padding(12.dp))
        }
        var card by remember { mutableStateOf<android.graphics.Bitmap?>(null) }
        LaunchedEffect(from, to, hue) { card = made() }
        Box(Modifier.height(298.dp).padding(vertical = 8.dp), Alignment.Center) { card?.let { Image(it.asImageBitmap(), "Card preview: ${lines.subList(from, to + 1).joinToString(" ")}", Modifier.fillMaxHeight().clip(RoundedCornerShape(12.dp))) } }
        Words("Pick up to 5 lines in a row", 13, color = Look.dim, modifier = Modifier.padding(bottom = 6.dp))
        LazyColumn(state = rememberLazyListState((from - 2).coerceAtLeast(0)), contentPadding = PaddingValues(horizontal = 16.dp)) {
            itemsIndexed(lines) { at, line ->
                val on = at in from..to
                Row(Modifier.fillMaxWidth().tap {
                    when { on && from == to -> {}; at == from -> from++; at == to -> to--; at == from - 1 && to - from < 4 -> from--; at == to + 1 && to - from < 4 -> to++; else -> { from = at; to = at } }
                }.padding(vertical = 12.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Tick(on); Words(line, 16, color = if (on) Color.White else Look.dim, lines = 4) }
            }
        }
    }
}
