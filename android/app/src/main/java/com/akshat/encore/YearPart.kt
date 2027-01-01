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

/** Your year (Spotify's Wrapped, any day of it), or all time, from the months kept. */
@Composable
fun YearPart(months: List<Month>) {
    val context = LocalContext.current
    val played = months.filter { it.plays > 0 }
    val years = played.map { it.month.take(4).toInt() }.distinct().sortedDescending()
    if (years.isEmpty()) return
    var picked by rememberSaveable { mutableIntStateOf(years.first()) }
    // 0 stands for all time.
    val year = if (picked == 0 || picked in years) picked else years.first()
    val own = if (year == 0) played else played.filter { it.month.startsWith("$year-") }
    val sum = remember(own) { Listening.sum(own) }
    val name = if (year == 0) "all time" else "$year"; val title = if (year == 0) "All time" else "Your $year"
    val items = Store.playable(sum.songs.map { it.first }.filter { it.videoId != null })
    fun day(at: LocalDate) = at.format(DateTimeFormatter.ofPattern(if (year == 0) "MMM d, yyyy" else "MMM d"))
    fun receipt() = Share.text(context, Listening.receipt(name, sum.songs, sum.plays, sum.minutes))
    fun pick() { Ui.choose("Pick a year", (listOf(0) + years).map { one -> Ui.Choice(if (one == 0) "All time" else "$one", on = one == year) { picked = one } }) }
    fun more() {
        Ui.sheet = {
            SheetTitle(title)
            OptionRow("Save top songs as playlist", Icons.AutoMirrored.Rounded.PlaylistAdd, enabled = items.isNotEmpty()) { Store.create("Top songs, $name", items); Notice.show("Saved ${songs(items.size)} as Top songs, $name") }
            OptionRow("Share card", Icons.Rounded.IosShare) { Share.picture(context, title) { yearCard(year, sum, own) } }
            if (sum.artists.isNotEmpty()) OptionGroup("Share an artist card", Icons.Rounded.AccountBox) { sum.artists.take(5).forEachIndexed { at, (artist, _) -> OptionRow(artist) { Share.picture(context, artist) { artistCard(at, name, sum, own, months) } } } }
            OptionRow("Share receipt", Icons.Rounded.Receipt) { receipt() }
        }
    }
    Column(Modifier.padding(vertical = 14.dp).fillMaxWidth().background(Look.surface, RoundedCornerShape(12.dp)).padding(16.dp), Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) { Words(title, 20, FontWeight.Bold, modifier = Modifier.weight(1f)); if (years.size > 1) IconTap(Icons.Rounded.CalendarMonth, "Pick a year or all time", Look.accent, box = 36.dp) { pick() } }
        Row(verticalAlignment = Alignment.Bottom) { Words(Listening.grouped(sum.minutes), 34, FontWeight.Bold); Words("minutes · ${Listening.grouped(sum.plays)} plays", 16, color = Look.dim, modifier = Modifier.padding(start = 6.dp, bottom = 6.dp)) }
        Fact(Icons.Rounded.BarChart, "Biggest month: ${named(own.maxBy { it.seconds }.month).substringBefore(' ')}")
        own.filter { it.busiest != null }.maxByOrNull { it.busiest!!.second }?.let { month -> Fact(Icons.Rounded.Today, "${if (own.all { it.days != null }) "Busiest day" else "Busiest recorded day"}: ${day(month.date.withDayOfMonth(month.busiest!!.first))} · ${Listening.grouped(month.busiest!!.second)} min") }
        Fact(Icons.Rounded.CalendarToday, "Music in ${own.size} month${if (own.size == 1) "" else "s"}" + if (year != 0) "" else (if (years.size > 1) " over ${years.size} years" else "") + ", since ${named(own.minOf { it.month })}")
        own.minBy { it.month }.first?.takeIf { it.item.videoId != null }?.let { first -> Fact(Icons.Rounded.PlayCircleOutline, "First song: ${first.item.title} · ${first.item.artist}, ${Listening.day(first.at).format(DateTimeFormatter.ofPattern("MMM d"))}") { Player.play(first.item, if (year == 0) "Your first song here" else "Your first song of $year") } }
        Ranked("Top songs", sum.songs.take(5).map { "${it.first.title} · ${it.first.artist}" })
        if (year != 0) sum.songs.firstOrNull()?.first?.let { Journey(it, own) }
        Ranked("Top artists", sum.artists.take(5).map { it.first })
        sum.topShare?.let { Words("${sum.artists[0].first} is $it% of your plays ${if (year == 0) "of all time" else "this year"}.", 13, color = Look.dim, lines = 2) }
        if (year == 0 && years.size > 1) {
            Words("Year by year", 15, FontWeight.Bold, modifier = Modifier.padding(top = 4.dp))
            val each = years.map { one -> one to Listening.sum(played.filter { it.month.startsWith("$one-") }) }
            for ((one, its) in each) Column(Modifier.fillMaxWidth().tap(label = "Opens your $one") { picked = one }) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Words("$one", 15, FontWeight.Bold); Words("${Listening.grouped(its.minutes)} min", 15)
                    each.firstOrNull { it.first == one - 1 }?.let { Listening.change(its.seconds, it.second.seconds) }?.let { Words(Listening.arrow(it), 12, FontWeight.Bold, if (it >= 0) Look.accent else Look.dim) }
                }
                Words(listOfNotNull(its.artists.firstOrNull()?.first, its.songs.firstOrNull()?.first?.title).joinToString(" · "), 12, color = Look.dim)
            }
        }
        Row(Modifier.padding(top = 4.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
            Box(Modifier.alpha(if (items.isEmpty()) 0.4f else 1f)) { Solid("Play top songs") { if (items.isNotEmpty()) Player.play(items, 0, "Top songs, $name") } }
            IconTap(Icons.Rounded.MoreHoriz, if (year == 0) "Save or share all time" else "Save or share your year", Look.accent, box = 40.dp) { more() }
        }
    }
}

@Composable
private fun Ranked(title: String, names: List<String>) = Column(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(3.dp)) {
    Words(title, 15, FontWeight.Bold, modifier = Modifier.padding(top = 4.dp))
    names.forEachIndexed { at, one -> Words("${at + 1}. $one", 15) }
}

/** The year's top song, month by month. */
@Composable
private fun Journey(song: Item, own: List<Month>) {
    val each = own.sortedBy { it.month }.map { month -> month to (month.songs.firstOrNull { it.first.id == song.id }?.second ?: 0) }
    val peak = each.maxByOrNull { it.second }?.takeIf { each.size > 1 && it.second > 0 } ?: return
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Words("${song.title}, month by month", 15, FontWeight.Bold)
        val said = "Most in ${named(peak.first.month).substringBefore(' ')}: ${peak.second} plays"
        Bars(each.map { it.second }, each.map { it.first.date.format(DateTimeFormatter.ofPattern(if (each.size > 7) "MMMMM" else "MMM")) }, 92.dp, said, scale = true)
        Words(said, 13, color = Look.dim)
    }
}

private fun yearCard(year: Int, sum: Month, own: List<Month>) = Share.poster(listOf(
    Share.Line(if (year == 0) "My music, all time" else "My $year in music", 52f, accent = true), Share.Line(Listening.grouped(sum.minutes), 132f, 24), Share.Line("minutes listened", 45f, bold = false, alpha = 190),
    Share.Line("TOP ARTISTS", 36f, 42, alpha = 150)) + sum.artists.take(5).mapIndexed { at, one -> Share.Line("${at + 1}  ${one.first}", 51f) } +
    Share.Line("TOP SONGS", 36f, 42, alpha = 150) + sum.songs.take(5).mapIndexed { at, one -> Share.Line("${at + 1}  ${one.first.title}", 51f) } +
    (own.minBy { it.month }.first?.let { listOf(Share.Line("FIRST SONG", 36f, 42, alpha = 150), Share.Line(it.item.title, 51f)) } ?: emptyList()))

private fun artistCard(at: Int, period: String, sum: Month, own: List<Month>, months: List<Month>): android.graphics.Bitmap {
    val (name, plays) = sum.artists[at]; val key = Item.plain(name)
    val top = own.count { month -> month.artists.firstOrNull()?.let { Item.plain(it.first) } == key }
    val since = months.filter { month -> month.artists.any { Item.plain(it.first) == key } }.minOfOrNull { it.month }
    val best = sum.songs.map { it.first }.filter { Item.plain(Rules.mainArtist(it)) == key }.take(3)
    return Share.poster(listOfNotNull(
        Share.Line("My #${at + 1} artist of $period", 52f, accent = true), Share.Line(name, 108f, 24, lines = 2), Share.Line("${Listening.grouped(plays)} plays", 51f, 42), Share.Line("${Math.round(plays * 100.0 / sum.plays.coerceAtLeast(1))}% of my listening", 51f),
        if (top > 0) Share.Line("Top artist in $top month${if (top == 1) "" else "s"}", 51f) else null, since?.let { Share.Line("Listening since ${named(it)}", 51f) },
    ) + if (best.isEmpty()) emptyList() else listOf(Share.Line("TOP SONGS", 36f, 42, alpha = 150)) + best.mapIndexed { place, song -> Share.Line("${place + 1}  ${song.title}", 51f) })
}
