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

private enum class Part(val title: String) { All("All"), Playlists("Playlists"), Albums("Albums"), Artists("Artists"), Songs("Songs") }

/** Your Library: Liked songs, playlists, albums and artists, as rows or covers. */
@Composable
fun LibraryPage() {
    var part by rememberSaveable { mutableStateOf(Part.All) }
    var byName by remember { mutableStateOf(Encore.prefs.getBoolean("libraryByName", false)) }
    var grid by remember { mutableStateOf(Encore.prefs.getBoolean("libraryGrid", false)) }
    var find by rememberSaveable { mutableStateOf<String?>(null) }
    val account = load(Player.loggedIn) { if (Player.loggedIn) Music.accountLists() else emptyList() }
    val list = rememberLazyListState()
    LaunchedEffect(Ui.retaps[Tab.Library]) { if ((Ui.retaps[Tab.Library] ?: 0) > 0) { part = Part.All; list.animateScrollToItem(0) } }
    val everything = (Store.playlists.map { it.asItem } + Store.saved + (account.value ?: emptyList()) + Store.followed).distinctBy { it.listKey }
    val shown = everything.filter {
        when (part) { Part.All -> true; Part.Playlists -> it.kind == Kind.playlist; Part.Albums -> it.kind == Kind.album; Part.Artists -> it.kind == Kind.artist; Part.Songs -> false }
    }.let { all ->
        val played = Store.recentLists.map { it.listKey }
        if (byName) all.sortedBy { it.title.lowercase() } else all.sortedBy { played.indexOf(it.listKey).let { at -> if (at < 0) 99 else at } }
    }.sortedBy { if (Store.isPinned(it)) 0 else 1 }.filter { find.isNullOrBlank() || it.matches(find!!) }
    val withLiked = if ((part == Part.All || part == Part.Playlists) && find.isNullOrBlank()) listOf(Store.likedList) + shown else shown
    Column(Modifier.fillMaxSize().pullsDrawer().statusBarsPadding()) {
        Row(Modifier.padding(start = 16.dp, end = 4.dp).height(48.dp), verticalAlignment = Alignment.CenterVertically) {
            MenuButton()
            Words("Your Library", 24, FontWeight.Bold, modifier = Modifier.weight(1f))
            IconTap(if (find == null) Icons.Rounded.Search else Icons.Rounded.Close, "Search your library") { find = if (find == null) "" else null }
            IconTap(Icons.Rounded.Add, "Add") { Ui.create = true }
        }
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (part != Part.All) Box(Modifier.size(32.dp).clip(CircleShape).background(Look.chip).clickable(onClickLabel = "Clear filter") { part = Part.All }, Alignment.Center) { Icon(Icons.Rounded.Close, "Clear filter", Modifier.size(16.dp), Color.White) }
            for (one in Part.entries.filter { it != Part.All && (part == Part.All || part == it) }) Pill(one.title, part == one) { part = if (part == one) Part.All else one }
        }
        find?.let { FindField("Find in your library", it) { words -> find = words } }
        if (part == Part.Songs) return@Column SongList(Store.liked.filter { find.isNullOrBlank() || it.matches(find!!) }, "Liked songs", Store.likedList, "Songs you like show here.")
        val columns = 3
        LazyColumn(state = list, contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
            item {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Row(Modifier.weight(1f).tap { byName = !byName; Encore.prefs.edit().putBoolean("libraryByName", byName).apply() }, verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Rounded.SwapVert, null, Modifier.size(18.dp), Color.White)
                        Words(if (byName) "By name" else "Recents", 13, FontWeight.Medium, modifier = Modifier.padding(start = 6.dp))
                    }
                    IconTap(if (grid) Icons.AutoMirrored.Rounded.List else Icons.Rounded.GridView, if (grid) "List view" else "Grid view", size = 20.dp) { grid = !grid; Encore.prefs.edit().putBoolean("libraryGrid", grid).apply() }
                }
            }
            if (grid) items(withLiked.chunked(columns)) { row ->
                BoxWithConstraints(Modifier.padding(bottom = 16.dp)) {
                    val side = (maxWidth - 24.dp) / columns
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) { for (item in row) ItemCard(item, side) { Ui.openOrPlay(item) } }
                }
            } else items(withLiked, key = { it.listKey }) { LibraryRow(it) }
            if (withLiked.isEmpty()) item { Words(if (find.isNullOrBlank()) "Nothing here yet. Save albums and playlists, or follow artists, to keep them here." else "No matches.", 14, color = Look.dim, lines = 3, modifier = Modifier.padding(vertical = 30.dp)) }
        }
    }
}

@Composable
private fun LibraryRow(item: Item) = Row(Modifier.fillMaxWidth().tap(hold = { Ui.options = item }) { Ui.openOrPlay(item) }.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
    ItemCover(item, 64.dp)
    Column(Modifier.padding(start = 12.dp)) {
        Words(item.title, 16, color = if (isNow(item)) Look.accent else Color.White)
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (item.browseId == Store.LIKED || Store.isPinned(item)) Icon(Icons.Rounded.PushPin, null, Modifier.padding(end = 4.dp).size(14.dp).rotate(45f), Look.accent)
            val detail = if (item.kind == Kind.artist) "" else item.subtitle.ifEmpty { item.artist }
            Words(listOf(kindName(item), detail).filter { it.isNotEmpty() }.joinToString(" • "), 13, color = Look.dim)
        }
    }
}

@Composable
fun FindField(hint: String, text: String, change: (String) -> Unit) = Row(
    Modifier.padding(horizontal = 16.dp, vertical = 6.dp).fillMaxWidth().height(40.dp).background(Look.surface, RoundedCornerShape(8.dp)).padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically,
) {
    Icon(Icons.Rounded.Search, null, Modifier.size(18.dp), Look.dim)
    Box(Modifier.weight(1f).padding(start = 8.dp)) {
        if (text.isEmpty()) Words(hint, 14, color = Look.dim)
        BasicTextField(text, change, Modifier.fillMaxWidth(), singleLine = true, textStyle = TextStyle(Color.White, 14.sp), cursorBrush = SolidColor(Look.accent))
    }
}
