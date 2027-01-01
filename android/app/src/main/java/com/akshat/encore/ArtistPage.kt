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
fun ArtistScreen(item: Item) {
    val page = load(item.browseId) { Music.artist(item.browseId ?: throw PageError("none")) }
    val artist = page.value
    val list = rememberLazyListState()
    val past by remember { derivedStateOf { list.firstVisibleItemIndex > 0 } }
    val shown = item.copy(title = artist?.name ?: item.title, thumbnail = artist?.thumbnail ?: item.thumbnail)
    val name = shown.title
    val own = remember(name, Store.history) { Listening.own(name, item.browseId) }
    val liked = remember(name, Store.liked) { Store.liked.filter { Rules.isBy(it, name, item.browseId) } }
    val top = artist?.shelves?.firstOrNull { it.rows }?.items ?: emptyList()
    val play: (() -> Unit)? = if (top.isNotEmpty()) ({ Player.play(top, 0, "$name: top songs", shown) }) else artist?.shuffle?.let { one -> { Player.play(one, name) } }
    fun options() {
        Ui.menu(shown) { artist?.radio?.let { mix -> OptionRow("$name mix", Icons.Rounded.Radio) { Player.play(mix, "$name mix") } }; ArtistActions(shown) }
    }
    Box(Modifier.fillMaxSize()) {
        LazyColumn(state = list, contentPadding = PaddingValues(bottom = dockSpace)) {
            item {
                BoxWithConstraints(Modifier.fillMaxWidth().height(350.dp).clipToBounds(), Alignment.TopCenter) {
                    Cover(shown.artwork(900), maxOf(maxWidth, 350.dp), 0.dp)
                    Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0.5f to Color.Transparent, 1f to Color(0xD9000000))))
                    Text(name, Modifier.align(Alignment.BottomStart).padding(16.dp), Color.White, 46.sp, fontWeight = FontWeight.Bold, lineHeight = 50.sp, maxLines = 2, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                }
            }
            if (artist == null) { item { if (item.browseId == null) Box(Modifier.padding(16.dp)) { Empty("This artist has no page on YouTube Music.") } else page.problem?.let { Problem("This artist did not load: $it", page.again) } ?: Loading() } }
            else item {
                Column(Modifier.padding(horizontal = 16.dp)) {
                    if (artist.detail.isNotEmpty()) Words(artist.detail, 13, color = Look.dim, modifier = Modifier.padding(top = 10.dp))
                    Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                        PeekCover(top.firstOrNull()?.thumbnail ?: shown.thumbnail); FollowChip(shown)
                        IconTap(Icons.Rounded.MoreHoriz, "More", Look.dim) { options() }
                        Spacer(Modifier.weight(1f))
                        if (play != null) PlayButtons(shown, artist.shuffle?.let { one -> { Player.play(one, name) } }) { play() }
                    }
                }
            }
            if (artist != null) {
                if (top.isNotEmpty()) item { Column(Modifier.padding(horizontal = 16.dp)) { Popular(artist, top, name) } }
                item { Column(Modifier.padding(horizontal = 16.dp)) { Releases(artist) } }
                items(artist.shelves.filter { it.items.isNotEmpty() && it.items !== top && !isRelease(it) }) { Column(Modifier.padding(horizontal = 16.dp)) { ShelfPart(it, if (it.title == "Fans might also like") "Fans also like" else it.title) } }
            }
            if (liked.isNotEmpty()) item { Column(Modifier.padding(horizontal = 16.dp)) { Liked(liked, name) } }
            if (own.songs.size > 1 || own.plays > 0) item { Column(Modifier.padding(horizontal = 16.dp)) { Played(own, name) } }
            if (artist != null) item { Column(Modifier.padding(horizontal = 16.dp)) { Header("About"); AboutCard(name, artist.detail, artist.about, shown.artwork(900)) { FollowChip(shown) } } }
        }
        Row(Modifier.fillMaxWidth().background(if (past) Look.page else Color.Transparent).statusBarsPadding().height(48.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconTap(Icons.AutoMirrored.Rounded.ArrowBack, "Back") { goBack() }
            if (past) { Words(name, 16, FontWeight.Bold, modifier = Modifier.weight(1f)); if (play != null) PlayCircleSmall(shown) { play() } }
        }
    }
}

@Composable
private fun Popular(artist: Artist, top: List<Item>, name: String) {
    Header("Popular", if (artist.songsBrowseId != null) "Show all" else null) { Ui.open(Route.List(Item(Kind.playlist, "$name: songs", thumbnail = top[0].thumbnail, browseId = artist.songsBrowseId))) }
    top.take(5).forEachIndexed { at, song -> Row(verticalAlignment = Alignment.CenterVertically) { Words("${at + 1}", 15, color = Look.dim, modifier = Modifier.width(28.dp)); Box(Modifier.weight(1f)) { ItemRow(song) { Player.play(top, at, "$name: top songs") } } } }
}

private fun isRelease(shelf: Shelf) = !shelf.rows && (shelf.title == "Albums" || shelf.title.startsWith("Singles") || shelf.title == "EPs")

/** Albums, singles and EPs in one list, filtered by chips. */
@Composable
private fun Releases(artist: Artist) {
    val shelves = artist.shelves.filter { isRelease(it) && it.items.isNotEmpty() }
    if (shelves.isEmpty()) return
    var picked by rememberSaveable { mutableStateOf<String?>(null) }
    val one = shelves.firstOrNull { it.title == picked } ?: shelves.singleOrNull()
    Header("Popular releases", if (one != null && (one.more != null || one.items.size > 4)) "Show all" else null) { Ui.openAll(one!!) }
    if (shelves.size > 1) Row(Modifier.horizontalScroll(rememberScrollState()).padding(bottom = 8.dp), Arrangement.spacedBy(8.dp)) { Pill("All", picked == null) { picked = null }; for (shelf in shelves) Pill(shelf.title, picked == shelf.title) { picked = shelf.title } }
    for (release in if (picked != null && one != null) one.items.take(6) else shelves.flatMap { it.items.take(if (shelves.size == 1) 4 else 2) }) Row(Modifier.fillMaxWidth().height(104.dp).tap(hold = { Ui.options = release }) { Ui.openOrPlay(release) }, verticalAlignment = Alignment.CenterVertically) {
        ItemCover(release, 88.dp)
        Column(Modifier.weight(1f).padding(horizontal = 12.dp), Arrangement.spacedBy(3.dp)) { Words(release.title, 16, color = if (isNow(release)) Look.accent else Color.White, lines = 2); Words(release.subtitle, 13, color = Look.dim) }
        IconTap(Icons.Rounded.MoreHoriz, "More for ${release.title}", Look.dim) { Ui.options = release }
    }
}

@Composable
private fun Liked(liked: List<Item>, name: String) {
    val title = "$name: your liked songs"
    var whole by rememberSaveable { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().padding(top = 32.dp, bottom = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Words("Your liked songs", 22, FontWeight.Bold, modifier = Modifier.weight(1f)); DownloadTap(liked, null); IconTap(Icons.Rounded.Shuffle, "Shuffle your liked songs by $name", Look.accent) { Player.shuffle(Store.playable(liked), title) }
    }
    liked.take(if (whole) 500 else 5).forEachIndexed { at, song -> ItemRow(song) { Player.play(liked, at, title) } }
    if (!whole && liked.size > 5) ShowAll(liked.size) { whole = true }
}

@Composable
private fun Played(own: Listening.Own, name: String) {
    val songs = own.songs.map { it.first }; val title = "$name: you play most"
    if (songs.size > 1) {
        Row(Modifier.fillMaxWidth().padding(top = 32.dp, bottom = 12.dp), verticalAlignment = Alignment.CenterVertically) { Words("You play most", 22, FontWeight.Bold, modifier = Modifier.weight(1f)); IconTap(Icons.Rounded.PlayArrow, "Play your top songs by $name", Look.accent) { Player.play(Store.playable(songs), 0, title) } }
        songs.take(5).forEachIndexed { at, song -> ItemRow(song) { Player.play(songs, at, title) } }
    }
    val times = "You played $name ${own.plays} time${if (own.plays == 1) "" else "s"}" + (own.since?.let { " since ${named(it)}" } ?: "") + "."
    val rank = own.rank?.let { if (it == 1) "Your top artist over the last 30 days." else "Your number $it artist over the last 30 days." }
    Words(listOfNotNull(times, rank).joinToString(" "), 13, color = Look.dim, lines = 3, modifier = Modifier.padding(top = if (songs.size > 1) 8.dp else 32.dp))
}
