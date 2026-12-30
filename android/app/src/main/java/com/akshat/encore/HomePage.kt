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

/** Home: the chips, eight lists, mixes from the phone, then YouTube Music's shelves. */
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
    val mixes = remember(Store.history, Store.liked) { Mixes.all(Store.history, Store.liked) }
    val list = rememberLazyListState()
    LaunchedEffect(Ui.retaps[Tab.Home]) { if ((Ui.retaps[Tab.Home] ?: 0) > 0) { chip = null; list.animateScrollToItem(0) } }
    Column(Modifier.fillMaxSize().pullsDrawer().statusBarsPadding()) {
        Row(Modifier.padding(start = 16.dp).height(48.dp), verticalAlignment = Alignment.CenterVertically) {
            MenuButton()
            LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp), contentPadding = PaddingValues(end = 16.dp)) {
                item { Pill("All", chip == null) { chip = null } }
                items(chips) { one -> Pill(one.title, chip == one) { chip = if (chip == one) null else one } }
            }
        }
        LazyColumn(state = list, contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
            if (chip == null) {
                item { JumpBackIn() }
                if (!Player.loggedIn && Page.ready) item { SignInCard() }
                if (mixes.isNotEmpty()) item { Header("Made for you"); Side(mixes) { MixCard(it) } }
                item { SpeedDial() }
                val recent = Mixes.recent(Store.history, 12)
                if (recent.isNotEmpty()) item { Header("Recents"); Side(recent) { song -> ItemCard(song, 92.dp, false) { Player.play(song, "Recently played") } } }
                if (Store.later.isNotEmpty()) item { Header("Listen later", "Show all") { Ui.open(Route.Later) }; Side(Store.later.take(12)) { ItemCard(it) { Ui.openOrPlay(it) } } }
            }
            items((first.value?.shelves ?: emptyList()) + more, key = { it.id }) { ShelfPart(it) }
            if (first.value == null) item { first.problem?.let { Problem(it, first.again) } ?: Loading() }
            if (chip == null && Store.playlists.isNotEmpty()) item {
                Header("Your playlists")
                Side(Store.playlists) { ItemCard(it.asItem) { Ui.open(Route.Phone(it.id)) } }
            }
        }
    }
}

/** A swipe right on a tab's main page opens the drawer. */
fun Modifier.pullsDrawer() = pointerInput(Unit) {
    var moved = 0f
    detectHorizontalDragGestures(onDragStart = { moved = 0f }, onDragEnd = { if (moved > size.width * 0.18f) Ui.drawer = true }) { _, by -> moved += by }
}

@Composable
private fun JumpBackIn() {
    val lists = (Store.recentLists.filter { it.browseId?.startsWith("phone:") != true || it.browseId == Store.LIKED || Store.ofList(it.browseId) != null } +
        listOfNotNull(Store.likedList.takeIf { Store.liked.isNotEmpty() }) + Store.playlists.map { it.asItem } + Store.saved + Store.followed).distinctBy { it.listKey }.take(8)
    Column(Modifier.padding(top = 4.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        for (pair in lists.chunked(2)) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (item in pair) Row(
                Modifier.weight(1f).height(48.dp).clip(RoundedCornerShape(4.dp)).background(Look.surface).tap(hold = { Ui.options = item }) { Ui.openOrPlay(item) }, verticalAlignment = Alignment.CenterVertically,
            ) {
                ItemCover(item, 48.dp, 0.dp)
                Words(item.title, 13, FontWeight.SemiBold, if (isNow(item)) Look.accent else Color.White, 2, Modifier.padding(horizontal = 10.dp))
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
        Words("With the spare account: Home becomes yours, and Your Library shows its saved albums and playlists. Likes and playlists in this app work without it.", 13, color = Look.dim, lines = 6)
        Spacer(Modifier.height(2.dp))
        Solid("Sign in") { Ui.page = true }
    }
}

@Composable
fun MixCard(mix: Mixes.Mix, size: Dp = 143.dp) {
    val go = { if (mix.radio != null) Player.play(mix.radio, mix.title) else if (mix.shuffled) Player.shuffle(mix.items, mix.title) else Player.play(mix.items, 0, mix.title) }
    Column(Modifier.width(size)) {
        Tile(mix.title, Hues.tile(mix.hue), size, size * 0.56f, mix.items.firstOrNull()?.thumbnail, Modifier.fillMaxWidth()) { go() }
        Words(mix.subtitle, 13, color = Look.dim, lines = 2, modifier = Modifier.padding(top = 8.dp))
    }
}

@Composable
private fun SpeedDial() {
    val songs = remember(Store.history) { Mixes.speedDial(Store.history) }
    if (songs.isEmpty()) return
    Header("Speed dial")
    BoxWithConstraints {
        val side = (maxWidth - 24.dp) / 3
        Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
            for (row in songs.chunked(3)) Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) { for (song in row) ItemCard(song, side) { Player.play(song, "Speed dial") } }
        }
    }
}
