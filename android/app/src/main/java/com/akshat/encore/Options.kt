package com.akshat.encore

import androidx.activity.compose.BackHandler
import androidx.compose.animation.*
import androidx.compose.animation.core.Animatable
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
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.*
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlinx.coroutines.*

/** The options of a song, list or artist, from its ⋯ or a long press; [at] adds the player's own. */
@Composable
fun Options(item: Item, at: String = "") {
    OptionHead(item, if (item.isTrack) playedLine(item) else null)
    if (at == "mini") {
        if (Player.left == null) {
            OptionRow("Next song", Icons.Rounded.SkipNext) { Player.next() }
            OptionRow("Previous song", Icons.Rounded.SkipPrevious) { Player.skipPrevious() }
        }
        OptionRow("Open queue", Icons.AutoMirrored.Rounded.FormatListBulleted) { Ui.queue = true }
    }
    if (item.isTrack) SongActions(item) else if (item.kind == Kind.artist) ArtistActions(item) else ListActions(item)
    if (at == "player") PlayerActions(item)
}

private fun playedLine(item: Item): String? {
    val plays = Store.history.filter { it.item.videoId == item.videoId }
    if (plays.isEmpty()) return null
    val last = java.time.temporal.ChronoUnit.DAYS.between(Listening.day(plays.first().at), java.time.LocalDate.now())
    return Listening.plays(plays.size) + when (last) { 0L -> " · last today"; 1L -> " · last yesterday"; else -> " · last $last days ago" }
}

@Composable
fun SongActions(item: Item) {
    val playing = item.videoId == Player.now?.videoId
    val liked = Store.isLiked(item.videoId)
    OptionRow(if (liked) "Remove from liked songs" else "Save to liked songs", if (liked) Icons.Rounded.CheckCircle else Icons.Rounded.AddCircleOutline) { if (liked) Store.unlike(setOf(item.videoId!!)) else saveToLikes(item) }
    OptionRow("Add to playlist", Icons.AutoMirrored.Rounded.PlaylistAdd) { Ui.saving = listOf(item) }
    OptionRow("Play next", Icons.AutoMirrored.Rounded.PlaylistPlay, detail = "First in your queue") { Player.playNext(listOf(item)) }
    OptionRow("Add to queue", Icons.AutoMirrored.Rounded.QueueMusic, detail = "After your other additions") { Player.addToQueue(listOf(item)) }
    DownloadRow(item)
    LaterAndShare(item)
    OptionRow("Play", Icons.Rounded.PlayArrow) { Player.play(item) }
    for (mark in Store.bookmarks.filter { it.item.videoId == item.videoId }.take(3)) OptionRow("Play from ${clock(mark.position)}", Icons.Rounded.BookmarkBorder) { if (playing) Player.seek(mark.position) else Player.playAt(item, mark.position) }
    if (item.albumId != null) OptionRow("Go to album", Icons.Rounded.Album) { Ui.open(Route.List(Item(Kind.album, item.album, artist = item.artist, browseId = item.albumId))) }
    GoToArtist(item)
    QueuedLike(item)
    OptionRow("Start radio", Icons.Rounded.Radio) { Player.play(item) }
    val inDial = Store.isInDial(item)
    OptionRow(if (inDial) "Remove from Speed dial" else "Keep in Speed dial", Icons.Rounded.PushPin) {
        Notice.show(if (!Store.toggleDial(item)) "Speed dial already keeps 9 songs. Remove one first." else if (inDial) "Speed dial no longer keeps ${item.title}" else "Kept ${item.title} in Speed dial")
    }
    if (!Downloads.offline) OptionRow("Song credits", Icons.Rounded.RecentActors) { Ui.sheet = { Credits(item) } }
    val hidden = Store.isHidden(item)
    if (!hidden && !Store.isUnsuggested(item) && !Downloads.offline) OptionRow("Grow Discover from this", Icons.Rounded.AutoAwesome) { Encore.scope.launch { Suggest.refresh(lead = item) } }
    OptionGroup("Hide or snooze", Icons.Rounded.PanTool) {
        OptionRow(if (hidden) "Unhide this song" else "Never play this song", if (hidden) Icons.Rounded.Visibility else Icons.Rounded.VisibilityOff) { Store.toggleHidden(item); if (!hidden && playing) Player.skipNext() }
        if (!hidden) {
            val snoozed = Store.snoozedUntil(item) != null
            OptionRow(if (snoozed) "Unsnooze" else "Snooze for 30 days", Icons.Rounded.Snooze) { if (snoozed) Store.unsnooze(item) else { Store.snooze(item); if (playing) Player.skipNext() } }
            val off = Store.isUnsuggested(item)
            OptionRow(if (off) "Suggest this song again" else "Don't suggest this song", if (off) Icons.Rounded.ThumbUp else Icons.Rounded.ThumbDown) { Store.toggleUnsuggested(item); if (!off) Notice.show("Won't suggest ${item.title}", "Undo") { Store.toggleUnsuggested(item) } }
            val kept = Store.isPrivate(item)
            OptionRow(if (kept) "Count its plays again" else "Keep its plays private", if (kept) Icons.Rounded.Visibility else Icons.Rounded.VisibilityOff) { Store.togglePrivate(item); if (!kept) Notice.show("Plays of ${item.title} stay private", "Undo") { Store.togglePrivate(item) } }
        }
        HideArtist(Rules.mainArtist(item), item.artistId)
    }
}

/** Saving with the quick plus: a way back, and a way to the playlists. */
fun saveToLikes(item: Item) {
    if (Store.isLiked(item.videoId)) return
    Store.setLiked(item, true)
    Notice.show("Saved to Liked songs", "Undo", { Ui.saving = listOf(item) }) { Store.setLiked(item, false) }
}

@Composable
private fun GoToArtist(item: Item) {
    if (item.artistId != null) OptionRow("Go to artist", Icons.Rounded.Person) { Ui.open(Route.ArtistPage(Item(Kind.artist, item.artist, browseId = item.artistId))) }
    else if (item.isTrack && item.artist.isNotEmpty()) OptionRow("More by ${item.artist}", Icons.Rounded.Person) { Ui.open(Route.ArtistSongs(item.artist)) }
}

/** The songs waiting by the same artist or from the same album. */
@Composable
private fun QueuedLike(item: Item) {
    val artist = Rules.mainArtist(item)
    val by = if (artist.isEmpty()) emptyList() else Player.queued.filter { Rules.mainArtist(it).equals(artist, true) }
    val from = if (item.album.isEmpty() && item.albumId == null) emptyList() else Player.queued.filter { if (item.albumId != null) it.albumId == item.albumId else it.album.equals(item.album, true) }
    if (by.isEmpty() && from.size < 2) return
    fun drop(songs: List<Item>, end: String) = Player.undoable("Removed ${songs(songs.size)} $end from the queue") { Player.queued = Player.queued.filter { it !in songs } }
    OptionGroup("Remove from queue", Icons.AutoMirrored.Rounded.PlaylistRemove) {
        if (by.isNotEmpty()) OptionRow("${by.size} by $artist", Icons.Rounded.Person) { drop(by, "by $artist") }
        if (from.size > 1) item.album.ifEmpty { "its album" }.let { name -> OptionRow("${from.size} from $name", Icons.Rounded.Album) { drop(from, "from $name") } }
    }
}

@Composable
private fun DownloadRow(item: Item) {
    val id = item.videoId ?: return
    when {
        Downloads.contains(id) -> OptionRow("Remove download", Icons.Rounded.DownloadDone) { Downloads.remove(listOf(id)) }
        Downloads.isQueued(id) -> OptionRow("Cancel download", Icons.Rounded.StopCircle) { Downloads.cancel(listOf(id)) }
        else -> OptionRow("Download", Icons.Rounded.DownloadForOffline) { Downloads.add(listOf(item)) }
    }
}

@Composable
private fun LaterAndShare(item: Item) {
    val context = LocalContext.current
    if (item.kind != Kind.artist) {
        val later = Store.isLater(item)
        OptionRow(if (later) "Remove from Listen later" else "Listen later", Icons.Rounded.Schedule) { Store.toggleLater(item); Notice.show(if (later) "Removed ${item.title} from Listen later" else "Added ${item.title} to Listen later") }
    }
    OptionRow("Share as picture", Icons.Rounded.Image) { Ui.open(Route.Card(item)) }
    if (item.browseId?.startsWith("phone:") == true) return
    OptionRow("Share", Icons.Rounded.IosShare) { context.startActivity(Player.shareLink(item)) }
    OptionRow("QR code", Icons.Rounded.QrCode) { Ui.open(Route.Code(item)) }
}

@Composable
private fun HideArtist(name: String, id: String?) {
    if (name.isEmpty()) return
    val off = Store.isArtistHidden(name, id)
    OptionRow(if (off) "Play $name again" else "Don't play $name", if (off) Icons.Rounded.Person else Icons.Rounded.PersonOff) { Store.toggleHiddenArtist(name, id); if (!off && Player.now?.let { Store.isBlocked(it) } == true) Player.skipNext() }
    if (off) return
    val quiet = Store.isArtistUnsuggested(name, id)
    OptionRow(if (quiet) "Suggest $name again" else "Don't suggest $name", if (quiet) Icons.Rounded.ThumbUp else Icons.Rounded.ThumbDown) { Store.toggleUnsuggestedArtist(name, id); if (!quiet) Notice.show("Won't suggest $name", "Undo") { Store.toggleUnsuggestedArtist(name, id) } }
}

@Composable
private fun ArtistActions(item: Item) {
    HideArtist(item.title, item.browseId)
    PinRow(item)
    LaterAndShare(item)
}

@Composable
fun PinRow(item: Item) {
    if (item.browseId == null) return
    val pinned = Store.isPinned(item)
    if (pinned || Store.pins.size < 20) OptionRow(if (pinned) "Unpin from Library" else "Pin to Library", Icons.Rounded.PushPin) { Store.togglePin(item) }
}

/** All the songs of a list, from the phone or its page. */
fun withSongs(item: Item, use: (List<Item>) -> Unit) {
    Mine.songs(item)?.let { return use(it) }
    Encore.scope.launch {
        val songs = item.browseId?.let { runCatching { Music.collection(it) }.getOrNull()?.tracks }
        when { songs == null -> Notice.show("${item.title} did not load"); songs.isEmpty() -> Notice.show("${item.title} has no songs to play"); else -> use(songs) }
    }
}

@Composable
fun ListActions(item: Item) {
    OptionRow("Play", Icons.Rounded.PlayArrow) { Player.play(item) }
    OptionRow("Shuffle", Icons.Rounded.Shuffle) { withSongs(item) { Player.shuffle(it, item.title, item) } }
    GoToArtist(item)
    QueueRows(item)
    OptionGroup("Add songs to playlist", Icons.AutoMirrored.Rounded.PlaylistAdd) {
        OptionRow("New playlist", Icons.Rounded.Add) { withSongs(item) { Store.create(item.title, it); Notice.show("Made the playlist ${item.title}") } }
        for (list in Store.playlists.filter { it.asItem.browseId != item.browseId }) OptionRow(list.name) { withSongs(item) { Notice.show("Added ${songs(Store.add(list.id, it))} to ${list.name}") } }
    }
    if (item.browseId != Store.LIKED) OptionRow("Like all songs", Icons.Rounded.FavoriteBorder) { withSongs(item) { all -> val count = Store.like(all); Notice.show(if (count == 0) "Every song was already liked" else "Liked ${songs(count)}") } }
    OptionRow("Download", Icons.Rounded.DownloadForOffline) { withSongs(item) { Downloads.add(it, item.title, item) } }
    if (item.browseId != Store.LIKED) PinRow(item)
    LaterAndShare(item)
}

@Composable
fun QueueRows(item: Item) {
    OptionRow("Play next", Icons.AutoMirrored.Rounded.PlaylistPlay) { withSongs(item) { Player.playNext(it) } }
    OptionRow("Add to queue", Icons.AutoMirrored.Rounded.QueueMusic) { withSongs(item) { Player.addToQueue(it) } }
}

@Composable
private fun PlayerActions(item: Item) {
    val context = LocalContext.current
    if (Player.left == null) {
        val at = remember { Player.position }
        OptionRow("Bookmark ${clock(at)}", Icons.Rounded.BookmarkBorder) { Store.bookmark(item, at); Notice.show("Bookmarked ${clock(at)} of ${item.title}") }
        OptionRow("Share from ${clock(at)}", Icons.Rounded.IosShare) { Share.text(context, Share.link(item) + "&t=${at.toInt()}") }
        if (Extras.part != null) OptionRow("Stop repeating the part", Icons.Rounded.Repeat) { Extras.stopPart() } else if (Player.length > 0 && !Player.ad) OptionRow("Repeat a part from ${clock(at)}", Icons.Rounded.Repeat) { Extras.startPart() }
    }
    OptionGroup("Sleep timer", Icons.Rounded.Bedtime) { SleepRows() }
    OptionGroup("Speed: ${speedName(Player.speed)}", Icons.Rounded.Speed) {
        var only by remember { mutableStateOf(Extras.songSpeed(Player.now) != null) }
        for (speed in listOf(0.75f, 1f, 1.25f, 1.5f, 2f)) OptionRow(speedName(speed), on = Player.speed == speed) { Player.changeSpeed(speed, only) }
        OptionRow("Only for this song", Icons.Rounded.MusicNote, only, keep = true) { only = !only; if (only) Extras.keepSpeed(Player.now, Player.speed, true) else { Extras.keepSpeed(Player.now, 1f, false); Player.applySpeed() } }
        var follows by remember { mutableStateOf(Encore.prefs.getBoolean("pitchFollows", false)) }
        OptionRow("Pitch follows speed", Icons.Rounded.GraphicEq, follows, keep = true) { follows = !follows; Encore.prefs.edit().putBoolean("pitchFollows", follows).apply(); Player.applySpeed() }
    }
    OptionRow("Car mode", Icons.Rounded.DirectionsCar) { Ui.full = { CarMode() } }
    OptionRow(if (Extras.privateSession) "End private session" else "Private session", if (Extras.privateSession) Icons.Rounded.Visibility else Icons.Rounded.VisibilityOff) { Extras.privateSession = !Extras.privateSession }
    OptionRow("Show the YouTube Music page", Icons.Rounded.Public) { Ui.player = false; Ui.page = true }
}

private fun speedName(speed: Float) = if (speed == 1f) "Normal" else "${if (speed % 1f == 0f) speed.toInt().toString() else speed.toString()}×"

@Composable
private fun Credits(item: Item) {
    SheetTitle("Song credits")
    Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) { ItemCover(item, 48.dp); Column(Modifier.padding(start = 12.dp)) { Words(item.title, 17, FontWeight.Bold, lines = 2); Words(item.artist, 13, color = Look.dim) } }
    val page = load(item.id) { Music.credits(item.videoId!!) }
    if (page.value == null) { page.problem?.let { Problem("The credits did not load: $it", page.again) } ?: Loading(); return }
    if (page.value.isEmpty()) Words("YouTube Music has no credits for this song.", 16, color = Look.dim, lines = 2, modifier = Modifier.padding(16.dp))
    for ((role, names) in page.value) Column(Modifier.padding(horizontal = 16.dp, vertical = 12.dp), Arrangement.spacedBy(6.dp)) { Words(role, 17, FontWeight.Bold); for (name in names) Words(name, 16, color = Look.dim, lines = 2) }
}

// Lists kept on the phone: their rows in Library, and the choices under their pages' ⋯

/** A phone playlist's row held in Library. */
fun phoneMenu(list: Playlist) = Ui.menu(list.asItem) {
    fun edit(change: (Playlist) -> Playlist) = Store.change(list.id, change)
    OptionRow("Play", Icons.Rounded.PlayArrow) { Player.play(list.asItem) }
    OptionRow("Shuffle", Icons.Rounded.Shuffle) { Player.shuffle(list.items, list.name, list.asItem) }
    OptionRow(if (list.pinned) "Unpin" else "Pin to top", Icons.Rounded.PushPin) { Store.togglePin(list.asItem) }
    OptionGroup("Move to folder", Icons.Rounded.Folder) {
        for (name in Store.folders.filter { it != list.folder }) OptionRow(name, Icons.Rounded.Folder) { edit { it.copy(folder = name) } }
        OptionRow("New folder", Icons.Rounded.CreateNewFolder) { Ui.naming = Ui.Naming("New folder", "", action = "Create") { name -> if (name.isNotBlank()) edit { it.copy(folder = name.trim()) } } }
        if (list.folder != null) OptionRow("Take out of ${list.folder}", Icons.Rounded.FolderOff) { edit { it.copy(folder = null) } }
    }
    OptionRow("Duplicate", Icons.Rounded.ContentCopy) { Store.duplicate(list.id) }
}

@Composable
fun NamingRows(list: Playlist) {
    fun edit(change: (Playlist) -> Playlist) = Store.change(list.id, change)
    OptionRow("Rename", Icons.Rounded.Edit) { Ui.naming = Ui.Naming("Rename playlist", list.name) { name -> if (name.isNotBlank()) edit { it.copy(name = name.trim()) } } }
    OptionRow(if (list.about == null) "Add description" else "Edit description", Icons.AutoMirrored.Rounded.Notes) { describe(list) }
    OptionRow("Choose cover photo", Icons.Rounded.Image) { Files.open(arrayOf("image/*")) { uri -> Files.cover(uri)?.let { cover -> edit { it.copy(cover = cover) } } ?: Notice.show("That picture did not open") } }
    if (list.cover != null) OptionRow("Remove cover photo", Icons.Rounded.HideImage) { edit { it.copy(cover = null) } }
}

fun describe(list: Playlist) { Ui.naming = Ui.Naming("Description", list.about ?: "", "Description", 5, text = "Shown under the playlist's name. Leave it empty to remove it.") { text -> Store.change(list.id) { it.copy(about = text.trim().ifEmpty { null }) } } }

/** A phone playlist's page, its ⋯. */
fun phonePageMenu(list: Playlist) = Ui.menu(list.asItem) {
    val context = LocalContext.current
    val now = Store.playlist(list.id) ?: list
    fun edit(change: (Playlist) -> Playlist) = Store.change(list.id, change)
    NamingRows(now)
    val some = now.items.isNotEmpty()
    OptionRow("Insights", Icons.Rounded.BarChart, enabled = some) { Ui.open(Route.More("Insights", list.asItem.browseId!!)) }
    OptionRow("Start playlist radio", Icons.Rounded.Radio, enabled = some && !Downloads.offline) { radioFrom(now.items, if (now.playsPrivate) "Playlist radio" else "${now.name} radio") }
    OptionRow(if (now.pinned) "Unpin" else "Pin to top of Library", Icons.Rounded.PushPin) { Store.togglePin(now.asItem) }
    OptionRow("Duplicate", Icons.Rounded.ContentCopy) { Store.duplicate(list.id)?.let { Ui.open(Route.Phone(it.id)) } }
    val others = Store.playlists.filter { it.id != list.id }
    if (others.isNotEmpty()) OptionGroup("Combine with", Icons.Rounded.Merge) { for (other in others) OptionRow(other.name) { Store.combine(list.id, other.id)?.let { Ui.open(Route.Phone(it.id)) } } }
    OptionRow("Add new songs at the top", Icons.Rounded.VerticalAlignTop, now.addsToTop, keep = true) { edit { it.copy(addsToTop = !it.addsToTop) } }
    OptionRow("Keep plays private", Icons.Rounded.VisibilityOff, now.playsPrivate, keep = true) { edit { it.copy(playsPrivate = !it.playsPrivate) } }
    OptionRow("Add songs I like here too", Icons.Rounded.FavoriteBorder, now.collectsLikes, keep = true) { edit { it.copy(collectsLikes = !it.collectsLikes) } }
    OptionRow("Share song list", Icons.Rounded.IosShare) { Share.text(context, Rules.text(now.name, now.about, now.items, now.notes)) }
    OptionRow("Share as picture", Icons.Rounded.Image) { Ui.open(Route.Card(now.asItem)) }
    OptionRow("Export as CSV", Icons.Rounded.TableChart) { exportCsv(context, now.name, now.items) }
    val copies = Rules.duplicates(now.items)
    if (copies.isNotEmpty()) OptionRow("Remove ${copies.size} duplicate${if (copies.size == 1) "" else "s"}", Icons.Rounded.FilterList) { val before = now.items; edit { it.copy(items = it.items.filterIndexed { at, _ -> at !in copies }) }; Notice.show("Removed ${copies.size} duplicate${if (copies.size == 1) "" else "s"}", "Undo") { edit { it.copy(items = before) } } }
    OptionRow("Delete playlist", Icons.Rounded.Delete) { Ui.asking = Ui.Asking("Delete ${now.name}?", "Its ${songs(now.items.size)} stay in your liked songs and history. Library → Recently deleted keeps it for 30 days.", "Delete playlist") { Store.delete(list.id); Ui.path.removeAll { it == Route.Phone(list.id) } } }
    ListPlayRows(now.asItem, now.items)
}

/** What ends the ⋯ of Liked songs and phone playlists. */
@Composable
fun ListPlayRows(item: Item, items: List<Item>) {
    if (items.isEmpty()) return
    val smart = Player.fromList?.listKey == item.listKey && Player.suggested.isNotEmpty()
    OptionRow("Smart shuffle", Icons.Rounded.AutoAwesome, smart) { Player.smartShuffle(items, item.title, item) }
    OptionRow("Play next", Icons.AutoMirrored.Rounded.PlaylistPlay) { Player.playNext(items) }
    OptionRow("Add to queue", Icons.AutoMirrored.Rounded.QueueMusic) { Player.addToQueue(items) }
}

fun exportCsv(context: android.content.Context, name: String, items: List<Item>) = Share.file(context, "${name.replace(Regex("[^\\p{L}\\p{N} ]"), "").trim().ifEmpty { "Playlist" }}.csv", "text/csv", Rules.toCsv(items))

/** Play or shuffle the songs by an artist played most here. */
@Composable
fun TopSongRows(name: String, id: String?) {
    val top = remember(name, id, Store.history) { Store.playable(Listening.own(name, id).songs.map { it.first }.filter { it.videoId != null }) }
    if (top.isEmpty()) return
    OptionRow("Play your top ${top.size}", Icons.Rounded.PlayArrow) { Player.play(top, 0, "Your top songs: $name") }
    OptionRow("Shuffle them", Icons.Rounded.Shuffle) { Player.shuffle(top, "Your top songs: $name") }
}

/** Songs of the lists kept on the phone. */
object Mine {
    fun songs(item: Item): List<Item>? = songs(item.browseId)
    fun songs(id: String?): List<Item>? = when {
        id == Store.LIKED -> Store.liked
        id?.startsWith("phone:smart:") == true -> Store.smartOf(id)?.let { songs(it) }
        else -> Store.ofList(id)?.items
    }
    fun songs(smart: Smart): List<Item> = Store.playable(Rules.songs(smart, Store.liked, Store.playlists, Store.history, Store.skips) { Downloads.contains(it) })
    fun name(id: String?): String = when { id == Store.LIKED -> "Liked songs"; else -> Store.smartOf(id)?.name ?: Store.ofList(id)?.name ?: "Playlist" }
    fun item(id: String?): Item? = if (id == Store.LIKED) Store.likedList else Store.smartOf(id)?.asItem ?: Store.ofList(id)?.asItem
}

object Seeds { fun spread(items: List<Item>): List<Item> = items.filter { it.videoId != null }.let { all -> if (all.size <= 3) all else listOf(0, all.size / 3, all.size * 2 / 3).map { (all.drop(it).take(all.size / 3 + 1)).random() }.distinctBy { it.videoId } } }
