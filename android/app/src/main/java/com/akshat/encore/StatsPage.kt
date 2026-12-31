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

private val monthName = DateTimeFormatter.ofPattern("MMMM yyyy")
private fun named(month: String) = LocalDate.parse("$month-01").format(monthName)
private fun change(now: Int, before: Int) = if (before == 0) null else ((now - before) * 100 / before).let { if (it >= 0) "up $it%" else "down ${-it}%" }

@Composable
private fun Numbers(vararg all: Pair<String, String>) = Row(Modifier.padding(top = 12.dp).fillMaxWidth().clip(RoundedCornerShape(8.dp)).background(Hues.tile(168.0)).padding(16.dp)) {
    for ((number, name) in all) Column(Modifier.weight(1f)) { Words(number, 24, FontWeight.Bold); Words(name, 13, color = Look.onTile) }
}

@Composable
fun ArtistCircle(name: String, plays: List<Play>) {
    val item = plays.firstOrNull { it.item.artistId != null }?.item ?: plays.first().item
    val songs = Mixes.counted(plays).map { it.first }
    Column(Modifier.width(110.dp).tap(hold = { Player.play(songs, 0, "Your top $name") }) { Ui.openArtist(item.copy(artist = name)) }, horizontalAlignment = Alignment.CenterHorizontally) {
        Cover(Store.followed.firstOrNull { it.title == name }?.thumbnail ?: plays.first().item.thumbnail, 110.dp, round = true)
        Words(name, 13, FontWeight.Bold, modifier = Modifier.padding(top = 8.dp)); Words(Listening.plays(plays.size), 12, color = Look.dim)
    }
}

/** Bars from a shared baseline, the tallest in the accent colour. */
@Composable
private fun Bars(values: List<Int>, marks: List<String>, height: Dp = 96.dp, said: String) {
    val most = values.maxOrNull()?.coerceAtLeast(1) ?: 1
    Column(Modifier.semantics { contentDescription = said }) {
        Row(Modifier.fillMaxWidth().height(height), Arrangement.spacedBy(if (values.size > 40) 1.dp else 2.dp), Alignment.Bottom) {
            for (value in values) Box(Modifier.weight(1f).fillMaxHeight((value.toFloat() / most).coerceAtLeast(0.02f)).background(if (value == most) Look.accent else Look.accent.copy(alpha = 0.45f), RoundedCornerShape(topStart = 3.dp, topEnd = 3.dp)))
        }
        Row(Modifier.fillMaxWidth().padding(top = 6.dp), Arrangement.SpaceBetween) { for (mark in marks) Words(mark, 11, color = Look.dim) }
    }
}

@Composable
fun StatsPage() {
    val context = LocalContext.current
    var days by rememberSaveable { mutableIntStateOf(30) }
    val stats = remember(days, Store.history) { Listening.stats(Store.history, days) }
    val months = remember(Store.history, Store.months, Store.spotifyMonths) { Listening.months() }
    val top = stats.songs.map { it.first }
    Titled("Your stats", {
        if (stats.plays.isNotEmpty()) IconTap(Icons.Rounded.MoreHoriz, "More") {
            Ui.choose("Last $days days", listOf(
                Ui.Choice("Quiz", Icons.Rounded.Quiz) { Ui.open(Route.More("Quiz", "$days")) },
                Ui.Choice("Share receipt", Icons.Rounded.Receipt) { Share.text(context, Listening.receipt("Last $days days", stats.songs, stats.plays.size, stats.minutes)) },
                Ui.Choice("Share a card", Icons.Rounded.Image) { Share.picture(context, "My $days days") { Share.card(top.first(), stats.songs.take(5).mapIndexed { at, (song, _) -> "${at + 1}. ${song.title}" }, "My last $days days", "${Listening.grouped(stats.minutes)} minutes", 168.0) } },
                Ui.Choice("Save the top songs as a playlist", Icons.Rounded.Save) { Ui.open(Route.Phone(Store.create("Top songs, $days days", top).id)) },
            ))
        }
    }) {
        Row(Modifier.padding(horizontal = 16.dp, vertical = 4.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) { for (span in listOf(7, 30, 90)) Pill("$span days", days == span) { days = span } }
        Scrolled {
            item { Numbers(Listening.grouped(stats.minutes) to "minutes", Listening.grouped(stats.plays.size) to "plays", "${stats.plays.map { Item.plain(Rules.mainArtist(it.item)) }.distinct().size}" to "artists", "${stats.streak}" to if (stats.streak == 1) "day in a row" else "days in a row") }
            if (stats.plays.isEmpty() && months.isEmpty()) { item { Empty("Play some music and your top songs, artists and more show here.") }; return@Scrolled }
            if (stats.plays.isNotEmpty()) {
                item {
                    val format = DateTimeFormatter.ofPattern("d MMM")
                    val best = stats.bars.maxBy { it.second }
                    Column { Header("Minutes a day"); Bars(stats.bars.map { it.second }, listOf(stats.bars.first().first.format(format), "Most: ${best.second} on ${best.first.format(format)}", "Today"), said = "Minutes a day, most ${best.second} on ${best.first.format(format)}") }
                }
                if (stats.artists.isNotEmpty()) item {
                    Column {
                        Header("Top artists"); Side(stats.artists) { (name, plays) -> ArtistCircle(name, plays) }
                        stats.share?.let { Words("${stats.artists[0].first} is $it% of your plays.", 13, color = Look.dim, lines = 2, modifier = Modifier.padding(top = 10.dp)) }
                    }
                }
                counted("Top songs", stats.songs, "Your top songs")
                item {
                    val hour = stats.hours.indices.maxBy { stats.hours[it] }; val time = DateTimeFormatter.ofPattern("h a")
                    val weekday = java.time.DayOfWeek.of(stats.weekdays.indices.maxBy { stats.weekdays[it] } + 1).getDisplayName(java.time.format.TextStyle.FULL, java.util.Locale.getDefault())
                    val said = "You listen most around ${java.time.LocalTime.of(hour, 0).format(time)}" + if (days >= 30) ", and on ${weekday}s." else "."
                    Column { Header("Listening clock"); Bars(stats.hours.toList(), listOf("12 AM", "6 AM", "12 PM", "6 PM", "11 PM"), 72.dp, said); Words(said, 13, color = Look.dim, lines = 2, modifier = Modifier.padding(top = 8.dp)) }
                }
                item { Column { Header("Calendar"); Calendar() } }
                if (stats.albums.isNotEmpty()) item {
                    Column { Header("Top albums"); Side(stats.albums) { (song, count) -> Column(Modifier.width(120.dp).tap { song.albumId?.let { Ui.open(Route.List(Item(Kind.album, song.album, artist = song.artist, browseId = it))) } }) { Cover(song.thumbnail, 120.dp); Words(song.album, 13, FontWeight.Bold, modifier = Modifier.padding(top = 8.dp)); Words(Listening.plays(count), 12, color = Look.dim) } } }
                }
                if (stats.sources.isNotEmpty()) {
                    item { Header("Played from") }
                    items(stats.sources) { (name, count) ->
                        val list = Store.playlists.firstOrNull { it.name == name }?.asItem ?: Store.likedList.takeIf { name == "Liked songs" }
                        Row(Modifier.fillMaxWidth().tap { list?.let { Player.play(it) } }.padding(vertical = 10.dp)) { Words(name, 15, modifier = Modifier.weight(1f)); Words(Listening.plays(count), 13, color = Look.dim) }
                    }
                }
                val artists = Listening.newArtists(Store.history, days)
                if (artists.isNotEmpty()) item { Column { Header("New artists"); Side(artists.take(25)) { (name, plays) -> ArtistCircle(name, plays) } } }
                counted("New songs", Listening.newSongs(Store.history, days), "New songs", 5)
                val skipped = Rules.mostSkipped(Store.skips, days)
                if (skipped.isNotEmpty()) {
                    item { Column { Header("Songs you skip"); val all = Store.skips.count { it.at >= Mixes.ago(days.toLong()) }; Words("You skip ${all * 100 / (all + stats.plays.size)}% of songs that start.", 13, color = Look.dim) } }
                    items(skipped.take(10)) { (song, count) -> ItemRow(song, trailing = { Words("$count×", 13, color = Look.dim) }) { Player.play(song) } }
                }
            }
            if (months.isNotEmpty()) {
                item { Column { Header("Years"); for (year in months.map { it.month.take(4) }.distinct()) Go(if (year == "${LocalDate.now().year}") "Your year" else year, "${Listening.grouped(Listening.sum(months.filter { it.month.startsWith(year) }).minutes)} minutes") { Ui.open(Route.More("Year", year)) }; Go("All time", "Since ${named(months.last().month)}") { Ui.open(Route.More("Year", "all")) } } }
                item { Header("Months") }
                items(months) { month -> Go(named(month.month), listOfNotNull("${Listening.grouped(month.minutes)} minutes", month.artists.firstOrNull()?.first).joinToString(" • ")) { Ui.open(Route.More("Month", month.month)) } }
                val milestones = Listening.milestones(months)
                if (milestones.isNotEmpty()) { item { Header("Milestones") }; items(milestones.take(20)) { one -> Row(Modifier.padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) { Icon(Icons.Rounded.EmojiEvents, null, tint = Look.accent); Words(one.title, 15, lines = 2, modifier = Modifier.weight(1f).padding(horizontal = 12.dp)); Words(named(one.month), 13, color = Look.dim) } } }
            }
        }
    }
}

@Composable
fun Go(title: String, detail: String? = null, action: () -> Unit) = Row(Modifier.fillMaxWidth().tap(action = action).padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
    Column(Modifier.weight(1f)) { Words(title, 16, lines = 2); if (!detail.isNullOrEmpty()) Words(detail, 13, color = Look.dim, lines = 3) }
    Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = Look.dim)
}

private fun LazyListScope.counted(title: String, songs: List<Pair<Item, Int>>, name: String, few: Int = 10) {
    if (songs.isEmpty()) return
    val all = songs.map { it.first }
    item { Header(title, "Play all") { Player.play(all, 0, name) } }
    itemsIndexed(songs.take(few)) { index, (song, count) -> ItemRow(song, number = index + 1, trailing = { Words("$count×", 13, color = Look.dim) }) { Player.play(all, index, name) } }
    if (songs.size > few) item { Words("Show all", 13, FontWeight.Bold, Look.dim, modifier = Modifier.tap { Shown.songs = name to all; Ui.open(Route.More("Songs")) }.padding(vertical = 10.dp)) }
}

/** The list a Show all opens. */
object Shown { var songs by mutableStateOf("Songs" to emptyList<Item>()) }

/** Thirteen weeks, darker to brighter by minutes; a day opens what played on it. */
@Composable
private fun Calendar() {
    val weeks = remember(Store.history) { Listening.calendar(Store.history) }
    val most = weeks.flatten().maxOf { it.second }.coerceAtLeast(1)
    BoxWithConstraints {
        val side = (maxWidth - 36.dp) / 13
        Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) {
            for (week in weeks) Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                for ((day, minutes) in week) {
                    val level = if (minutes == 0) 0f else kotlin.math.ceil(minutes * 4f / most).coerceIn(1f, 4f) / 4
                    Box(Modifier.size(side).background(if (level == 0f) Look.chip else Look.accent.copy(alpha = 0.15f + 0.85f * level), RoundedCornerShape(4.dp)).semantics { contentDescription = "$day, $minutes minutes" }.clickable {
                        val songs = Store.history.reversed().filter { Listening.day(it.at) == day }.map { it.item }.distinctBy { it.videoId }
                        val name = day.format(DateTimeFormatter.ofPattern("EEEE, d MMMM"))
                        if (songs.isEmpty()) Notice.show("$name: nothing played") else Ui.choose("$name: $minutes minutes, ${songs(songs.size)}", listOf(
                            Ui.Choice("Play", Icons.Rounded.PlayArrow) { Player.play(songs, 0, name) }, Ui.Choice("Shuffle", Icons.Rounded.Shuffle) { Player.shuffle(songs, name) },
                            Ui.Choice("Show its songs", Icons.AutoMirrored.Rounded.List) { Shown.songs = name to songs; Ui.open(Route.More("Songs")) }, Ui.Choice("Save as playlist", Icons.Rounded.Save) { Store.create(name, songs); Notice.show("Saved to Your Library") },
                        ))
                    })
                }
            }
        }
    }
}

@Composable
fun WeekCard(week: Listening.Week) = Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(8.dp)).background(Hues.tile(205.0)).tap { Ui.open(Route.Stats) }.padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
    Words("${Listening.grouped(week.minutes)} minutes" + (change(week.minutes, week.before)?.let { ", $it" } ?: ""), 20, FontWeight.Bold, lines = 2)
    week.song?.let { Words("Top song: ${it.title}", 14, color = Look.onTile) }
    week.artist?.let { Words("Top artist: $it", 14, color = Look.onTile) }
    if (week.newArtists + week.newSongs > 0) Words("New to you: ${songs(week.newSongs)}, ${if (week.newArtists == 1) "1 artist" else "${week.newArtists} artists"}", 14, color = Look.onTile)
    if (week.streak > 1) Words("${week.streak} days in a row", 14, color = Look.onTile)
}

@Composable
fun MonthCard(month: Month) {
    val context = LocalContext.current
    fun hold() = Ui.choose(named(month.month), listOf(Ui.Choice("Play its top songs", Icons.Rounded.PlayArrow) { Player.play(month.songs.map { it.first }, 0, named(month.month)) }, Ui.Choice("Share", Icons.Rounded.Share) { share(context, named(month.month), month) }))
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(8.dp)).background(Hues.tile(285.0)).tap(hold = { hold() }) { Ui.open(Route.More("Month", month.month)) }.padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Words(named(month.month), 13, color = Look.onTile); Words("${Listening.grouped(month.minutes)} minutes", 20, FontWeight.Bold)
        month.songs.firstOrNull()?.let { Words("Top song: ${it.first.title}", 14, color = Look.onTile) }; month.artists.firstOrNull()?.let { Words("Top artist: ${it.first}", 14, color = Look.onTile) }
    }
}

private fun share(context: android.content.Context, title: String, month: Month) = Share.picture(context, title) {
    Share.card(month.songs.firstOrNull()?.first, month.songs.take(5).mapIndexed { at, (song, _) -> "${at + 1}. ${song.title}" }, "My $title", "${Listening.grouped(month.minutes)} minutes • ${month.artists.firstOrNull()?.first ?: ""}", 285.0)
}

/** A month, a year or all time, from the months kept. */
@Composable
fun PeriodPage(key: String) {
    val context = LocalContext.current
    val months = remember(Store.history, Store.months, Store.spotifyMonths) { Listening.months() }
    val single = key.length == 7; val all = key == "all"
    val own = if (all) months else months.filter { it.month.startsWith(key) }
    val title = if (all) "All time" else if (single) named(key) else if (key == "${LocalDate.now().year}") "Your year" else key
    if (own.isEmpty()) return Titled(title) { Scrolled { item { Empty("Nothing played then.") } } }
    val sum = if (single) own.first() else Listening.sum(own)
    val songs = sum.songs.map { it.first }
    val before = if (single) months.getOrNull(months.indexOf(own.first()) + 1)?.minutes else if (all) null else months.filter { it.month.startsWith("${key.toInt() - 1}") }.takeIf { it.isNotEmpty() }?.let { Listening.sum(it).minutes }
    Titled(title, {
        IconTap(Icons.Rounded.MoreHoriz, "More") { Ui.choose(title, listOf(
            Ui.Choice("Share a card", Icons.Rounded.Image) { share(context, title.replaceFirstChar { it.lowercase() }.replace("your year", key), sum) }, Ui.Choice("Share receipt", Icons.Rounded.Receipt) { Share.text(context, Listening.receipt(title, sum.songs, sum.plays, sum.minutes)) },
            Ui.Choice("Save the top songs as a playlist", Icons.Rounded.Save) { Ui.open(Route.Phone(Store.create("$title: top songs", songs).id)) },
        ) + sum.artists.take(5).map { (name, plays) -> Ui.Choice("Share $name's card", Icons.Rounded.Person) { Share.picture(context, name) { Share.card(songs.firstOrNull { Rules.isBy(it, name) }, sum.songs.filter { Rules.isBy(it.first, name) }.take(5).mapIndexed { at, (song, _) -> "${at + 1}. ${song.title}" }, name, "${Listening.plays(plays)} • $title", Hues.named(name)) } } }) }
    }) {
        Scrolled {
            item { Numbers(Listening.grouped(sum.minutes) to "minutes", Listening.grouped(sum.plays) to "plays") }
            item {
                val lines = listOfNotNull(before?.let { change(sum.minutes, it) }?.let { "Minutes $it on ${if (single) "the month" else "the year"} before." }, sum.topShare?.let { "${sum.artists[0].first} is $it% of the plays." }, if (all) "Since ${named(own.last().month)}." else null,
                    if (single) sum.busiest?.let { "Busiest day: ${sum.date.withDayOfMonth(it.first).format(DateTimeFormatter.ofPattern("d MMMM"))}, ${it.second} minutes." } else own.filter { it.busiest != null }.maxByOrNull { it.busiest!!.second }?.let { "Busiest day: ${it.date.withDayOfMonth(it.busiest!!.first).format(DateTimeFormatter.ofPattern("d MMMM yyyy"))}, ${it.busiest!!.second} minutes." },
                    if (!single) own.maxBy { it.seconds }.let { "Biggest month: ${named(it.month)}, ${Listening.grouped(it.minutes)} minutes." } else null)
                Column(Modifier.padding(top = 12.dp), Arrangement.spacedBy(4.dp)) { for (line in lines) Words(line, 14, color = Look.onTile, lines = 2) }
            }
            own.last().first?.let { first -> item { Header("First song") }; item { ItemRow(first.item) { Player.play(first.item) } } }
            counted("Top songs", sum.songs, title, if (single) 10 else 5)
            if (sum.artists.isNotEmpty()) { item { Header("Top artists") }; itemsIndexed(sum.artists.take(if (single) 10 else 5)) { at, (name, plays) -> Row(Modifier.fillMaxWidth().tap { Ui.openArtist(Item(Kind.song, "", artist = name)) }.padding(vertical = 10.dp)) { Words("${at + 1}", 14, color = Look.dim, modifier = Modifier.width(30.dp)); Words(name, 15, modifier = Modifier.weight(1f)); Words(Listening.plays(plays), 13, color = Look.dim) } } }
            if (!single && !all) { item { Header("Month by month") }; items(own) { month -> Go(named(month.month), listOfNotNull("${Listening.grouped(month.minutes)} minutes", month.songs.firstOrNull()?.first?.title).joinToString(" • ")) { Ui.open(Route.More("Month", month.month)) } } }
            if (all) { item { Header("Year by year") }; items(own.map { it.month.take(4) }.distinct()) { year -> val one = Listening.sum(own.filter { it.month.startsWith(year) }); Go(year, listOfNotNull("${Listening.grouped(one.minutes)} minutes", one.artists.firstOrNull()?.first, one.songs.firstOrNull()?.first?.title).joinToString(" • ")) { Ui.open(Route.More("Year", year)) } } }
        }
    }
}

@Composable
fun QuizPage(days: Int) = Titled("Quiz") {
    val context = LocalContext.current
    var turn by remember { mutableIntStateOf(0) }
    val questions = remember(turn) { Listening.quiz(Listening.stats(Store.history, days)) }
    var at by remember(turn) { mutableIntStateOf(0) }
    var score by remember(turn) { mutableIntStateOf(0) }
    var picked by remember(turn, at) { mutableStateOf<String?>(null) }
    Scrolled {
        if (questions.isEmpty()) item { Empty("Listen a little more first: the quiz needs a few songs and artists with clear favourites.") }
        else if (at >= questions.size) item {
            Column(Modifier.padding(vertical = 30.dp), Arrangement.spacedBy(14.dp)) {
                Words("$score of ${questions.size} right", 28, FontWeight.Bold)
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) { Solid("Play again") { turn++ }; Pill("Share the score", false) { Share.text(context, "I got $score of ${questions.size} in my Encore listening quiz.") } }
            }
        } else questions[at].let { question ->
            item { Column { Words("Question ${at + 1} of ${questions.size}", 13, color = Look.dim, modifier = Modifier.padding(top = 10.dp)); Words(question.prompt, 22, FontWeight.Bold, lines = 4, modifier = Modifier.padding(vertical = 14.dp)) } }
            items(question.choices) { choice ->
                val tone = when { picked == null -> Look.surface; choice == question.answer -> Look.accent.copy(alpha = 0.45f); choice == picked -> Look.warn.copy(alpha = 0.45f); else -> Look.surface }
                Row(Modifier.padding(bottom = 10.dp).fillMaxWidth().clip(RoundedCornerShape(8.dp)).background(tone).tap { if (picked == null) { picked = choice; if (choice == question.answer) score++ } }.padding(16.dp)) { Words(choice, 16, lines = 2) }
            }
            if (picked != null) item { Column(Modifier.padding(top = 10.dp), Arrangement.spacedBy(14.dp)) { Words((if (picked == question.answer) "Right. " else "Not quite. ") + question.fact, 14, color = Look.onTile, lines = 4); Solid(if (at == questions.lastIndex) "See the score" else "Next") { at++ } } }
        }
    }
}
