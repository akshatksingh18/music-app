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
        if (sent.isNotEmpty() && remembers()) Store.noteSearch(sent)
    }
    fun close() { text = ""; sent = ""; searching = false; focuses.clearFocus() }
    BackHandler(searching) { close() }
    LaunchedEffect(Ui.retaps[Tab.Search]) { if ((Ui.retaps[Tab.Search] ?: 0) > 0) { text = ""; sent = ""; searching = true; delay(50); runCatching { focus.requestFocus() } } }
    Column(Modifier.fillMaxSize().pullsDrawer().statusBarsPadding()) {
        if (!searching) Row(Modifier.padding(start = 16.dp).height(48.dp), verticalAlignment = Alignment.CenterVertically) { MenuButton(); Words("Search", 24, FontWeight.Bold) }
        val ink = if (searching) Color.White else Color.Black
        Row(Modifier.padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.weight(1f).height(if (searching) 40.dp else 48.dp).background(if (searching) Look.raised else Color.White, RoundedCornerShape(if (searching) 20.dp else 6.dp)).pointerInput(Unit) { detectTapGestures { focus.requestFocus() } }.padding(start = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Rounded.Search, null, Modifier.size(22.dp), ink)
                Box(Modifier.weight(1f).padding(horizontal = 8.dp)) {
                    if (text.isEmpty()) Words("What do you want to listen to?", 15, FontWeight.Medium, ink.copy(alpha = 0.6f))
                    BasicTextField(
                        text, { text = it; if (it.trim() != sent) { sent = ""; filter = Filter.All } }, Modifier.fillMaxWidth().semantics { contentDescription = "What do you want to listen to?" }.focusRequester(focus).onFocusChanged { if (it.isFocused) searching = true },
                        singleLine = true, textStyle = TextStyle(ink, 15.sp, FontWeight.Medium), cursorBrush = SolidColor(Look.accent),
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search), keyboardActions = KeyboardActions(onSearch = { run(text) }),
                    )
                }
                if (text.isNotEmpty()) IconTap(Icons.Rounded.Cancel, "Clear", ink.copy(alpha = 0.7f), 20.dp, 40.dp) { text = ""; sent = ""; runCatching { focus.requestFocus() } }
            }
            if (searching) Words("Cancel", 15, modifier = Modifier.tap { close() }.padding(start = 12.dp, top = 10.dp, bottom = 10.dp))
        }
        when {
            term.isEmpty() && (!searching || Store.found.isEmpty() && Store.searches.isEmpty()) -> Browse()
            term.isEmpty() -> Recents { run(it) }
            Rules.link(term) != null -> Linked(term)
            sent != term || Downloads.offline -> Hints(term) { run(it) }
            else -> Found(sent, filter) { filter = it }
        }
    }
}

private fun remembers() = !Extras.privateSession && Encore.prefs.getBoolean("rememberSearches", true)
private fun openFound(item: Item) { if (remembers()) Store.noteFound(item); Ui.openOrPlay(item) }

/** Pages and settings found by their exact name or another word for it. */
private class Shortcut(val title: String, val icon: androidx.compose.ui.graphics.vector.ImageVector, val route: Route, vararg val names: String)
private val shortcuts = listOf(
    Shortcut("Downloads", Icons.Rounded.DownloadForOffline, Route.More("Downloads"), "download", "downloads", "saved downloads"), Shortcut("Bookmarks", Icons.Rounded.Bookmark, Route.More("Bookmarks"), "bookmark", "bookmarks", "moments"),
    Shortcut("Your stats", Icons.Rounded.BarChart, Route.Stats, "your stats", "stats", "statistics"), Shortcut("Listen later", Icons.Rounded.Schedule, Route.Later, "listen later"),
    Shortcut("Lyrics settings", Icons.Rounded.Lyrics, Route.More("Settings", "find:lyrics"), "lyrics", "lyrics settings", "lrclib"), Shortcut("Backup & restore", Icons.Rounded.CloudQueue, Route.More("Settings", "Backup & restore"), "backup", "back up", "restore", "backup & restore"),
    Shortcut("Private session", Icons.Rounded.Lock, Route.More("Settings", "find:private"), "private", "private session"), Shortcut("Offline mode", Icons.Rounded.DownloadForOffline, Route.More("Settings", "find:offline"), "offline", "offline mode"),
)

@Composable
private fun Opens(title: String, icon: androidx.compose.ui.graphics.vector.ImageVector, open: () -> Unit) = Row(Modifier.padding(vertical = 8.dp).fillMaxWidth().height(48.dp).clip(RoundedCornerShape(9.dp)).background(Look.surface).tap(action = open).padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically) {
    Icon(icon, null, tint = Look.accent); Words(title, 15, FontWeight.Bold, modifier = Modifier.weight(1f).padding(horizontal = 12.dp)); Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = Look.dim)
}

/** A YouTube Music link typed or pasted. */
@Composable
private fun Linked(term: String) = LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
    val link = Rules.link(term) ?: return@LazyColumn
    item { Header("From your link") }
    item {
        if (!link.isTrack) { Opens("Open this ${link.kind.name}", Icons.Rounded.Link) { Ui.openOrPlay(link) }; return@item }
        val song = load(term) { Music.song(link.videoId!!) ?: throw NoSong() }
        song.value?.let { ItemRow(it, seconds = true) { openFound(it) } } ?: song.problem?.let { Problem(if (it == NoSong.TEXT) it else "The link did not load: $it", song.again) } ?: Loading()
    }
}
private class NoSong : Exception(TEXT) { companion object { const val TEXT = "YouTube Music has no song at this link." } }

@Composable
private fun Recents(run: (String) -> Unit) = LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
    item { Header("Recent searches", "Clear") { Store.clearSearches() } }
    items(Store.found) { item -> ItemRow(item, more = false, kind = true, trailing = { IconTap(Icons.Rounded.Close, "Remove ${item.title}", Look.dim, 18.dp) { Store.forgetFound(item) } }) { Ui.openOrPlay(item) } }
    items(Store.searches) { words ->
        Row(Modifier.fillMaxWidth().tap(hold = { Ui.choose(words, listOf(Ui.Choice("Remove from recent searches", Icons.Rounded.RemoveCircleOutline) { Store.forgetSearch(words) })) }) { run(words) }.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(48.dp).background(Look.surface, RoundedCornerShape(4.dp)), Alignment.Center) { Icon(Icons.Rounded.Search, null, tint = Look.dim) }
            Words(words, 16, modifier = Modifier.weight(1f).padding(start = 12.dp))
            IconTap(Icons.Rounded.Close, "Remove $words", Look.dim, 18.dp) { Store.forgetSearch(words) }
        }
    }
}

/** What the library holds of a search: lists by name, then songs. */
private class Held(val lists: List<Playlist>, val smart: List<Smart>, val kept: List<Item>, val songs: List<Item>) { val isEmpty: Boolean get() = lists.isEmpty() && smart.isEmpty() && kept.isEmpty() && songs.isEmpty() }

@Composable
private fun inLibrary(term: String): Held = remember(term, Store.liked, Store.playlists, Store.smart, Store.saved, Downloads.saved, Downloads.offline) {
    val all = (Store.liked + Store.playlists.flatMap { it.items } + Downloads.saved.map { it.item } + Mixes.recent(Store.history, 200)).distinctBy { it.id }
    Held(Store.playlists.filter { it.name.contains(term, true) }.take(3), Store.smart.filter { it.name.contains(term, true) }.take(3), Store.saved.filter { it.matches(term) }.take(3), Rules.find(all, term).filter { !Downloads.offline || Downloads.contains(it.videoId) })
}

private fun LazyListScope.library(mine: Held, term: String, few: Boolean) {
    if (mine.isEmpty) return
    item { Header("In your library") }
    items(mine.lists) { PhoneEntry(it, line = "Your playlist · ${songs(it.items.size)}") }
    items(mine.smart) { SmartEntry(it) }
    items(mine.kept) { SavedEntry(it) }
    itemsIndexed(if (few) mine.songs.take(4) else mine.songs.take(100)) { at, song -> SwipeRow(queueSwipes(song)) { ItemRow(song, seconds = true) { Player.play(mine.songs, at, "Your library: $term") } } }
}

@Composable
private fun Hints(term: String, run: (String) -> Unit) {
    var found by remember { mutableStateOf(Suggestions()) }
    LaunchedEffect(term) { delay(250); if (!Downloads.offline) runCatching { Music.suggestions(term) }.getOrNull()?.let { found = it } }
    val mine = inLibrary(term)
    LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
        shortcuts.firstOrNull { one -> one.names.any { it.equals(term, true) } }?.let { one -> item { Opens(one.title, one.icon) { Ui.open(one.route) } } }
        if (Downloads.offline) {
            item { Words("Only music on this phone is available.", 15, color = Look.dim, modifier = Modifier.padding(vertical = 10.dp)) }
            if (mine.isEmpty) item { Column(Modifier.padding(vertical = 20.dp), Arrangement.spacedBy(14.dp)) { Words("No local matches. Try a different title or artist.", 16, color = Look.dim, lines = 2); Solid("Browse downloads") { Ui.open(Route.More("Downloads")) } } }
        }
        library(mine, term, !Downloads.offline)
        if (Downloads.offline) return@LazyColumn
        items(found.queries) { words ->
            Row(Modifier.fillMaxWidth().tap { run(words) }.padding(vertical = 9.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Rounded.Search, null, tint = Look.dim)
                val typed = if (words.startsWith(term, true)) term.length else 0
                Text(buildAnnotatedString { withStyle(SpanStyle(Look.dim)) { append(words.take(typed)) }; append(words.drop(typed)) }, Modifier.weight(1f).padding(horizontal = 12.dp), Color.White, 16.sp)
                Icon(Icons.Rounded.NorthWest, null, Modifier.size(18.dp), Look.dim)
            }
        }
        items(found.items) { ItemRow(it, kind = true) { openFound(it) } }
    }
}

/** One result; a song has the plus that keeps it, and pulled right it is queued. */
@Composable
private fun Result(item: Item, kind: Boolean = true, play: () -> Unit = { openFound(item) }) {
    if (!item.isTrack) return ItemRow(item, kind = kind, trailing = { if (item.kind == Kind.artist && item.browseId != null) FollowChip(item) }, action = play)
    val liked = Store.isLiked(item.videoId)
    SwipeRow(queueSwipes(item)) { ItemRow(item, kind = kind, trailing = { IconTap(if (liked) Icons.Rounded.CheckCircle else Icons.Rounded.AddCircleOutline, if (liked) "Saved: ${item.title}" else "Save ${item.title}", if (liked) Look.accent else Look.dim, 22.dp, 40.dp) { Store.setLiked(item, !liked) } }, action = play) }
}

@Composable
private fun Found(words: String, filter: Filter, pick: (Filter) -> Unit) {
    Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 4.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        for (one in listOf(Filter.Artists, Filter.Songs, Filter.Playlists, Filter.Albums, Filter.Videos)) if (one == filter) PickedPill(one.title) { pick(Filter.All) } else Pill(one.title, false) { pick(one) }
    }
    val mine = inLibrary(words)
    if (filter == Filter.All) {
        val all = load(words) { Music.search(words) }
        val results = all.value
        val own = mine.songs.take(4).map { it.videoId }.toSet()
        LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
            library(mine, words, true)
            if (results == null) { item { all.problem?.let { Problem("Search did not work: $it", all.again) } ?: Loading() }; return@LazyColumn }
            if (results.isEmpty) { item { Words("Nothing found.", 16, color = Look.dim, modifier = Modifier.padding(vertical = 30.dp)) }; return@LazyColumn }
            if (!mine.isEmpty) item { Header("From YouTube Music") }
            fun part(kind: Kind) = results.rest[kind] ?: emptyList()
            val artist = results.top?.takeIf { it.kind == Kind.artist }
            if (artist != null) {
                item { Result(artist) }
                val with = part(Kind.playlist)
                if (with.isNotEmpty()) item { Column { Header("Featuring ${artist.title}"); Side(with) { ItemCard(it, 113.dp, false) { openFound(it) } } } }
            }
            val rest = listOfNotNull(results.top.takeIf { artist == null }) + part(Kind.song).take(4) + part(Kind.album).take(3) + part(Kind.song).drop(4) + part(Kind.video).take(3) +
                (if (artist == null) part(Kind.playlist).take(3) else emptyList()) + part(Kind.album).drop(3).take(3) + part(Kind.artist).filter { it.id != artist?.id }.take(3)
            items(rest.filter { !it.isTrack || it.videoId !in own }.distinctBy { it.id }) { Result(it) }
        }
    } else {
        val some = load(words, filter) { Music.search(words, filter) }
        val found = some.value
        LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
            itemsIndexed(found ?: emptyList()) { at, item -> Result(item, false) { if (item.isTrack) { if (remembers()) Store.noteFound(item); Player.play(found!!, at, "Search: $words") } else openFound(item) } }
            if (found == null) item { some.problem?.let { Problem("Search did not work: $it", some.again) } ?: Loading() }
            else if (found.isEmpty()) item { Words("No matches.", 16, color = Look.dim, modifier = Modifier.padding(vertical = 30.dp)) }
        }
    }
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
