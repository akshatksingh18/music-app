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
import androidx.compose.material.icons.automirrored.outlined.HelpOutline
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
import androidx.compose.ui.semantics.*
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

/** Bars from a shared baseline, the tallest in the accent colour. */
@Composable
fun Bars(values: List<Int>, marks: List<String>, height: Dp, said: String, scale: Boolean = false, faded: Boolean = true) {
    val most = values.maxOrNull()?.coerceAtLeast(1) ?: 1
    Row(Modifier.semantics(mergeDescendants = true) { contentDescription = said }) {
        if (scale) Column(Modifier.height(height).padding(end = 6.dp), Arrangement.SpaceBetween, Alignment.End) { Words("$most", 11, color = Look.dim); if (most > 1) Words("${most / 2}", 11, color = Look.dim); Words("0", 11, color = Look.dim) }
        Column(Modifier.weight(1f)) {
            Row(Modifier.fillMaxWidth().height(height), Arrangement.spacedBy(if (values.size > 40) 1.dp else 2.dp), Alignment.Bottom) {
                for (value in values) Box(Modifier.weight(1f).fillMaxHeight((value.toFloat() / most).coerceAtLeast(0.01f)).background(if (value == most || !faded) Look.accent else Look.accent.copy(alpha = 0.45f), RoundedCornerShape(topStart = 2.dp, topEnd = 2.dp)))
            }
            Row(Modifier.fillMaxWidth().padding(top = 6.dp), Arrangement.SpaceBetween) { for (mark in marks) Words(mark, 11, color = Look.dim) }
        }
    }
}

@Composable
fun StatTile(value: String, label: String, modifier: Modifier) = Column(modifier.background(Look.surface, RoundedCornerShape(10.dp)).padding(14.dp), Arrangement.spacedBy(2.dp)) { Words(value, 28, FontWeight.Bold); Words(label, 13, color = Look.dim) }

@Composable
fun StatTiles(vararg all: Pair<String, String>) = Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
    for (pair in all.toList().chunked(2)) Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) { for ((value, label) in pair) StatTile(value, label, Modifier.weight(1f)) }
}

/** A line with its icon, in a stats panel. */
@Composable
fun Fact(icon: ImageVector, text: String, action: (() -> Unit)? = null) = Row((if (action == null) Modifier else Modifier.tap(label = "Plays it", action = action)).fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) { Icon(icon, null, Modifier.size(18.dp), Color.White); Words(text, 15, lines = 2, modifier = Modifier.padding(start = 8.dp)) }

/** A song with its place and how often it played. */
@Composable
fun CountRow(place: Int?, item: Item, count: Int, play: () -> Unit) = Row(verticalAlignment = Alignment.CenterVertically) {
    if (place != null) Words("$place", 15, color = Look.dim, modifier = Modifier.width(32.dp))
    Box(Modifier.weight(1f)) { ItemRow(item, action = play) }
    Words("$count×", 13, color = Look.dim)
}

@Composable
fun ShowAll(count: Int, action: () -> Unit) = Words("Show all $count", 15, color = Look.accent, modifier = Modifier.tap(action = action).padding(vertical = 10.dp))

@Composable
fun StatsPage() {
    val context = LocalContext.current
    var days by rememberSaveable { mutableIntStateOf(7) }
    val stats = remember(days, Store.history) { Listening.stats(Store.history, days) }
    val months = remember(Store.history, Store.months, Store.spotifyMonths) { Listening.months() }
    val period = "$days days"
    val some = stats.plays.isNotEmpty()
    fun quiz() {
        if (Listening.quiz(stats).isEmpty()) Notice.show("Play more songs for a quiz on the last $period") else Ui.sheet = { Quiz(days) }
    }
    Titled("Your stats", {
        Box(Modifier.alpha(if (some) 1f else 0.4f)) { IconTap(Icons.AutoMirrored.Outlined.HelpOutline, "Quiz") { if (some) quiz() } }
        if (some) IconTap(Icons.Rounded.Receipt, "Share receipt") { Share.text(context, Listening.receipt("Last $period", stats.songs, stats.plays.size, stats.minutes)) }
    }) {
        Scrolled {
            item { Box(Modifier.padding(vertical = 12.dp)) { Segments(listOf(7, 30, 90).map { "$it days" }, listOf(7, 30, 90).indexOf(days)) { days = listOf(7, 30, 90)[it] } } }
            item { Listening.week(Store.history)?.let { WeekCard(it) } }
            if (!some) item { Words("Nothing played in the last $period. Stats come from what you play in this app.", 16, color = Look.dim, lines = 3, modifier = Modifier.padding(vertical = 30.dp)) }
            else {
                item { StatTiles("${stats.minutes}" to "minutes", "${stats.plays.size}" to "plays", "${stats.streak}" to if (stats.streak == 1) "day streak" else "days streak", stats.plays.map { it.item.artist.trim() }.filter { it.isNotEmpty() }.distinct().size.let { "$it" to if (it == 1) "artist" else "artists" }) }
                item { Charts(stats) }
                item { Column { Header("Listening calendar"); Calendar() } }
                item(key = "songs$days") { TopSongs("Top songs", stats.songs, period, 10) }
                item(key = "artists$days") { TopArtists("Top artists", stats.artists, stats.share) }
                item(key = "new$days") { TopArtists("New to you", remember(days, Store.history) { Listening.newArtists(Store.history, days) }.take(25)) }
                item(key = "newsongs$days") { TopSongs("New songs", remember(days, Store.history) { Listening.newSongs(Store.history, days) }.take(50), period, 5) }
                if (stats.albums.isNotEmpty()) item { Column { Header("Top albums"); Side(stats.albums) { (song, count) -> AlbumCard(song, count) } } }
                if (stats.sources.isNotEmpty()) {
                    item { Header("Played from most") }
                    items(stats.sources) { (name, count) ->
                        val list = Store.playlists.firstOrNull { it.name == name }
                        Row((if (list == null) Modifier else Modifier.tap { Player.play(Store.playable(list.items), 0, list.name, list.asItem) }).fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                            Icon(if (list == null) Icons.AutoMirrored.Rounded.QueueMusic else Icons.Rounded.PlayCircleOutline, null, Modifier.size(20.dp), Color.White); Words(name, 15, modifier = Modifier.weight(1f).padding(horizontal = 8.dp)); Words("$count plays", 15, color = Look.dim)
                        }
                    }
                }
                item(key = "skips$days") { Skips(days) }
            }
            item { YearPart(months) }
            item { Milestones(months) }
            if (months.size > 1 || Store.months.isNotEmpty()) { item { Header("Months") }; items(months, key = { it.month }) { MonthRow(it, months) } }
        }
    }
}

@Composable
private fun WeekCard(week: Listening.Week) = Column(Modifier.padding(bottom = 14.dp).fillMaxWidth().background(Look.surface, RoundedCornerShape(12.dp)).padding(16.dp), Arrangement.spacedBy(8.dp)) {
    Words("Your week", 17, FontWeight.Bold)
    Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Words("${week.minutes}", 34, FontWeight.Bold)
        @Composable fun Small(text: String, size: Int, color: Color = Look.dim, weight: FontWeight = FontWeight.Normal) = Words(text, size, weight, color, modifier = Modifier.padding(bottom = 6.dp))
        Small("minutes", 16)
        week.change?.let { Small(Listening.arrow(it), 13, if (it >= 0) Look.accent else Look.dim, FontWeight.Bold); Small("vs last week", 13) }
    }
    week.song?.let { (song, count) -> Fact(Icons.Rounded.MusicNote, "Top song: ${song.title} ($count×)") }
    week.artist?.let { Fact(Icons.Rounded.PersonOutline, "Top artist: $it") }
    if (week.newArtists.isNotEmpty()) Fact(Icons.Rounded.AutoAwesome, "New to you: " + week.newArtists.take(3).joinToString(", ") + if (week.newArtists.size > 3) " and ${week.newArtists.size - 3} more" else "")
    if (week.newSongs > 0) Fact(Icons.Rounded.AutoAwesome, "${songs(week.newSongs)} new to you")
    if (week.streak > 1) Fact(Icons.Rounded.LocalFireDepartment, "${week.streak}-day listening streak")
}

@Composable
private fun Charts(stats: Listening.Stats) = Column {
    val format = DateTimeFormatter.ofPattern(if (stats.days == 7) "EEE" else "d MMM")
    Header("Minutes per day")
    Bars(stats.bars.map { it.second }, if (stats.days == 7) stats.bars.map { it.first.format(format) } else listOf(0, stats.bars.size / 2, stats.bars.lastIndex).map { stats.bars[it].first.format(format) }, 140.dp, "Minutes per day, ${stats.minutes} in all", scale = true, faded = false)
    val hour = stats.hours.indices.maxBy { stats.hours[it] }
    val weekday = java.time.DayOfWeek.of(stats.weekdays.indices.maxBy { stats.weekdays[it] } + 1).getDisplayName(java.time.format.TextStyle.FULL, java.util.Locale.getDefault())
    val said = "You listen most around ${java.time.LocalTime.of(hour, 0).format(DateTimeFormatter.ofPattern("h:mm a"))}" + (if (stats.days >= 14) ", most on ${weekday}s" else "") + "."
    Header("Your listening clock")
    Bars(stats.hours.toList(), listOf("12a", "6a", "12p", "6p", "11p"), 92.dp, said)
    Words(said, 13, color = Look.dim, lines = 2, modifier = Modifier.padding(top = 8.dp))
}

/** Play, shuffle and keep a list of songs, from the word Play beside its heading. */
private fun playMenu(name: String, items: List<Item>, play: String, shuffle: String, keep: String) {
    if (items.isEmpty()) return
    Ui.sheet = {
        SheetTitle(name)
        OptionRow(play, Icons.Rounded.PlayArrow) { Player.play(items, 0, name) }
        OptionRow(shuffle, Icons.Rounded.Shuffle) { Player.shuffle(items, name) }
        SaveAsPlaylist(keep, items)
    }
}

@Composable
private fun TopSongs(title: String, all: List<Pair<Item, Int>>, period: String, few: Int) {
    if (all.isEmpty()) return
    var whole by rememberSaveable { mutableStateOf(false) }
    val items = Store.playable(all.map { it.first }); val name = "$title, $period"
    val month = LocalDate.now().format(DateTimeFormatter.ofPattern("MMM yyyy"))
    val shown = if (whole) all else all.take(few)
    Column {
        Header(title, "Play") { if (title == "Top songs") playMenu(name, items, "Play top ${items.size}", "Shuffle top ${items.size}", "$title, $month") else playMenu(name, items, "Play all ${items.size}", "Shuffle them", "$title, $month") }
        shown.forEachIndexed { at, (song, count) -> CountRow(at + 1, song, count) { Player.play(shown.map { it.first }, at, name) } }
        if (!whole && all.size > few) ShowAll(all.size) { whole = true }
    }
}

@Composable
private fun TopArtists(title: String, all: List<Pair<String, List<Play>>>, share: Int? = null) {
    if (all.isEmpty()) return
    var whole by rememberSaveable { mutableStateOf(false) }
    Column {
        Header(title)
        if (share != null) Words("${all[0].first} is $share% of your plays.", 13, color = Look.dim, lines = 2, modifier = Modifier.padding(bottom = 6.dp))
        (if (whole) all else all.take(5)).forEachIndexed { at, (name, plays) -> ArtistPlaysRow(at + 1, name, plays) }
        if (!whole && all.size > 5) ShowAll(all.size) { whole = true }
    }
}

@Composable
private fun ArtistPlaysRow(place: Int, name: String, plays: List<Play>) {
    val song = plays.firstOrNull { it.item.artistId != null }?.item ?: plays.first().item
    fun hold() { Ui.sheet = { OptionHead(Item(Kind.artist, name, thumbnail = song.thumbnail)); TopSongRows(name, song.artistId) } }
    Row(Modifier.fillMaxWidth().tap(hold = { hold() }) { Ui.openArtist(song.copy(artist = name)) }.padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Words("$place", 15, color = Look.dim, modifier = Modifier.width(32.dp)); Cover(song.thumbnail, 44.dp, round = true)
        Words(name, 16, modifier = Modifier.weight(1f).padding(horizontal = 12.dp)); Words(Listening.plays(plays.size), 13, color = Look.dim)
    }
}

@Composable
private fun AlbumCard(song: Item, count: Int) = Column(Modifier.width(120.dp).tap {
    if (song.albumId != null) Ui.open(Route.List(Item(Kind.album, song.album, artist = song.artist, browseId = song.albumId)))
    else Player.play(Store.playable(Store.history.map { it.item }.filter { it.album == song.album && it.videoId != null }.distinctBy { it.videoId }), 0, song.album)
}, Arrangement.spacedBy(4.dp)) { Cover(song.thumbnail, 120.dp, 6.dp); Words(song.album, 12, FontWeight.Bold); Words("${song.artist} · $count plays", 11, color = Look.dim) }

@Composable
private fun Skips(days: Int) {
    val skipped = remember(days, Store.skips) { Rules.mostSkipped(Store.skips, days) }
    if (skipped.isEmpty()) return
    var whole by rememberSaveable { mutableStateOf(false) }
    Column {
        Header("Songs you skip")
        Listening.skipRate(Store.skips, Store.history, days)?.let { Words("You skipped $it% of songs in the last $days days.", 13, color = Look.dim, modifier = Modifier.padding(bottom = 4.dp)) }
        for ((song, count) in skipped.take(if (whole) 25 else 5)) CountRow(null, song, count) { Player.play(song) }
        if (!whole && skipped.size > 5) ShowAll(skipped.size) { whole = true }
        Words("Long press a song to snooze it, never play it or stop it being suggested.", 13, color = Look.dim, lines = 2, modifier = Modifier.padding(top = 4.dp))
    }
}

/** Thirteen weeks, darker to brighter by minutes; a day shows what played on it. */
@Composable
private fun Calendar() {
    val weeks = remember(Store.history) { Listening.calendar(Store.history) }
    val each = remember(Store.history) { Store.history.groupBy { Listening.day(it.at) } }
    val most = weeks.flatten().maxOf { it.second }
    var picked by remember { mutableStateOf<LocalDate?>(null) }
    fun summary(day: LocalDate, minutes: Int): String { val plays = each[day]?.size ?: 0; return "${day.format(DateTimeFormatter.ofPattern("EEE d MMM"))} · $minutes min · ${Listening.plays(plays)}" }
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            for (week in weeks) Column(Modifier.weight(1f), Arrangement.spacedBy(4.dp)) {
                Box(Modifier.height(14.dp)) { week.firstOrNull { it.first.dayOfMonth == 1 }?.let { Text(it.first.format(DateTimeFormatter.ofPattern("MMM")), Modifier.wrapContentWidth(Alignment.Start, unbounded = true), Look.dim, 11.sp, maxLines = 1, lineHeight = 13.sp) } }
                for ((day, minutes) in week) {
                    val played = day in each
                    val level = if (!played) 0 else if (most <= 0) 1 else kotlin.math.ceil(minutes * 4f / most).toInt().coerceIn(1, 4)
                    Box(Modifier.fillMaxWidth().aspectRatio(1f).clip(RoundedCornerShape(4.dp)).background(if (level == 0) Look.raised else Look.accent.copy(alpha = listOf(0f, 0.3f, 0.5f, 0.75f, 1f)[level])).then(if (picked == day) Modifier.border(2.dp, Color.White, RoundedCornerShape(4.dp)) else Modifier)
                        .then(if (!played) Modifier else Modifier.semantics { contentDescription = summary(day, minutes) }.clickable { picked = if (picked == day) null else day }))
                }
            }
        }
        val shown = weeks.flatten().firstOrNull { it.first == picked }
        if (shown == null) weeks.flatten().count { it.first in each }.let { Words("Music on $it ${if (it == 1) "day" else "days"} of the last 13 weeks. Tap a day for its songs.", 13, color = Look.dim, lines = 2) }
        else Row(Modifier.heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) {
            val played = Store.playable((each[shown.first] ?: emptyList()).reversed().map { it.item }.filter { it.videoId != null }.distinctBy { it.videoId })
            val name = "Played on ${shown.first.format(DateTimeFormatter.ofPattern("d MMM"))}"
            Words(summary(shown.first, shown.second), 15, FontWeight.Bold, modifier = Modifier.weight(1f))
            Words("Play", 15, FontWeight.Bold, Look.accent, modifier = Modifier.tap { playMenu(name, played, "Play ${songs(played.size)}", "Shuffle them", name) }.padding(vertical = 10.dp))
        }
    }
}

@Composable
private fun Milestones(months: List<Month>) {
    val all = remember(months) { Listening.milestones(months) }
    if (all.isEmpty()) return
    var whole by rememberSaveable { mutableStateOf(false) }
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Header("Milestones")
        for (one in if (whole) all else all.take(6)) Row((if (one.song?.videoId == null) Modifier else Modifier.tap(label = "Plays it") { Player.play(one.song, "Milestones") }).fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Icon(when (one.kind) { "artist" -> Icons.Rounded.Mic; "song" -> Icons.Rounded.MusicNote; else -> Icons.Rounded.Schedule }, null, tint = Look.accent)
            Column(Modifier.padding(start = 12.dp)) { Words(one.title, 15); Words(named(one.month), 12, color = Look.dim) }
        }
        if (all.size > 6) Words(if (whole) "Show fewer" else "Show all ${all.size}", 15, color = Look.accent, modifier = Modifier.tap { whole = !whole }.padding(vertical = 4.dp))
    }
}

@Composable
private fun MonthRow(month: Month, months: List<Month>) {
    val context = LocalContext.current
    val items = Store.playable(month.songs.map { it.first }.filter { it.videoId != null }); val name = named(month.month)
    fun open() {
        if (items.isEmpty()) return
        Ui.sheet = {
            SheetTitle(name)
            OptionRow("Play its top ${items.size}", Icons.Rounded.PlayArrow) { Player.play(items, 0, "Top songs, $name") }
            SaveAsPlaylist("Top songs, $name", items)
            month.first?.item?.takeIf { it.videoId != null }?.let { first -> OptionRow("Play its first song", Icons.Rounded.LooksOne) { Player.play(first, "First song, $name") } }
            OptionRow("Share receipt", Icons.Rounded.Receipt) { Share.text(context, Listening.receipt(name, month.songs, month.plays, month.minutes)) }
        }
    }
    Column(Modifier.fillMaxWidth().tap { open() }.padding(vertical = 8.dp), Arrangement.spacedBy(2.dp)) {
        Words(name, 17, FontWeight.Bold)
        Words("${month.plays} plays · ${Listening.grouped(month.minutes)} min" + (Listening.change(month, months)?.let { " (${Listening.arrow(it)})" } ?: "") + (month.artists.firstOrNull()?.let { " · ${it.first}" } ?: "") + (month.topShare?.let { " ($it%)" } ?: ""), 15, color = Look.dim, lines = 2)
        month.songs.firstOrNull()?.let { (song, count) -> Words("Top song: ${song.title} ($count×)", 12, color = Look.dim) }
        month.first?.let { Words("First song: ${it.item.title}", 12, color = Look.dim) }
        month.busiest?.let { (day, minutes) -> Words("Busiest day: ${month.date.withDayOfMonth(day).format(DateTimeFormatter.ofPattern("MMM d"))} · $minutes min", 12, color = Look.dim) }
    }
}

/** Questions on the days chosen in Your stats. */
@Composable
private fun Quiz(days: Int) {
    val context = LocalContext.current
    var turn by remember { mutableIntStateOf(0) }
    val questions = remember(turn) { Listening.quiz(Listening.stats(Store.history, days)) }
    var at by remember(turn) { mutableIntStateOf(0) }
    var score by remember(turn) { mutableIntStateOf(0) }
    var picked by remember(turn, at) { mutableStateOf<String?>(null) }
    Box(Modifier.fillMaxWidth()) { Words("Listening quiz", 17, FontWeight.Bold, modifier = Modifier.align(Alignment.Center)); Words("Done", 16, FontWeight.Bold, Look.accent, modifier = Modifier.align(Alignment.CenterEnd).tap { Ui.sheet = null }.padding(horizontal = 16.dp, vertical = 8.dp)) }
    Column(Modifier.padding(20.dp), Arrangement.spacedBy(12.dp)) {
        val question = questions.getOrNull(at)
        if (question == null) {
            Words("$score of ${questions.size}", 34, FontWeight.Bold)
            Words(if (score == questions.size) "You know your listening." else "From the last $days days of plays on this phone.", 16, color = Look.dim, lines = 2)
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) { Soft("Share score") { Share.text(context, "I got $score of ${questions.size} on my listening quiz for the last $days days.") }; Solid("Play again") { turn++ } }
        } else {
            Words("Question ${at + 1} of ${questions.size}", 12, color = Look.dim)
            Words(question.prompt, 20, FontWeight.Bold, lines = 4)
            for (choice in question.choices) Row(Modifier.fillMaxWidth().background(Color(0x14FFFFFF), RoundedCornerShape(10.dp)).tap { if (picked == null) { picked = choice; if (choice == question.answer) score++ } }.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
                Words(choice, 16, lines = 3, modifier = Modifier.weight(1f))
                if (picked != null && choice == question.answer) Icon(Icons.Rounded.CheckCircle, if (picked == choice) "Right" else "The answer", tint = Look.accent)
                else if (picked == choice) Icon(Icons.Rounded.Cancel, "Wrong", tint = Look.warn)
            }
            if (picked != null) { Words(question.fact, 16, color = Look.dim, lines = 4); Solid(if (at < questions.lastIndex) "Next" else "See score") { at++ } }
        }
    }
}
