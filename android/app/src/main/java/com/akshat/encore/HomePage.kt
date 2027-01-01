package com.akshat.encore

import androidx.activity.compose.BackHandler
import androidx.compose.animation.*
import androidx.compose.foundation.*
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
import androidx.compose.ui.unit.*
import androidx.compose.foundation.gestures.*
import kotlinx.coroutines.*
import java.time.*
import java.time.temporal.ChronoUnit

/** Home: the chips, then its sections in the order Settings keeps. */
@Composable
fun HomePage() {
    var chip by rememberSaveable(stateSaver = androidx.compose.runtime.saveable.listSaver({ listOfNotNull(it?.title, it?.params) }, { if (it.size == 2) Chip(it[0], it[1]) else null })) { mutableStateOf<Chip?>(null) }
    val first = load(chip, Player.loggedIn) { Music.home(chip) }
    var chips by remember { mutableStateOf(listOf<Chip>()) }
    LaunchedEffect(first.value) { first.value?.chips?.takeIf { it.isNotEmpty() && chips.isEmpty() }?.let { chips = it } }
    val more = remember(first.value) { mutableStateListOf<Shelf>() }
    LaunchedEffect(first.value) {
        var token = first.value?.continuation
        for (part in 1..5) {
            val now = token ?: break
            val feed = runCatching { Music.moreHome(now) }.getOrNull() ?: break
            val seen = (first.value!!.shelves + more).map { it.id }.toSet()
            more.addAll(feed.shelves.filter { it.id !in seen })
            token = feed.continuation.takeIf { it != now }
        }
    }
    val account = load(Player.loggedIn) { if (Player.loggedIn) Music.accountLists().filter { it.kind == Kind.playlist } else emptyList() }.value ?: emptyList()
    val mixes = rememberMixes()
    val off = ShownParts.hidden("home")
    LaunchedEffect(Page.ready, "New from artists you follow" in off) { if (Page.ready && !Downloads.offline) { Suggest.refresh(); if ("New from artists you follow" !in off) WhatsNew.refresh() } }
    val list = rememberLazyListState()
    LaunchedEffect(Ui.retaps[Tab.Home]) { if ((Ui.retaps[Tab.Home] ?: 0) > 0) { chip = null; list.animateScrollToItem(0) } }
    val shelves = (first.value?.shelves ?: emptyList()) + more
    val online = !Downloads.offline
    val mood = chip?.takeIf { online }
    Column(Modifier.fillMaxSize().pullsDrawer().statusBarsPadding()) {
        Row(Modifier.padding(start = 16.dp, top = 2.dp, bottom = 2.dp).height(48.dp), verticalAlignment = Alignment.CenterVertically) {
            MenuButton()
            LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp), contentPadding = PaddingValues(end = 16.dp)) {
                item { Pill("All", mood == null) { chip = null } }
                if (online) items(chips) { one -> Pill(one.title, chip == one) { chip = if (chip == one) null else one } }
            }
        }
        LazyColumn(state = list, contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
            if (mood != null) {
                if (first.value == null) item { first.problem?.let { Problem("${mood.title} did not load: $it", first.again) } ?: Loading() }
                else if (shelves.isEmpty()) item { Problem("YouTube Music has nothing for ${mood.title} right now.", first.again) }
                items(shelves, key = { it.id }) { ShelfPart(it) }
                return@LazyColumn
            }
            // Without a connection, what is on the phone comes first.
            if (!online) item { YourDownloads() }
            else if (shelves.isEmpty()) first.problem?.let { item { Problem("YouTube Music did not load: $it", first.again) } } ?: if (first.value != null) item { Problem("YouTube Music sent an empty Home.", first.again) } else Unit
            if (!Player.loggedIn && Page.ready && online) item { SignInCard() }
            for (part in ShownParts.shown("home", homeParts)) {
                if (part == "YouTube Music's shelves") items(shelves, key = { it.id }) { ShelfPart(it) }
                else item(key = "part:$part") { Column { HomePart(part, mixes, account) } }
            }
            if (online && first.value == null && first.problem == null) item { Loading() }
        }
    }
}

@Composable
private fun JumpBackIn(account: List<Item>) {
    val lists = (Store.recentLists.filter { it.browseId?.startsWith("phone:") != true || it.browseId == Store.LIKED || Store.ofList(it.browseId) != null || Store.smartOf(it.browseId) != null } +
        listOfNotNull(Store.likedList.takeIf { Store.liked.isNotEmpty() }) + Store.ordered.map { it.asItem } + Store.saved + account + Store.followed).distinctBy { it.listKey }.take(8)
    Column(Modifier.padding(top = 4.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        for (pair in lists.chunked(2)) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (item in pair) Row(
                Modifier.weight(1f).height(48.dp).clip(RoundedCornerShape(4.dp)).background(Look.surface).tap(hold = {
                    Ui.menu(item) {
                        OptionRow("Open", Icons.Rounded.ArrowCircleRight) { Ui.openOrPlay(item) }
                        if (item.browseId != Store.LIKED && Store.recentLists.any { it.listKey == item.listKey }) OptionRow("Remove from Jump back in", Icons.Rounded.RemoveCircleOutline) { Store.forgetList(item) }
                    }
                }) { Ui.openOrPlay(item) }, verticalAlignment = Alignment.CenterVertically,
            ) {
                ItemCover(item, 48.dp, 0.dp)
                Words(item.title, 13, FontWeight.SemiBold, lines = 2, modifier = Modifier.weight(1f).padding(horizontal = 10.dp))
                if (isNow(item)) Icon(Icons.Rounded.GraphicEq, "Playing", Modifier.padding(end = 10.dp).size(16.dp), Look.accent)
            }
            if (pair.size == 1) Spacer(Modifier.weight(1f))
        }
    }
}

@Composable
private fun SignInCard() = Row(Modifier.padding(top = 16.dp).fillMaxWidth().background(Look.surface, RoundedCornerShape(8.dp)).padding(14.dp)) {
    Icon(Icons.Rounded.PersonAdd, null, tint = Look.accent)
    Column(Modifier.padding(start = 12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Words("Sign in to YouTube Music", 16, FontWeight.Bold)
        Words("With the spare account: Home becomes yours, and Library shows its saved albums and playlists. Likes and playlists in this app work without it.", 13, color = Look.dim, lines = 6)
        Spacer(Modifier.height(2.dp))
        Solid("Sign in") { Ui.page = true }
    }
}

val homeParts = listOf("Jump back in", "Made for you", "Speed dial", "Pick of the day", "Listen later", "Recently played", "Your week", "Your month", "New from artists you follow", "YouTube Music's shelves", "Your playlists")

@Composable
private fun HomePart(part: String, mixes: List<Mixes.Mix>, account: List<Item>) {
    when (part) {
        "Jump back in" -> JumpBackIn(account)
        "Made for you" -> if (mixes.isNotEmpty()) { Header(part); Side(mixes) { MixCard(it) } }
        "Speed dial" -> SpeedDial()
        "Pick of the day" -> remember(Store.liked, Store.hidden, Store.snoozed, LocalDate.now()) { Mixes.pickOfDay(Store.playable(Store.liked), Store.history) }?.let { song -> Header(part); PickCard(song) }
        "Listen later" -> if (Store.later.isNotEmpty()) { Header(part, "Show all") { Ui.open(Route.Later) }; Side(Store.later.take(12)) { ItemCard(it) { Ui.openOrPlay(it) } } }
        "Recently played" -> Mixes.recent(Store.history, 12).let { recent -> if (recent.isNotEmpty()) { Header("Recents"); Side(recent) { song -> ItemCard(song, 92.dp, false) { Player.play(song, "Recently played") } } } }
        "Your week" -> remember(Store.history) { Listening.week(Store.history) }?.let { RecapCard(part, it.minutes, it.change, it.artist) }
        "Your month" -> if (LocalDate.now().dayOfMonth <= 7) YourMonth()
        "New from artists you follow" -> if (WhatsNew.releases.isNotEmpty()) { Header(part, "Show all") { Ui.open(Route.More("What's new")) }; Side(WhatsNew.releases.take(20)) { ItemCard(it) { Ui.openOrPlay(it) } } }
        "Your playlists" -> (Store.ordered.map { it.asItem } + account).let { lists -> if (lists.isNotEmpty()) { Header(part); Side(lists) { ItemCard(it) { Ui.openOrPlay(it) } } } }
    }
}

/** A song on a wide card in its cover's colour, with a play button. */
@Composable
private fun PickCard(song: Item) {
    val here = !Downloads.offline || Downloads.contains(song.videoId)
    Row(Modifier.fillMaxWidth().alpha(if (here) 1f else 0.4f).clip(RoundedCornerShape(8.dp)).background(Hues.tile(hueOf(song.artwork(200), song.title))).tap(hold = { Ui.options = song }) { if (here) Player.play(song, "Pick of the day") }.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
        Cover(song.artwork(300), 84.dp, 6.dp)
        Column(Modifier.weight(1f).padding(horizontal = 14.dp), Arrangement.spacedBy(4.dp)) {
            Words(song.title, 17, FontWeight.Bold, lines = 2)
            Words(song.artist.ifEmpty { song.subtitle }, 15, color = Look.onTile)
            Words("One of your liked songs, new each day", 12, color = Look.onTile, lines = 2)
        }
        Box(Modifier.size(40.dp).background(Color.White, CircleShape), Alignment.Center) { Icon(Icons.Rounded.PlayArrow, null, tint = Color.Black) }
    }
}

/** Your week and Your month: the minutes in large type on a flat panel; opens Your stats. */
@Composable
private fun RecapCard(title: String, minutes: Int, change: Int?, artist: String?, song: String? = null, hold: (() -> Unit)? = null) = Column(Modifier.tap(hold = hold) { Ui.open(Route.Stats) }) {
    Header(title)
    Row(Modifier.fillMaxWidth().background(Look.surface, RoundedCornerShape(8.dp)).padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
            Words("${Listening.grouped(minutes)} min", 34, FontWeight.Bold)
            val line = listOfNotNull(artist?.let { "Most played: $it" }, change?.let { Listening.arrow(it) }).joinToString(" · ")
            if (line.isNotEmpty()) Words(line, 13, color = Look.dim)
            if (song != null) Words("Top song: $song", 13, color = Look.dim)
        }
        Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = Look.dim)
    }
}

/** In a month's first week, the month before it. */
@Composable
private fun YourMonth() {
    val context = androidx.compose.ui.platform.LocalContext.current
    val months = remember(Store.history) { Listening.months() }
    val month = months.firstOrNull { it.month == LocalDate.now().minusMonths(1).toString().take(7) && it.plays >= 10 } ?: return
    val songs = Store.playable(month.songs.map { it.first }.filter { it.videoId != null })
    val name = "Your ${named(month.month).substringBefore(' ')}"
    RecapCard(name, month.minutes, Listening.change(month, months), month.artists.firstOrNull()?.first, month.songs.firstOrNull()?.first?.title) {
        Ui.sheet = {
            SheetTitle(name)
            if (songs.isNotEmpty()) OptionRow("Play its top ${songs.size}", Icons.Rounded.PlayArrow) { Player.play(songs, 0, "Top songs, ${named(month.month)}") }
            OptionRow("Share as receipt", Icons.Rounded.Receipt) { Share.text(context, Listening.receipt(named(month.month), month.songs, month.plays, month.minutes)) }
        }
    }
}

@Composable
private fun YourDownloads() = Column(Modifier.padding(bottom = 16.dp)) {
    val songs = Downloads.saved.map { it.item }
    Header("Your downloads", if (songs.isEmpty()) null else "Show all") { Ui.open(Route.More("Downloads")) }
    if (songs.isEmpty()) Words("Nothing downloaded yet. Download songs, albums and playlists while online to play them here without a connection.", 15, color = Look.dim, lines = 4)
    else {
        Row(Modifier.padding(bottom = 12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) { Solid("Play") { Player.play(songs, 0, "Downloads") }; Soft("Shuffle") { Player.shuffle(songs, "Downloads") } }
        Side(songs.take(12)) { song -> ItemCard(song) { Player.play(songs, songs.indexOf(song), "Downloads") } }
    }
}

@Composable
private fun SpeedDial() {
    val kept = Store.playable(Store.dialSongs)
    val songs = remember(Store.history, kept) { Store.playable(Mixes.speedDial(Store.history, kept)) }.let { it.take(maxOf(it.size / 3 * 3, kept.size)) }
    if (songs.isEmpty()) return
    Header("Speed dial", if (Store.dialSongs.isNotEmpty()) "Edit" else null) {
        Ui.sheet = { EditOrder("Edit Speed dial", Store.dialSongs, { Store.setDial(it) }) { "$it of 9 songs kept, shown first. Drag to reorder; delete to let one go." } }
    }
    BoxWithConstraints {
        val side = (maxWidth - 24.dp) / 3
        Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
            for (row in songs.chunked(3)) Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) { for (song in row) ItemCard(song, side) { Player.play(song, "Speed dial") } }
        }
    }
}
