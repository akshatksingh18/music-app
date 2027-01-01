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

/** A list with songs on this phone. [whole] when all of it is meant to be here; [tags] when only the songs' own album names group it. */
class OfflineGroup(val item: Item, val songs: List<Item>, val whole: Boolean = true, val tags: Boolean = false) {
    val ready: List<Item> get() = songs.filter { Downloads.contains(it.videoId) }
    val done: Boolean get() = whole && songs.isNotEmpty() && songs.all { Downloads.contains(it.videoId) }
}

fun offlineGroups(): List<OfflineGroup> {
    val own = listOf(OfflineGroup(Store.likedList, Store.liked)) + Store.ordered.map { OfflineGroup(it.asItem, it.items) }
    val again = if (Encore.prefs.getBoolean("smartDownloads", false)) Mixes.all(Store.history, emptyList()).firstOrNull { it.title == "On repeat" }?.items else null
    val lists = own + listOfNotNull(again?.let { OfflineGroup(Item(Kind.playlist, "On repeat", browseId = "phone:repeat"), it) }) +
        Downloads.lists.filter { Mine.songs(it.item) == null }.map { OfflineGroup(it.item, it.songs) }
    val held = Downloads.lists.filter { it.item.kind == Kind.album }.flatMap { it.songs }.map { it.videoId }.toSet()
    val albums = Downloads.saved.map { it.item }.filter { it.album.isNotBlank() && it.videoId !in held }.groupBy { Item.plain(it.album) + "|" + Item.plain(Rules.mainArtist(it)) }.filter { it.value.size > 1 }
        .map { (key, songs) -> OfflineGroup(Item(Kind.album, songs[0].album, artist = songs[0].artist, thumbnail = songs[0].thumbnail, browseId = "tags:$key"), songs, whole = false, tags = true) }
    return (lists + albums).filter { it.ready.isNotEmpty() }
}

@Composable
fun rememberOffline(): List<OfflineGroup> = remember(Downloads.saved, Downloads.lists, Store.liked, Store.playlists, Store.history) { offlineGroups() }

/** What is on the phone by list, in the four groups it can be in. */
fun LazyListScope.offlineLists(groups: List<OfflineGroup>, find: String = "", grid: Boolean = false) {
    val found = groups.filter { it.item.title.contains(find.trim(), true) }
    for ((title, part) in listOf("Partly downloaded" to found.filter { it.whole && !it.done }, "Ready offline" to found.filter { it.done }, "Saved tracks from lists" to found.filter { !it.whole && !it.tags }, "Songs by album" to found.filter { it.tags })) {
        if (part.isEmpty()) continue
        item { Header(title) }
        entries(part, grid) { group, side -> OfflineEntry(group, side) }
    }
}

@Composable
private fun OfflineEntry(group: OfflineGroup, side: Dp?) {
    val line = (if (group.item.kind == Kind.album) "Album · " else "Playlist · ") + if (group.whole) "${group.ready.size} of ${group.songs.size} ready" else "${group.ready.size} saved"
    LibraryEntry(group.item.title, line, side, playing = isNow(group.item), cover = { size -> if (group.item.browseId == Store.LIKED) ItemCover(group.item, size, 5.dp) else Cover(group.ready.first().thumbnail, size, 5.dp) }) { Ui.open(Route.More("Offline list", group.item.listKey)) }
}

/** Only the songs of a list that are on this phone, so it always plays. */
@Composable
fun OfflinePage(key: String) {
    val group = rememberOffline().firstOrNull { it.item.listKey == key }
    Titled(group?.item?.title ?: "Downloads") {
        if (group == null) { Nothing(Icons.Outlined.DownloadForOffline, "Nothing downloaded", "None of its songs are on this phone now."); return@Titled }
        val item = group.item; val ready = group.ready
        val source = item.takeIf { it.browseId?.startsWith("phone:") == true && it.browseId != "phone:repeat" }
        Scrolled {
            if (group.whole) item { Words("${ready.size} of ${group.songs.size} ready", 16, color = Look.dim, modifier = Modifier.padding(vertical = 10.dp)) }
            val full = if (Store.ofList(item.browseId) != null) "Open full playlist" else if (item.browseId == Store.LIKED) "Open Liked songs" else if (!Downloads.offline && !group.tags && item.browseId != "phone:repeat") "Open full list" else null
            if (full != null) item { Words(full, 16, color = Look.accent, modifier = Modifier.tap { Ui.openOrPlay(item) }.padding(vertical = 10.dp)) }
            item { Row(Modifier.padding(vertical = 8.dp), Arrangement.spacedBy(12.dp)) { Solid("Play") { Player.play(Store.playable(ready), 0, item.title, source) }; Soft("Shuffle") { Player.shuffle(Store.playable(ready), item.title, source) } } }
            itemsIndexed(ready) { at, song -> SwipeRow(queueSwipes(song)) { ItemRow(song, seconds = true) { Player.play(ready, at, item.title, source) } } }
        }
    }
}
