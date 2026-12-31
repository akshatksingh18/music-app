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

private enum class Part(val title: String) { All("All"), Playlists("Playlists"), Albums("Albums"), Artists("Artists"), Songs("Songs"), Downloaded("Downloaded") }

/** Your Library: Liked songs, playlists, albums and artists, as rows or covers. */
@Composable
fun LibraryPage() {
    var part by rememberSaveable { mutableStateOf(Part.All) }
    var made by rememberSaveable { mutableStateOf<String?>(null) }
    var folder by rememberSaveable { mutableStateOf<String?>(null) }
    var sort by remember { mutableStateOf(Encore.prefs.getString("librarySort", "Recents")!!) }
    var grid by remember { mutableStateOf(Encore.prefs.getBoolean("libraryGrid", false)) }
    var find by rememberSaveable { mutableStateOf<String?>(null) }
    val account = load(Player.loggedIn) { if (Player.loggedIn) Music.accountLists() else emptyList() }
    val list = rememberLazyListState()
    LaunchedEffect(Ui.retaps[Tab.Library]) { if ((Ui.retaps[Tab.Library] ?: 0) > 0) { part = Part.All; folder = null; made = null; list.animateScrollToItem(0) } }
    BackHandler(folder != null) { folder = null }
    val words = find?.trim() ?: ""
    val own = Store.playlists.filter { folder == null && (it.folder == null || words.isNotEmpty() || part == Part.Downloaded) || it.folder == folder && folder != null }.map { it.asItem }
    val mine = own + if (folder == null) Store.smart.map { it.asItem } else emptyList()
    val others = if (folder != null) emptyList() else Store.saved + (account.value ?: emptyList()) + Store.followed
    val everything = (mine + others).distinctBy { it.listKey }
    val shown = everything.filter {
        val onPhone = it.browseId?.startsWith("phone:") == true
        when (part) {
            Part.All -> true; Part.Playlists -> it.kind == Kind.playlist && (made == null || onPhone == (made == "By you")); Part.Albums -> it.kind == Kind.album; Part.Artists -> it.kind == Kind.artist
            Part.Songs -> false; Part.Downloaded -> Mine.songs(it)?.any { song -> Downloads.contains(song.videoId) } == true
        }
    }.let { all ->
        val played = Store.recentLists.map { it.listKey }
        when (sort) {
            "By name" -> all.sortedBy { Item.plain(it.title) }
            "By creator" -> all.sortedWith(compareBy({ if (it.browseId?.startsWith("phone:") == true) 0 else 1 }, { Item.plain(it.artist.ifEmpty { it.subtitle }) }, { Item.plain(it.title) }))
            else -> all.sortedBy { played.indexOf(it.listKey).let { at -> if (at < 0) 99 else at } }
        }
    }.sortedBy { if (Store.isPinned(it)) 0 else 1 }.let { all -> if (words.isEmpty()) all else Rules.find(all, words) }
    val withLiked = if (folder == null && (part == Part.All || part == Part.Playlists && made != "By YouTube Music") && words.isEmpty()) listOf(Store.likedList) + shown else shown
    val folders = if (folder == null && words.isEmpty() && (part == Part.All || part == Part.Playlists && made != "By YouTube Music")) Store.folders else emptyList()
    Column(Modifier.fillMaxSize().pullsDrawer().statusBarsPadding()) {
        Row(Modifier.padding(start = if (folder == null) 16.dp else 4.dp, end = 4.dp).height(48.dp), verticalAlignment = Alignment.CenterVertically) {
            if (folder == null) MenuButton() else IconTap(Icons.AutoMirrored.Rounded.ArrowBack, "Back") { folder = null }
            Words(folder ?: "Your Library", 24, FontWeight.Bold, modifier = Modifier.weight(1f))
            folder?.let { name -> IconTap(Icons.Rounded.MoreHoriz, "Folder options") { folderOptions(name) { folder = it } } }
            IconTap(if (find == null) Icons.Rounded.Search else Icons.Rounded.Close, "Search your library") { find = if (find == null) "" else null }
            if (folder == null) IconTap(Icons.Rounded.Add, "Add") { Ui.create = true }
        }
        if (folder == null) Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (part != Part.All) Box(Modifier.size(32.dp).clip(CircleShape).background(Look.chip).clickable(onClickLabel = "Clear filter") { part = Part.All; made = null }, Alignment.Center) { Icon(Icons.Rounded.Close, "Clear filter", Modifier.size(16.dp), Color.White) }
            for (one in Part.entries.filter { it != Part.All && (part == Part.All || part == it) }) Pill(one.title, part == one) { part = if (part == one) Part.All else one; made = null }
            if (part == Part.Playlists) for (who in listOf("By you", "By YouTube Music")) if (made == null || made == who) Pill(who, made == who) { made = if (made == who) null else who }
        }
        find?.let { FindField("Find in your library", it) { words -> find = words } }
        if (part == Part.Songs) return@Column SongList(remember(words, Store.liked) { Rules.find(Store.liked, words) }, "Liked songs", Store.likedList, "Songs you like show here.")
        val columns = 3
        LazyColumn(state = list, contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = dockSpace)) {
            item {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Row(Modifier.weight(1f).tap { Ui.choose("Sort by", listOf("Recents", "By name", "By creator").map { one -> Ui.Choice(one, on = sort == one) { sort = one; Encore.prefs.edit().putString("librarySort", one).apply() } }) }, verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Rounded.SwapVert, null, Modifier.size(18.dp), Color.White)
                        Words(sort, 13, FontWeight.Medium, modifier = Modifier.padding(start = 6.dp))
                    }
                    IconTap(if (grid) Icons.AutoMirrored.Rounded.List else Icons.Rounded.GridView, if (grid) "List view" else "Grid view", size = 20.dp) { grid = !grid; Encore.prefs.edit().putBoolean("libraryGrid", grid).apply() }
                }
            }
            items(folders) { name ->
                Row(Modifier.fillMaxWidth().tap(hold = { folderOptions(name) { folder = it } }) { folder = name }.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(64.dp).background(Look.surface, RoundedCornerShape(4.dp)), Alignment.Center) { Icon(Icons.Rounded.Folder, null, Modifier.size(28.dp), Look.dim) }
                    val count = Store.playlists.count { it.folder == name }
                    Column(Modifier.padding(start = 12.dp)) { Words(name, 16); Words("Folder • ${if (count == 1) "1 playlist" else "$count playlists"}", 13, color = Look.dim) }
                }
            }
            if (grid) items(withLiked.chunked(columns)) { row ->
                BoxWithConstraints(Modifier.padding(bottom = 16.dp)) {
                    val side = (maxWidth - 24.dp) / columns
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) { for (item in row) ItemCard(item, side) { Ui.openOrPlay(item) } }
                }
            } else items(withLiked, key = { it.listKey }) { LibraryRow(it) }
            if (withLiked.isEmpty() && folders.isEmpty() && words.isEmpty()) item { Empty("Nothing here yet. Save albums and playlists, or follow artists, to keep them here.") }
            if (words.isNotEmpty()) songsFound(words)
            if (words.isEmpty() && part == Part.Artists) item {
                val top = remember(Store.history) { Listening.byArtist(Store.history).take(12) }
                if (top.isNotEmpty()) { Column { Header("Played most"); Side(top) { (name, plays) -> ArtistCircle(name, plays) } } }
            }
        }
    }
}

/** Songs of the library by their own words, then by words of their kept lyrics. */
private fun LazyListScope.songsFound(words: String) {
    val songs = (Store.liked + Store.playlists.flatMap { it.items } + Downloads.saved.map { it.item } + Mixes.recent(Store.history, 300)).filter { it.isTrack }.distinctBy { it.id }
    val found = Rules.find(songs, words).take(30)
    if (found.isNotEmpty()) { item { Header("Songs") }; items(found) { song -> ItemRow(song) { Player.play(song, "Your Library") } } }
    val sung = songs.asSequence().filter { it !in found }.filter { song -> LyricsKept.text(song.videoId!!)?.let { Rules.sings(it, words) } == true }.take(20).toList()
    if (sung.isNotEmpty()) { item { Header("In the lyrics") }; items(sung) { song -> ItemRow(song) { Player.play(song, "Your Library") } } }
    if (found.isEmpty() && sung.isEmpty()) item { Empty("No songs match.") }
}

private fun folderOptions(name: String, rename: (String?) -> Unit) {
    // As one list, without the playlists whose plays are private.
    val songs = Store.playlists.filter { it.folder == name && !it.playsPrivate }.flatMap { it.items }.distinctBy { it.videoId }
    Ui.choose(name, listOf(
        Ui.Choice("Play", Icons.Rounded.PlayArrow) { Player.play(songs, 0, name) }, Ui.Choice("Shuffle", Icons.Rounded.Shuffle) { Player.shuffle(songs, name) }, Ui.Choice("Download", Icons.Rounded.Download) { Downloads.add(songs, name) },
        Ui.Choice("Rename folder", Icons.Rounded.Edit) { Ui.naming = Ui.Naming("Rename folder", name) { new -> if (new.isNotBlank()) { Store.renameFolder(name, new); rename(new.trim()) } } },
        Ui.Choice("Remove folder", Icons.Rounded.FolderOff) { Store.renameFolder(name, null); rename(null); Notice.show("Its playlists stay in Your Library") },
    ))
}

@Composable
private fun LibraryRow(item: Item) = Row(Modifier.fillMaxWidth().tap(hold = { Ui.options = item }) { Ui.openOrPlay(item) }.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
    ItemCover(item, 64.dp)
    Column(Modifier.padding(start = 12.dp)) {
        Words(item.title, 16, color = if (isNow(item)) Look.accent else Color.White)
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (Mine.songs(item)?.let { songs -> songs.isNotEmpty() && songs.all { Downloads.contains(it.videoId) } } == true) Icon(Icons.Rounded.DownloadDone, "Downloaded", Modifier.padding(end = 4.dp).size(14.dp), Look.accent)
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
