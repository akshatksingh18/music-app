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

@Composable
fun SmartPage(id: String) {
    val smart = Store.smart.firstOrNull { it.id == id } ?: return Titled("Smart playlist") { Scrolled { item { Empty("This smart playlist was deleted.") } } }
    val songs = remember(smart, Store.liked, Store.playlists, Store.history, Store.skips, Downloads.saved) { Mine.songs(smart) }
    Titled("", { Words("Edit", 15, FontWeight.Bold, modifier = Modifier.tap { Ui.open(Route.More("Rules", id)) }.padding(12.dp)); IconTap(Icons.Rounded.MoreHoriz, "More") { Ui.options = smart.asItem.copy(thumbnail = songs.firstOrNull()?.thumbnail) } }) {
        SongList(songs, smart.name, smart.asItem, "No songs fit its rules yet. It fills as you like and play songs.") {
            Column {
                Box(Modifier.fillMaxWidth().padding(bottom = 18.dp), Alignment.Center) { ListCover(Playlist(id, smart.name, songs), 200.dp) }
                Words(smart.name, 24, FontWeight.Bold, lines = 3); Words(smart.summary, 13, color = Look.dim, lines = 4)
                Row { Spacer(Modifier.weight(1f)); DownloadTap(songs, smart.asItem) }
            }
        }
    }
}

/** The rules of a new or changed smart playlist, with the songs they give now. */
@Composable
fun RulesPage(id: String) {
    var smart by remember { mutableStateOf(Store.smart.firstOrNull { it.id == id } ?: Smart()) }
    val songs = remember(smart) { Mine.songs(smart) }
    @Composable fun <T> Pick(title: String, now: T, all: List<Pair<String, T>>, put: (T) -> Unit) = Row(Modifier.fillMaxWidth().tap { Ui.choose(title, all.map { (name, value) -> Ui.Choice(name, on = value == now) { put(value) } }) }.padding(vertical = 12.dp)) {
        Words(title, 16, modifier = Modifier.weight(1f)); Words(all.firstOrNull { it.second == now }?.first ?: "$now", 15, color = Look.accent)
    }
    @Composable fun Type(title: String, now: String, hint: String, put: (String) -> Unit) = Row(Modifier.fillMaxWidth().tap { Ui.naming = Ui.Naming(title, now, hint) { put(it.trim()) } }.padding(vertical = 12.dp)) { Words(title, 16, modifier = Modifier.weight(1f)); Words(now.ifEmpty { "Any" }, 15, color = Look.accent) }
    @Composable fun Turn(title: String, now: Boolean, put: (Boolean) -> Unit) = Row(Modifier.fillMaxWidth().tap { put(!now) }.padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) { Words(title, 16, modifier = Modifier.weight(1f)); Switch(now, put, colors = SwitchDefaults.colors(checkedTrackColor = Look.accent, checkedThumbColor = Color.Black)) }
    val days = listOf("Any time" to null, "7 days" to 7, "30 days" to 30, "90 days" to 90)
    Titled(if (id.isEmpty()) "New smart playlist" else "Edit rules", {
        Words("Save", 15, FontWeight.Bold, Look.accent, modifier = Modifier.tap {
            fun save(name: String) { val one = smart.copy(name = name.trim().ifEmpty { "Smart playlist" }); Store.put(one); goBack(); if (id.isEmpty()) Ui.open(Route.Smart(one.id)) }
            if (smart.name.isBlank()) Ui.naming = Ui.Naming("Name this smart playlist", "") { save(it) } else save(smart.name)
        }.padding(12.dp))
    }) {
        Scrolled {
            item {
                Column {
                    Type("Name", smart.name, "Name") { smart = smart.copy(name = it) }
                    Pick("Songs from", smart.source, Smart.sources.map { it to it }) { smart = smart.copy(source = it) }
                    Type("Artist", smart.artist, "Artist's name") { smart = smart.copy(artist = it) }
                    Type("Title has", smart.titleContains, "Words") { smart = smart.copy(titleContains = it) }
                    Turn("Downloaded only", smart.downloadedOnly) { smart = smart.copy(downloadedOnly = it) }
                    Pick("Played within", smart.playedWithinDays, days) { smart = smart.copy(playedWithinDays = it) }
                    Pick("Not played for", smart.notPlayedForDays, days) { smart = smart.copy(notPlayedForDays = it) }
                    Pick("Plays, at least", smart.minimumPlays, listOf("Any" to 0) + listOf(1, 2, 3, 5, 10, 20).map { "$it" to it }) { smart = smart.copy(minimumPlays = it) }
                    Pick("Length, at least", smart.minimumMinutes, listOf<Pair<String, Int?>>("Any" to null) + listOf(3, 5, 10, 20).map { "$it minutes" to it }) { smart = smart.copy(minimumMinutes = it) }
                    Pick("Length, under", smart.maximumMinutes, listOf<Pair<String, Int?>>("Any" to null) + listOf(2, 3, 5, 10).map { "$it minutes" to it }) { smart = smart.copy(maximumMinutes = it) }
                    Turn("Leave out songs skipped often", smart.leavesOutSkipped) { smart = smart.copy(leavesOutSkipped = it) }
                    Pick("Order", smart.order, Smart.orders.map { it to it }) { smart = smart.copy(order = it) }
                    Pick("Limit", smart.limit, listOf(25, 50, 100, 200).map { songs(it) to (it as Int?) } + ("No limit" to null)) { smart = smart.copy(limit = it) }
                    Header("${songs(songs.size)} now")
                }
            }
            items(songs.take(20)) { ItemRow(it) { Player.play(it) } }
        }
    }
}

@Composable
fun InsightsPage(list: String) = Titled("Insights") {
    val songs = remember(list) { (Mine.songs(list) ?: emptyList()).filter { it.videoId != null }.distinctBy { it.videoId } }
    val ids = songs.map { it.videoId }.toSet()
    val plays = remember(list, Store.history) { Store.history.filter { it.item.videoId in ids } }
    val older = (Store.months + Store.spotifyMonths).flatMap { month -> month.songs.map { it.first.videoId } }.toSet()
    val top = Mixes.counted(plays); val never = songs.filter { song -> song.videoId !in older && plays.none { it.item.videoId == song.videoId } }
    val artists = songs.filter { Rules.mainArtist(it).isNotEmpty() }.groupBy { Item.plain(Rules.mainArtist(it)) }.values.sortedByDescending { it.size }
    Scrolled {
        item { Words(Mine.name(list), 22, FontWeight.Bold, lines = 2) }
        item { Words("${Listening.plays(plays.size)} and ${Listening.grouped(Listening.minutes(plays))} minutes in the last 90 days" + (plays.firstOrNull()?.let { ", last on ${Listening.day(it.at).format(DateTimeFormatter.ofPattern("d MMMM"))}" } ?: ""), 14, color = Look.dim, lines = 3, modifier = Modifier.padding(top = 6.dp)) }
        if (top.isNotEmpty()) { item { Header("Played most") }; items(top.take(10)) { (song, count) -> ItemRow(song, trailing = { Words("$count×", 13, color = Look.dim) }) { Player.play(song) } } }
        if (artists.isNotEmpty()) { item { Header("Artists") }; items(artists.take(8)) { some ->
            Column(Modifier.padding(vertical = 8.dp)) {
                Row { Words(Rules.mainArtist(some[0]), 15, modifier = Modifier.weight(1f)); Words("${some.size * 100 / songs.size}% • ${songs(some.size)}", 13, color = Look.dim) }
                Box(Modifier.padding(top = 6.dp).fillMaxWidth().height(4.dp).background(Look.chip, CircleShape)) { Box(Modifier.fillMaxWidth(some.size.toFloat() / songs.size).fillMaxHeight().background(Look.accent, CircleShape)) }
            }
        } }
        if (never.isNotEmpty()) { item { Header("Never played", "Play all") { Player.play(never, 0, "Never played") } }; items(never.take(30)) { ItemRow(it) { Player.play(it) } } }
    }
}

@Composable
fun ArtistRadioPage() = Titled("Radio from artists") {
    var picked by remember { mutableStateOf(listOf<String>()) }
    var find by remember { mutableStateOf("") }
    val songs = remember(Store.liked, Store.playlists, Store.history) { Store.playable((Store.liked + Store.playlists.flatMap { it.items } + Store.history.map { it.item }).filter { it.videoId != null }.distinctBy { it.videoId }) }
    val artists = remember(songs) { songs.filter { Rules.mainArtist(it).isNotEmpty() }.groupBy { Item.plain(Rules.mainArtist(it)) }.values.sortedByDescending { it.size } }
    FindField("Find an artist", find) { find = it }
    Row(Modifier.padding(horizontal = 16.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Words(if (picked.isEmpty()) "Choose up to four" else picked.joinToString(", "), 14, color = Look.dim, lines = 2, modifier = Modifier.weight(1f))
        if (picked.isNotEmpty()) Solid("Play") {
            val seeds = picked.map { name -> songs.filter { Rules.mainArtist(it) == name }.shuffled() }
            Notice.show("Making the radio…")
            Encore.scope.launch { val list = Suggest.from(Rules.pick(seeds, emptySet(), 4), emptySet(), 50); if (list.isEmpty()) Notice.show("The radio did not load") else { Player.play(list, 0, "${picked.joinToString(", ")} radio"); goBack() } }
        }
    }
    Scrolled {
        if (artists.isEmpty()) item { Empty("Like or play some songs first: their artists show here.") }
        items(artists.filter { find.isBlank() || Item.plain(Rules.mainArtist(it[0])).contains(Item.plain(find.trim())) }) { some ->
            val name = Rules.mainArtist(some[0]); val on = name in picked
            Row(Modifier.fillMaxWidth().tap { if (on) picked = picked - name else if (picked.size == 4) Notice.show("Up to four artists") else picked = picked + name }.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                Cover(Store.followed.firstOrNull { it.title == name }?.thumbnail ?: some[0].thumbnail, 48.dp, round = true)
                Column(Modifier.weight(1f).padding(horizontal = 12.dp)) { Words(name, 15); Words(songs(some.size), 13, color = Look.dim) }
                Tick(on)
            }
        }
    }
}
