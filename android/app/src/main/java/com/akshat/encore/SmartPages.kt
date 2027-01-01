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

@Composable
fun SmartPage(id: String) {
    val smart = Store.smart.firstOrNull { it.id == id } ?: return Titled("Smart playlist") { Nothing(Icons.Rounded.AutoAwesome, "Smart playlist", "This smart playlist was deleted.") }
    val songs = remember(smart, Store.liked, Store.playlists, Store.history, Store.skips, Downloads.saved) { Mine.songs(smart) }
    val source = smart.asItem
    val tools = rememberTools(source.listKey)
    fun options() {
        Ui.sheet = {
            OptionHead(source.copy(thumbnail = songs.firstOrNull()?.thumbnail))
            OptionRow("Edit rules", Icons.Rounded.Tune) { Ui.open(Route.More("Rules", id)) }
            OptionRow("Duplicate", Icons.Rounded.ContentCopy) { val copy = smart.copy(id = newId(), name = "${smart.name} copy"); Store.put(copy); Ui.open(Route.Smart(copy.id)) }
            SaveAsPlaylist(smart.name, songs)
            OptionRow("Delete smart playlist", Icons.Rounded.DeleteOutline) { Ui.asking = Ui.Asking("Delete ${smart.name}?", "Its songs stay where they are.", "Delete") { goBack(); Store.deleteSmart(id) } }
            ListPlayRows(source, songs)
        }
    }
    ListPage(
        source, smart.name, tools, songs, Hues.paint(hueOf(songs.firstOrNull()?.artwork(200), smart.name)),
        play = if (songs.isEmpty()) null else ({ Player.play(Store.playable(songs), 0, smart.name, source) }), shuffle = { Player.shuffle(songs, smart.name, source) },
        cover = { ListCover(Playlist(id, smart.name, songs), 238.dp) },
        lines = { Words(smart.summary, 13, color = Look.dim, lines = 4); if (songs.isNotEmpty()) Words(Rules.length(songs), 13, color = Look.dim) },
        left = { PeekCover(songs.firstOrNull()?.thumbnail); DownloadTap(songs, source); IconTap(Icons.Rounded.MoreHoriz, "More", Look.dim) { options() } },
        row = { at, song -> ToolSong(tools, song) { Player.play(songs, at, smart.name, source) } },
    ) { if (songs.isEmpty()) item { Words("No songs match these rules yet.", 16, color = Look.dim, modifier = Modifier.padding(vertical = 20.dp)) } }
}

/** The rules of a new or changed smart playlist, and how many songs match them now. */
@Composable
fun RulesPage(id: String) {
    var smart by remember { mutableStateOf(Store.smart.firstOrNull { it.id == id } ?: Smart()) }
    val songs = remember(smart) { Mine.songs(smart) }
    @Composable fun <T> Pick(title: String, now: T, all: List<Pair<String, T>>, put: (T) -> Unit) = ValueRow(title, all.firstOrNull { it.second == now }?.first ?: "$now") { Ui.choose(title, all.map { (name, value) -> Ui.Choice(name, on = value == now) { put(value) } }) }
    @Composable fun Type(hint: String, now: String, put: (String) -> Unit) = Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp)) {
        if (now.isEmpty()) Words(hint, 16, color = Look.dim)
        BasicTextField(now, put, Modifier.fillMaxWidth().semantics { contentDescription = hint }, singleLine = true, textStyle = TextStyle(Color.White, 16.sp), cursorBrush = SolidColor(Look.accent))
    }
    fun days(none: String) = listOf(none to null) + listOf(7, 14, 30, 60, 90).map { "$it days" to (it as Int?) }
    fun lengths(all: List<Int>) = listOf("Any length" to null) + all.map { "$it min" to (it as Int?) }
    Column(Modifier.fillMaxSize().statusBarsPadding()) {
        Box(Modifier.fillMaxWidth().height(48.dp)) {
            Words("Cancel", 16, color = Look.accent, modifier = Modifier.align(Alignment.CenterStart).tap { goBack() }.padding(16.dp, 10.dp))
            Words(if (id.isEmpty()) "New smart playlist" else "Edit rules", 17, FontWeight.Bold, modifier = Modifier.align(Alignment.Center))
            Words("Save", 16, FontWeight.Bold, Look.accent, modifier = Modifier.align(Alignment.CenterEnd).tap { val one = smart.copy(name = smart.name.trim().ifEmpty { "Smart playlist" }); Store.put(one); goBack(); if (id.isEmpty()) Ui.open(Route.Smart(one.id)) }.padding(16.dp, 10.dp))
        }
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = dockSpace).imePadding()) {
            Panel { Type("Name", smart.name) { smart = smart.copy(name = it) } }
            Panel {
                Pick("Songs from", smart.source, Smart.sources.map { it to it }) { smart = smart.copy(source = it) }
                Type("By artist (any if empty)", smart.artist) { smart = smart.copy(artist = it) }
                Type("Title contains (any if empty)", smart.titleContains) { smart = smart.copy(titleContains = it) }
                SwitchRow("Downloaded only", on = smart.downloadedOnly) { smart = smart.copy(downloadedOnly = it) }
            }
            Panel(note = "Plays count from the 90 days of history kept on the phone.") {
                Pick("Played in the last", smart.playedWithinDays, days("Any time")) { smart = smart.copy(playedWithinDays = it) }
                Pick("Not played in the last", smart.notPlayedForDays, days("Off")) { smart = smart.copy(notPlayedForDays = it) }
                Row(Modifier.fillMaxWidth().padding(start = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                    Words(if (smart.minimumPlays == 0) "Any number of plays" else "At least ${Listening.plays(smart.minimumPlays)}", 16, modifier = Modifier.weight(1f))
                    IconTap(Icons.Rounded.Remove, "Fewer plays") { smart = smart.copy(minimumPlays = (smart.minimumPlays - 1).coerceAtLeast(0)) }; IconTap(Icons.Rounded.Add, "More plays") { smart = smart.copy(minimumPlays = (smart.minimumPlays + 1).coerceAtMost(50)) }
                }
            }
            Panel(note = "Skipped often is three times or more in 90 days. With a length chosen, songs of unknown length are left out.") {
                Pick("At least this long", smart.minimumMinutes, lengths(listOf(3, 5, 10, 20))) { smart = smart.copy(minimumMinutes = it) }
                Pick("Shorter than", smart.maximumMinutes, lengths(listOf(2, 3, 4, 5, 10))) { smart = smart.copy(maximumMinutes = it) }
                SwitchRow("Leave out songs I skip often", on = smart.leavesOutSkipped) { smart = smart.copy(leavesOutSkipped = it) }
            }
            Panel(note = "Matches now: ${songs(songs.size)}") {
                Pick("Order", smart.order, Smart.orders.map { it to it }) { smart = smart.copy(order = it) }
                Pick("Limit", smart.limit, listOf(25, 50, 100).map { songs(it) to (it as Int?) } + ("No limit" to null)) { smart = smart.copy(limit = it) }
            }
        }
    }
}

@Composable
fun InsightsPage(list: String) = Titled("Insights") {
    val songs = remember(list) { (Mine.songs(list) ?: emptyList()).filter { it.videoId != null }.distinctBy { it.videoId } }
    val ids = songs.map { it.videoId }.toSet()
    val plays = remember(list, Store.history) { Store.history.filter { it.item.videoId in ids && it.at >= Mixes.ago(90) } }
    val older = (Store.months + Store.spotifyMonths).flatMap { month -> month.songs.map { it.first.videoId } }.toSet()
    val top = Mixes.counted(plays); val never = songs.filter { song -> song.videoId !in older && plays.none { it.item.videoId == song.videoId } }
    val artists = songs.filter { Rules.mainArtist(it).isNotEmpty() }.groupBy { Item.plain(Rules.mainArtist(it)) }.values.sortedByDescending { it.size }
    val name = Mine.name(list)
    fun few(count: Int, one: String) = "$count" to if (count == 1) one else "${one}s"
    Scrolled {
        item {
            Column(Modifier.padding(bottom = 4.dp), Arrangement.spacedBy(8.dp)) {
                Words(name, 22, FontWeight.Bold, lines = 2); Words("Last 90 days, wherever its songs were played from.", 13, color = Look.dim, lines = 2)
                StatTiles(few(plays.size, "play"), few(Listening.minutes(plays), "minute"), few(artists.size, "artist"), "${never.size}" to "never played")
                plays.firstOrNull()?.let { val days = ChronoUnit.DAYS.between(Listening.day(it.at), LocalDate.now()); Words("Last played " + (if (days < 1) "today" else if (days == 1L) "yesterday" else "$days days ago") + ".", 13, color = Look.dim) }
            }
        }
        if (top.isNotEmpty()) item {
            var whole by rememberSaveable { mutableStateOf(false) }
            val played = top.map { it.first }
            Column { Header("Most played", "Play") { Player.play(Store.playable(played), 0, "$name: most played") }; top.take(if (whole) 50 else 5).forEachIndexed { at, (song, count) -> CountRow(null, song, count) { Player.play(played, at, "$name: most played") } }; if (!whole && top.size > 5) ShowAll(top.size) { whole = true } }
        }
        if (artists.isNotEmpty()) { item { Header("Artists") }; items(artists.take(6)) { some ->
            Column(Modifier.padding(vertical = 8.dp), Arrangement.spacedBy(6.dp)) { Row { Words(Rules.mainArtist(some[0]), 15, modifier = Modifier.weight(1f)); Words(songs(some.size), 13, color = Look.dim) }; DoneBar(some.size.toFloat() / songs.size) }
        } }
        if (never.isNotEmpty()) item {
            var whole by rememberSaveable { mutableStateOf(false) }
            Column { Header("Never played", "Play") { Player.play(Store.playable(never), 0, "$name: never played") }; never.take(if (whole) 200 else 5).forEachIndexed { at, song -> ItemRow(song) { Player.play(never, at, "$name: never played") } }; if (!whole && never.size > 5) ShowAll(never.size) { whole = true } }
        }
    }
}

@Composable
fun ArtistRadioPage() {
    var picked by remember { mutableStateOf(listOf<String>()) }
    var find by remember { mutableStateOf("") }
    var making by remember { mutableStateOf(false) }
    val songs = remember(Store.liked, Store.playlists, Store.history) { Store.playable((Store.liked + Store.playlists.flatMap { it.items } + Store.history.map { it.item }).filter { it.videoId != null }.distinctBy { it.videoId }) }
    val artists = remember(songs) { songs.filter { Rules.mainArtist(it).isNotEmpty() }.groupBy { Item.plain(Rules.mainArtist(it)) }.values.sortedByDescending { it.size } }
    val shown = artists.filter { find.isBlank() || Item.plain(Rules.mainArtist(it[0])).contains(Item.plain(find.trim())) }
    fun start() {
        if (picked.isEmpty() || making) return
        making = true
        val seeds = picked.map { name -> songs.filter { Rules.mainArtist(it) == name }.shuffled() }
        Encore.scope.launch { val list = Suggest.from(Rules.pick(seeds, emptySet(), 4), emptySet(), 50); making = false; if (list.isEmpty()) Notice.show("The radio did not load") else { Player.play(list, 0, "Radio: ${picked.joinToString(", ")}"); goBack() } }
    }
    Titled("Radio from artists") {
        FindField("Find an artist", find) { find = it }
        LazyColumn(Modifier.weight(1f), contentPadding = PaddingValues(horizontal = 16.dp)) {
            if (shown.isEmpty()) item { Words(if (artists.isEmpty()) "Like or play some songs first; their artists show here." else "No artists match.", 16, color = Look.dim, lines = 2, modifier = Modifier.padding(vertical = 30.dp)) }
            items(shown) { some ->
                val name = Rules.mainArtist(some[0]); val on = name in picked; val full = !on && picked.size == 4
                Row(Modifier.fillMaxWidth().alpha(if (full) 0.4f else 1f).tap { if (on) picked = picked - name else if (!full) picked = picked + name }.semantics { selected = on }.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Cover(Store.followed.firstOrNull { it.title == name }?.thumbnail ?: some[0].thumbnail, 48.dp, round = true)
                    Words(name, 16, modifier = Modifier.weight(1f).padding(horizontal = 12.dp)); Tick(on)
                }
            }
        }
        Box(Modifier.padding(start = 16.dp, end = 16.dp, top = 10.dp, bottom = dockSpace).fillMaxWidth().height(48.dp).alpha(if (picked.isEmpty()) 0.4f else 1f).clip(CircleShape).background(Look.accent).clickable { start() }, Alignment.Center) { Words(if (making) "Making the radio…" else if (picked.isEmpty()) "Pick up to four artists" else "Start radio", 16, FontWeight.Bold, Color.Black) }
    }
}
