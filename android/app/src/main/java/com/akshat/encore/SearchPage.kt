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
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.*
import androidx.compose.foundation.gestures.*
import kotlinx.coroutines.*

/** Search: browse tiles, then recent searches, suggestions and results with filters. */
@Composable
fun SearchPage() {
    var text by rememberSaveable { mutableStateOf("") }
    var sent by rememberSaveable { mutableStateOf("") }
    var searching by rememberSaveable { mutableStateOf(false) }
    var filter by rememberSaveable { mutableStateOf(Filter.All) }
    val focus = remember { FocusRequester() }
    val focuses = LocalFocusManager.current
    val term = text.trim()
    fun run(words: String) {
        text = words; sent = words.trim(); filter = Filter.All; focuses.clearFocus()
        if (sent.isNotEmpty() && Encore.prefs.getBoolean("rememberSearches", true)) { if (!Extras.privateSession) Store.noteSearch(sent) }
    }
    fun close() { text = ""; sent = ""; searching = false; focuses.clearFocus() }
    BackHandler(searching) { close() }
    LaunchedEffect(Ui.retaps[Tab.Search]) { if ((Ui.retaps[Tab.Search] ?: 0) > 0) { text = ""; sent = ""; searching = true; delay(50); runCatching { focus.requestFocus() } } }
    Column(Modifier.fillMaxSize().pullsDrawer().statusBarsPadding()) {
        if (!searching) Row(Modifier.padding(start = 16.dp).height(48.dp), verticalAlignment = Alignment.CenterVertically) { MenuButton(); Words("Search", 24, FontWeight.Bold) }
        val ink = if (searching) Color.White else Color.Black
        Row(Modifier.padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.weight(1f).height(44.dp).background(if (searching) Look.surface else Color.White, RoundedCornerShape(if (searching) 22.dp else 6.dp)).pointerInput(Unit) { detectTapGestures { focus.requestFocus() } }.padding(start = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Rounded.Search, null, Modifier.size(22.dp), ink)
                Box(Modifier.weight(1f).padding(horizontal = 8.dp)) {
                    if (text.isEmpty()) Words("What do you want to listen to?", 15, FontWeight.Medium, ink.copy(alpha = 0.6f))
                    BasicTextField(
                        text, { text = it; if (it.trim() != sent) sent = "" }, Modifier.fillMaxWidth().semantics { contentDescription = "What do you want to listen to?" }.focusRequester(focus).onFocusChanged { if (it.isFocused) searching = true },
                        singleLine = true, textStyle = TextStyle(ink, 15.sp, FontWeight.Medium), cursorBrush = SolidColor(Look.accent),
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search), keyboardActions = KeyboardActions(onSearch = { run(text) }),
                    )
                }
                if (text.isNotEmpty()) IconTap(Icons.Rounded.Close, "Clear", ink, 20.dp) { text = ""; sent = ""; runCatching { focus.requestFocus() } }
            }
            if (searching) Words("Cancel", 15, modifier = Modifier.tap { close() }.padding(start = 12.dp, top = 10.dp, bottom = 10.dp))
        }
        when {
            term.isEmpty() && !searching -> Browse()
            term.isEmpty() -> Recents { run(it) }
            sent != term || Rules.link(term) != null -> Hints(term) { run(it) }
            else -> Found(sent, filter) { filter = it }
        }
    }
}

/** Pages found by their exact name. */
private val shortcuts = listOf("Settings" to Route.Settings, "Your stats" to Route.Stats, "Stats" to Route.Stats, "Listening history" to Route.History, "History" to Route.History, "Listen later" to Route.Later, "Hidden" to Route.Hidden, "Liked songs" to Route.Liked) +
    listOf("Downloads", "Bookmarks", "Wake-up alarm", "Recently deleted", "What's new", "Import").map { it to Route.More(it) }

/** A result; a song pulled right plays next, and an artist can be followed at once. */
@Composable
private fun Swiped(item: Item) {
    @Composable fun Body() = ItemRow(item, trailing = {
        if (item.kind == Kind.artist && item.browseId != null) Store.isFollowed(item).let { on -> Pill(if (on) "Following" else "Follow", on) { Store.toggleFollow(item) } }
    }) { openFound(item) }
    if (item.isTrack) SwipeRow({ Player.playNext(listOf(item)) }) { Body() } else Body()
}

private fun openFound(item: Item) { if (!Extras.privateSession && Encore.prefs.getBoolean("rememberSearches", true)) Store.noteFound(item); Ui.openOrPlay(item) }

@Composable
private fun Recents(run: (String) -> Unit) = LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
    if (Store.found.isNotEmpty() || Store.searches.isNotEmpty()) item { Header("Recent searches", "Clear") { Store.clearSearches() } }
    items(Store.found) { item -> ItemRow(item, more = false, trailing = { IconTap(Icons.Rounded.Close, "Remove", Look.dim, 18.dp) { Store.forgetFound(item) } }) { Ui.openOrPlay(item) } }
    items(Store.searches) { words ->
        Row(Modifier.fillMaxWidth().tap { run(words) }.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(48.dp).background(Look.surface, RoundedCornerShape(4.dp)), Alignment.Center) { Icon(Icons.Rounded.Search, null, tint = Look.dim) }
            Words(words, 15, modifier = Modifier.weight(1f).padding(start = 12.dp))
            IconTap(Icons.Rounded.Close, "Remove", Look.dim, 18.dp) { Store.forgetSearch(words) }
        }
    }
}

@Composable
private fun Hints(term: String, run: (String) -> Unit) {
    var found by remember { mutableStateOf(Suggestions()) }
    LaunchedEffect(term) { delay(250); runCatching { Music.suggestions(term) }.getOrNull()?.let { found = it } }
    val mine = remember(term, Store.liked, Store.playlists, Downloads.saved) { Rules.find((Store.liked + Store.playlists.flatMap { it.items } + Downloads.saved.map { it.item } + Mixes.recent(Store.history, 200)).distinctBy { it.id }, term).filter { !Downloads.offline || Downloads.contains(it.videoId) }.take(if (Downloads.offline) 60 else 4) }
    val lists = remember(term, Store.playlists, Store.smart) { (Store.playlists.map { it.asItem } + Store.smart.map { it.asItem } + Store.saved + Store.followed).filter { it.matches(term) }.take(3) }
    val tools = shortcuts.filter { it.first.equals(term, true) }
    val link = Rules.link(term)
    val linked = load(term) { link?.let { if (it.isTrack) Music.song(it.videoId!!) ?: it else it } }
    LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
        if (link != null) { item { Header("From the link") }; item { (linked.value ?: link).let { ItemRow(it) { openFound(it) } } } }
        items(tools) { (title, route) -> Row(Modifier.fillMaxWidth().tap { Ui.open(route) }.padding(vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) { Icon(Icons.AutoMirrored.Rounded.ArrowForward, null, tint = Look.accent); Words("Open $title", 15, FontWeight.Medium, modifier = Modifier.padding(start = 12.dp)) } }
        if (mine.isNotEmpty() || lists.isNotEmpty()) item { Header(if (Downloads.offline) "On this phone" else "In your library") }
        items(lists) { ItemRow(it) { openFound(it) } }
        items(mine) { Swiped(it) }
        items(found.queries) { words ->
            Row(Modifier.fillMaxWidth().tap { run(words) }.padding(vertical = 11.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Rounded.Search, null, tint = Look.dim)
                val typed = if (words.startsWith(term, true)) term.length else 0
                Text(buildAnnotatedString { withStyle(SpanStyle(Look.dim)) { append(words.take(typed)) }; append(words.drop(typed)) }, Modifier.weight(1f).padding(horizontal = 12.dp), Color.White, 15.sp)
                Icon(Icons.Rounded.NorthWest, null, Modifier.size(18.dp), Look.dim)
            }
        }
        items(found.items) { ItemRow(it) { openFound(it) } }
    }
}

@Composable
private fun Found(words: String, filter: Filter, pick: (Filter) -> Unit) {
    Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 4.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        for (one in Filter.entries) Pill(one.title, filter == one) { pick(one) }
    }
    if (filter == Filter.All) {
        val all = load(words) { Music.search(words) }
        LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
            val results = all.value
            if (results == null) item { all.problem?.let { Problem(it, all.again) } ?: Loading() }
            else if (results.isEmpty) item { Words("Nothing found.", color = Look.dim, modifier = Modifier.padding(vertical = 30.dp)) }
            results?.top?.let { top -> item { Header("Top result"); TopResult(top) } }
            for ((kind, title) in listOf(Kind.song to "Songs", Kind.artist to "Artists", Kind.album to "Albums", Kind.playlist to "Playlists", Kind.video to "Videos")) {
                val found = results?.rest?.get(kind) ?: continue
                item { Header(title, "Show all") { pick(Filter.entries.first { it.title == title }) } }
                items(found.take(4)) { Swiped(it) }
            }
        }
    } else {
        val some = load(words, filter) { Music.search(words, filter) }
        LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
            items(some.value ?: emptyList()) { Swiped(it) }
            if (some.value == null) item { some.problem?.let { Problem(it, some.again) } ?: Loading() }
            else if (some.value.isEmpty()) item { Words("No matches.", color = Look.dim, modifier = Modifier.padding(vertical = 30.dp)) }
        }
    }
}

@Composable
private fun TopResult(item: Item) = Row(
    Modifier.fillMaxWidth().clip(RoundedCornerShape(8.dp)).background(Hues.tile(hueOf(item.artwork(200), item.title))).tap(hold = { Ui.options = item }) { openFound(item) }.padding(14.dp), verticalAlignment = Alignment.CenterVertically,
) {
    ItemCover(item, 84.dp)
    Column(Modifier.weight(1f).padding(horizontal = 14.dp)) {
        Words(item.title, 19, FontWeight.Bold, lines = 2)
        Words(listOf(kindName(item), if (item.kind == Kind.artist) "" else item.artist).filter { it.isNotEmpty() }.joinToString(" • "), 13, color = Look.onTile)
    }
    if (item.isTrack) PlayCircle(false) { Store.noteFound(item); Player.play(item) }
}

@Composable
private fun Browse() {
    val moods = load { Music.moods() }
    LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
        item {
            Column(Modifier.padding(top = 8.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    BrowseTile("New releases", "FEmusic_new_releases", null, 0xFFDC148C, 64.dp, Modifier.weight(1f))
                    BrowseTile("Charts", "FEmusic_charts", null, 0xFF006450, 64.dp, Modifier.weight(1f))
                }
                Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    Tile("Made for you", SolidColor(Color(0xFF8D67AB)), 64.dp, 56.dp, Store.history.firstOrNull()?.item?.thumbnail, Modifier.weight(1f)) { Ui.open(Route.MadeForYou) }
                    Tile("Your top songs", SolidColor(Color(0xFF1E3264)), 64.dp, 56.dp, Store.liked.firstOrNull()?.thumbnail, Modifier.weight(1f)) { Ui.open(Route.Stats) }
                }
            }
        }
        for (group in moods.value ?: emptyList()) {
            item { Header(group.title) }
            items(group.moods.chunked(2)) { pair ->
                Row(Modifier.padding(bottom = 16.dp), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    for (mood in pair) BrowseTile(mood.title, mood.browseId, mood.params, moodColor(mood.title), 104.dp, Modifier.weight(1f))
                    if (pair.size == 1) Spacer(Modifier.weight(1f))
                }
            }
        }
        if (moods.value == null) item { moods.problem?.let { Problem(it, moods.again) } ?: Loading() }
    }
}

private val moodColors = mapOf(
    "Chill" to 0xFF477D95, "Party" to 0xFFAF2896, "Commute" to 0xFFBA5D07, "Energize" to 0xFFE8115B, "Feel good" to 0xFF608108, "Focus" to 0xFF503750,
    "Romance" to 0xFF8C1932, "Sleep" to 0xFF1E3264, "Workout" to 0xFF777777, "Jazz" to 0xFF0D73EC,
)
private val moodPalette = listOf(0xFF477D95, 0xFFAF2896, 0xFFBA5D07, 0xFFE8115B, 0xFF608108, 0xFF503750, 0xFF8C1932, 0xFF1E3264, 0xFF0D73EC, 0xFF777777, 0xFF148A08, 0xFFA56752)
fun moodColor(title: String): Long = moodColors[title] ?: moodPalette[Hues.band(title, moodPalette.size)]

private val moodCovers = mutableStateMapOf<String, String>()
private val moodTurn = kotlinx.coroutines.sync.Mutex()

@Composable
private fun BrowseTile(title: String, id: String, params: String?, color: Long, height: Dp, modifier: Modifier) {
    val key = "$id|$params"
    LaunchedEffect(key) {
        if (key in moodCovers) return@LaunchedEffect
        // One at a time, each cover on one tile only.
        moodTurn.lock()
        try {
            val covers = runCatching { Music.shelves(id, params) }.getOrNull()?.flatMap { it.items }?.take(12)?.mapNotNull { it.thumbnail } ?: return@LaunchedEffect
            (covers.firstOrNull { it !in moodCovers.values } ?: covers.firstOrNull())?.let { moodCovers[key] = it }
        } finally { moodTurn.unlock() }
    }
    Tile(title, SolidColor(Color(color)), height, if (height > 80.dp) 72.dp else 56.dp, moodCovers[key], modifier) { Ui.open(Route.Browse(title, id, params, color)) }
}
