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
fun ArtistScreen(item: Item) {
    val page = load(item.browseId) { Music.artist(item.browseId!!) }
    val artist = page.value
    val list = rememberLazyListState()
    val past by remember { derivedStateOf { list.firstVisibleItemIndex > 0 } }
    val shown = item.copy(title = artist?.name ?: item.title, thumbnail = artist?.thumbnail ?: item.thumbnail)
    val own = remember(shown.title, Store.history) { Listening.own(shown.title, item.browseId) }
    val liked = remember(shown.title, Store.liked) { Store.liked.filter { Rules.isBy(it, shown.title, item.browseId) } }
    val songs = artist?.shelves?.firstOrNull { it.rows }?.items ?: own.songs.map { it.first }.ifEmpty { liked }
    fun play() { if (songs.isEmpty()) artist?.radio?.let { Player.play(it) } else Player.play(songs, 0, shown.title, shown) }
    Box(Modifier.fillMaxSize()) {
        LazyColumn(state = list, contentPadding = PaddingValues(bottom = dockSpace)) {
            item {
                BoxWithConstraints(Modifier.fillMaxWidth().height(320.dp)) {
                    Cover(shown.artwork(900), maxWidth, 0.dp)
                    Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0.3f to Color.Transparent, 1f to Look.page)))
                    Column(Modifier.align(Alignment.BottomStart).padding(horizontal = 16.dp)) {
                        Words(shown.title, 40, FontWeight.Black, lines = 2)
                        Words(artist?.detail ?: "", 13, color = Look.onTile)
                    }
                }
            }
            item {
                Row(Modifier.padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    val on = Store.isFollowed(shown)
                    Box(Modifier.border(1.dp, Color(0x80FFFFFF), CircleShape).clip(CircleShape).clickable { Store.toggleFollow(shown) }.padding(horizontal = 16.dp, vertical = 7.dp)) { Words(if (on) "Following" else "Follow", 13, FontWeight.Bold) }
                    IconTap(Icons.Rounded.MoreHoriz, "More") { Ui.options = shown }
                    artist?.radio?.let { mix -> IconTap(Icons.Rounded.Radio, "Artist mix") { Player.play(mix) } }
                    Spacer(Modifier.weight(1f))
                    PlayButtons(shown, { artist?.shuffle?.let { Player.play(it) } ?: Player.shuffle(songs, shown.title, shown) }) { play() }
                }
            }
            if (own.plays > 0) item {
                val since = own.since?.let { LocalDate.parse("$it-01").format(DateTimeFormatter.ofPattern("MMMM yyyy")) }
                Words(listOfNotNull(Listening.plays(own.plays) + (since?.let { " since $it" } ?: ""), own.rank?.let { "your number $it this month" }).joinToString(" • "), 13, color = Look.dim, modifier = Modifier.padding(horizontal = 16.dp))
            }
            if (artist == null) item { page.problem?.let { Problem(it, page.again) } ?: Loading() }
            items(artist?.shelves ?: emptyList()) { Column(Modifier.padding(horizontal = 16.dp)) { ShelfPart(it) } }
            if (own.songs.size >= 3) item {
                Column(Modifier.padding(horizontal = 16.dp)) {
                    Header("You play most", "Play all") { Player.play(own.songs.map { it.first }, 0, "Your top ${shown.title}") }
                    own.songs.take(5).forEachIndexed { at, (song, count) -> ItemRow(song, trailing = { Words("$count×", 13, color = Look.dim) }) { Player.play(own.songs.map { it.first }, at, "Your top ${shown.title}") } }
                }
            }
            if (liked.isNotEmpty()) item {
                Column(Modifier.padding(horizontal = 16.dp)) {
                    Header("Songs you like", if (liked.size > 5) "Show all" else null) { Ui.open(Route.More("Liked by", shown.title)) }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { Pill("Shuffle", false) { Player.shuffle(liked, "Liked: ${shown.title}") }; Pill("Download", false) { Downloads.add(liked, "Liked songs by ${shown.title}") } }
                    liked.take(5).forEachIndexed { at, song -> ItemRow(song) { Player.play(liked, at, "Liked: ${shown.title}") } }
                }
            }
            if (!artist?.about.isNullOrEmpty()) item { Column(Modifier.padding(horizontal = 16.dp)) { Header("About"); var open by remember { mutableStateOf(false) }; Words(artist!!.about, 14, color = Look.dim, lines = if (open) 200 else 4, modifier = Modifier.tap { open = !open }) } }
        }
        Row(Modifier.fillMaxWidth().background(if (past) Look.page else Color.Transparent).statusBarsPadding().height(48.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconTap(Icons.AutoMirrored.Rounded.ArrowBack, "Back") { goBack() }
            if (past) { Words(shown.title, 16, FontWeight.Bold, modifier = Modifier.weight(1f)); PlayCircleSmall(shown) { play() } }
        }
    }
}
