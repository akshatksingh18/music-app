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

/** The dots of a song, list or artist. */
@Composable
fun Options(item: Item) {
    val context = LocalContext.current
    fun act(run: () -> Unit) { Ui.options = null; run() }
    Row(Modifier.padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        ItemCover(item, 48.dp)
        Column(Modifier.padding(start = 12.dp)) {
            Words(item.title, 16, FontWeight.Medium)
            Words(if (item.isTrack) listOf(item.artist, item.album).filter { it.isNotEmpty() }.joinToString(" • ") else item.subtitle, 13, color = Look.dim)
            if (item.isTrack) playedLine(item)?.let { Words(it, 13, color = Look.dim) }
        }
    }
    Line()
    if (item.isTrack) SongOptions(item, ::act) else ListOptions(item, ::act)
    if (item.browseId?.startsWith("phone:") != true) {
        if (!item.isTrack) OptionRow(if (Store.isLater(item)) "Remove from Listen later" else "Listen later", Icons.Rounded.Schedule) { act { Store.toggleLater(item) } }
        OptionRow("Share", Icons.Rounded.Share) { act { Ui.choose("Share ${item.title}", listOf(
            Ui.Choice("Link", Icons.Rounded.Link) { context.startActivity(Player.shareLink(item)) },
            Ui.Choice("Picture card", Icons.Rounded.Image) { Share.picture(context, item.title) { Share.card(item, emptyList(), item.title, item.artist.ifEmpty { item.subtitle }, item.artwork(200)?.let { Pictures.hue(it) } ?: Hues.named(item.title)) } },
            Ui.Choice("Code to scan", Icons.Rounded.QrCode) { Ui.full = { CodePage(item) } },
        )) } }
    }
}

private fun playedLine(item: Item): String? {
    val plays = Store.history.filter { it.item.videoId == item.videoId }
    val old = (Store.months + Store.spotifyMonths).sumOf { month -> month.songs.firstOrNull { it.first.videoId == item.videoId }?.second ?: 0 }
    val count = plays.size + old
    if (count == 0) return null
    val last = plays.firstOrNull()?.at?.let { java.time.temporal.ChronoUnit.DAYS.between(it.atZone(java.time.ZoneId.systemDefault()).toLocalDate(), java.time.LocalDate.now()) }
    return (if (count == 1) "1 play" else "$count plays") + when (last) { null -> ""; 0L -> " · last today"; 1L -> " · last yesterday"; else -> " · last $last days ago" }
}

@Composable
private fun SongOptions(item: Item, act: (() -> Unit) -> Unit) {
    val playing = item.videoId == Player.now?.videoId
    val liked = Store.isLiked(item.videoId)
    OptionRow(if (liked) "Remove from Liked songs" else "Save to Liked songs", if (liked) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder) { act { if (liked) Store.unlike(setOf(item.videoId!!)) else { Store.setLiked(item, true); Notice.show("Added to Liked songs") } } }
    OptionRow("Add to playlist", Icons.Rounded.AddCircleOutline) { act { Ui.saving = listOf(item) } }
    val here = (Ui.path.lastOrNull() as? Route.Phone)?.let { Store.playlist(it.id) }?.takeIf { list -> !Ui.player && list.items.any { it.videoId == item.videoId } }
    if (here != null) {
        OptionRow("Remove from this playlist", Icons.Rounded.RemoveCircleOutline) { act { Store.removeFrom(here.id, setOf(item.videoId!!)) } }
        OptionRow(if (here.notes[item.videoId] == null) "Add a note" else "Edit the note", Icons.Rounded.EditNote) { act { Ui.naming = Ui.Naming("Note for ${item.title}", here.notes[item.videoId] ?: "", "Note", 4) { text -> Store.change(here.id) { it.copy(notes = if (text.isBlank()) it.notes - item.videoId!! else it.notes + (item.videoId!! to text.trim())) } } } }
    }
    if (!playing) { OptionRow("Play next", Icons.AutoMirrored.Rounded.PlaylistPlay) { act { Player.playNext(listOf(item)) } }; OptionRow("Add to queue", Icons.AutoMirrored.Rounded.QueueMusic) { act { Player.addToQueue(listOf(item)) } } }
    DownloadRow(listOf(item), act)
    OptionRow("Go to song radio", Icons.Rounded.Radio) { act { Player.play(item) } }
    if (item.albumId != null) OptionRow("Go to album", Icons.Rounded.Album) { act { Ui.open(Route.List(Item(Kind.album, item.album, artist = item.artist, browseId = item.albumId))) } }
    if (item.artist.isNotEmpty()) OptionRow("Go to artist", Icons.Rounded.Person) { act { Ui.openArtist(item) } }
    if (playing) {
        OptionRow("Speed: ${if (Player.speed == 1f) "Normal" else "${Player.speed}×"}", Icons.Rounded.Speed) { act { Ui.speeding = true } }
        OptionRow("Bookmark this moment", Icons.Rounded.BookmarkAdd) { act { val at = Player.position; Store.bookmark(item, at); Notice.show("Bookmarked at ${clock(at)}", "Show") { Ui.open(Route.More("Bookmarks")) } } }
        when { Extras.part == null -> OptionRow("Repeat a part: start here", Icons.Rounded.RepeatOn) { act { Extras.startPart() } }; else -> OptionRow("Stop repeating a part", Icons.Rounded.RepeatOn, true) { act { Extras.stopPart() } } }
        OptionRow("Car mode", Icons.Rounded.DirectionsCar) { act { Ui.full = { CarMode() } } }
    }
    val marks = Store.bookmarks.filter { it.item.videoId == item.videoId }.sortedBy { it.position }
    for (mark in marks.take(4)) OptionRow("Play from ${clock(mark.position)}", Icons.Rounded.Bookmark) { act { if (playing) Player.seek(mark.position) else Player.playAt(item, mark.position) } }
    OptionRow(if (Store.isLater(item)) "Remove from Listen later" else "Listen later", Icons.Rounded.Schedule) { act { Store.toggleLater(item) } }
    OptionRow("Song credits", Icons.Rounded.Info) { act { Ui.sheet = { Credits(item) } } }
    OptionRow("More for this song", Icons.Rounded.Tune) { act { Ui.sheet = { Tastes(item, playing) } } }
}

/** What the app does with a song and its artist by itself. */
@Composable
private fun Tastes(item: Item, playing: Boolean) {
    fun act(run: () -> Unit) { Ui.sheet = null; run() }
    val artist = Rules.mainArtist(item); val id = item.artistId?.takeIf { Rules.credited(item).size == 1 }
    SheetTitle(item.title)
    OptionRow("Keep in Speed dial", Icons.Rounded.Dialpad, Store.isInDial(item)) { act { if (!Store.toggleDial(item)) Notice.show("Speed dial is full: nine songs") } }
    OptionRow("Grow Discover from this song", Icons.Rounded.AutoAwesome) { act { Notice.show("Finding songs like ${item.title}…"); Encore.scope.launch { Suggest.refresh(lead = item); Ui.open(Route.More("Discover")) } } }
    val snoozed = Store.snoozedUntil(item) != null
    OptionRow(if (snoozed) "Play it again now" else "Snooze for 30 days", Icons.Rounded.Snooze, snoozed) { act { if (snoozed) Store.unsnooze(item) else { Store.snooze(item); Notice.show("Snoozed for 30 days", "Undo") { Store.unsnooze(item) }; if (playing) Player.skipNext() } } }
    val hidden = Store.isHidden(item)
    OptionRow(if (hidden) "Play this song again" else "Hide this song", Icons.Rounded.VisibilityOff, hidden) { act { Store.toggleHidden(item); if (!hidden) { Notice.show("Hidden: it will be skipped", "Undo") { Store.toggleHidden(item) }; if (playing) Player.skipNext() } } }
    OptionRow("Do not suggest this song", Icons.Rounded.ThumbDown, Store.isUnsuggested(item)) { act { Store.toggleUnsuggested(item) } }
    OptionRow("Keep its plays private", Icons.Rounded.Lock, Store.isPrivate(item), "Not in history, stats or mixes") { act { Store.togglePrivate(item) } }
    if (artist.isNotEmpty()) {
        val off = Store.isArtistHidden(artist, id)
        OptionRow(if (off) "Play $artist again" else "Do not play $artist", Icons.Rounded.PersonOff, off) { act { Store.toggleHiddenArtist(artist, id); if (!off) { Notice.show("$artist will be skipped", "Undo") { Store.toggleHiddenArtist(artist, id) }; if (playing) Player.skipNext() } } }
        OptionRow("Do not suggest $artist", Icons.Rounded.ThumbDown, Store.isArtistUnsuggested(artist, id)) { act { Store.toggleUnsuggestedArtist(artist, id) } }
    }
}

@Composable
private fun Credits(item: Item) {
    SheetTitle("Credits: ${item.title}")
    val page = load(item.id) { Music.credits(item.videoId!!) }
    if (page.value == null) { page.problem?.let { Problem(it, page.again) } ?: Loading(); return }
    if (page.value.isEmpty()) Words("YouTube Music has no credits for this song.", 14, color = Look.dim, lines = 2, modifier = Modifier.padding(16.dp))
    for ((role, names) in page.value) Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) { Words(role, 13, color = Look.dim); for (name in names) Words(name, 16, lines = 2) }
}

@Composable
private fun DownloadRow(items: List<Item>, act: (() -> Unit) -> Unit, list: Item? = null) {
    val ids = items.mapNotNull { it.videoId }
    if (ids.isEmpty()) return
    val saved = ids.all { Downloads.contains(it) }; val waiting = ids.any { Downloads.isQueued(it) }
    when {
        saved -> OptionRow("Remove download", Icons.Rounded.DownloadDone, true) { act { list?.let { Downloads.forgetList(it.listKey) }; Downloads.remove(ids) } }
        waiting -> OptionRow("Cancel download", Icons.Rounded.Close) { act { Downloads.cancel(ids) } }
        else -> OptionRow("Download", Icons.Rounded.Download) { act { Downloads.add(items, source = list); Notice.show("Downloading", "Show") { Ui.open(Route.More("Downloads")) } } }
    }
}

@Composable
private fun ListOptions(item: Item, act: (() -> Unit) -> Unit) {
    val context = LocalContext.current
    val phone = Store.ofList(item.browseId); val smart = Store.smartOf(item.browseId)
    val own = Mine.songs(item)
    fun tracks(use: (List<Item>) -> Unit) { own?.let(use) ?: Encore.scope.launch { item.browseId?.let { runCatching { Music.collection(it) }.getOrNull()?.tracks }?.let(use) ?: Notice.show("This list did not load") } }
    if (item.kind == Kind.artist) {
        if (item.browseId != null) OptionRow(if (Store.isFollowed(item)) "Unfollow" else "Follow", Icons.Rounded.PersonAdd) { act { Store.toggleFollow(item) } }
        val off = Store.isArtistHidden(item.title, item.browseId)
        OptionRow(if (off) "Play this artist again" else "Do not play this artist", Icons.Rounded.PersonOff, off) { act { Store.toggleHiddenArtist(item.title, item.browseId) } }
        OptionRow("Do not suggest this artist", Icons.Rounded.ThumbDown, Store.isArtistUnsuggested(item.title, item.browseId)) { act { Store.toggleUnsuggestedArtist(item.title, item.browseId) } }
    } else {
        OptionRow("Play", Icons.Rounded.PlayArrow) { act { Player.play(item) } }
        OptionRow("Shuffle", Icons.Rounded.Shuffle) { act { tracks { Player.shuffle(it, item.title, item) } } }
        OptionRow("Smart shuffle", Icons.Rounded.AutoAwesome, detail = "Your songs with a suggestion after every three") { act { tracks { Player.smartShuffle(it, item.title, item) } } }
        OptionRow("Play next", Icons.AutoMirrored.Rounded.PlaylistPlay) { act { tracks { Player.playNext(it) } } }
        OptionRow("Add to queue", Icons.AutoMirrored.Rounded.QueueMusic) { act { tracks { Player.addToQueue(it) } } }
        if (own != null) DownloadRow(own, act, item) else OptionRow("Download", Icons.Rounded.Download) { act { tracks { Downloads.add(it, item.title, item) } } }
        if (own == null) {
            OptionRow(if (Store.isSaved(item)) "Remove from library" else "Save to library", Icons.Rounded.LibraryAdd) { act { Store.toggleSaved(item) } }
            OptionRow("Add its songs to a playlist", Icons.Rounded.AddCircleOutline) { act { tracks { Ui.saving = it } } }
            OptionRow("Like all its songs", Icons.Rounded.FavoriteBorder) { act { tracks { Notice.show("Added ${songs(Store.like(it))} to Liked songs") } } }
        }
        item.playlistId?.takeIf { own == null && !it.startsWith("RD") }?.let { id -> OptionRow("Go to its radio", Icons.Rounded.Radio) { act { Player.play(Item(Kind.playlist, "${item.title} radio", thumbnail = item.thumbnail, playlistId = "RDAMPL$id")) } } }
    }
    if (item.browseId != Store.LIKED) OptionRow(if (Store.isPinned(item)) "Unpin" else "Pin in Your Library", Icons.Rounded.PushPin) { act { Store.togglePin(item) } }
    if (phone != null) PhoneListOptions(phone, act)
    if (smart != null) {
        OptionRow("Edit its rules", Icons.Rounded.Tune) { act { Ui.open(Route.More("Rules", smart.id)) } }
        OptionRow("Keep as a playlist", Icons.Rounded.Save) { act { val list = Store.create(smart.name, own ?: emptyList()); Ui.open(Route.Phone(list.id)) } }
        OptionRow("Delete smart playlist", Icons.Rounded.Delete) { act { Store.deleteSmart(smart.id); Ui.path.removeAll { it == Route.Smart(smart.id) } } }
    }
    if (own != null && own.isNotEmpty()) {
        OptionRow("Insights", Icons.Rounded.BarChart) { act { Ui.open(Route.More("Insights", item.browseId!!)) } }
        OptionRow("Share as a list", Icons.Rounded.Share) { act { Share.text(context, Rules.text(item.title, phone?.about, own, phone?.notes ?: emptyMap())) } }
        OptionRow("Export as CSV", Icons.Rounded.TableChart) { act { Share.file(context, "${item.title.replace(Regex("[^\\p{L}\\p{N} ]"), "").trim().ifEmpty { "Playlist" }}.csv", "text/csv", Rules.toCsv(own)) } }
    }
    if (Store.recentLists.any { it.listKey == item.listKey }) OptionRow("Remove from recents", Icons.Rounded.RemoveCircleOutline) { act { Store.forgetList(item) } }
}

@Composable
private fun PhoneListOptions(list: Playlist, act: (() -> Unit) -> Unit) {
    fun edit(change: (Playlist) -> Playlist) = Store.change(list.id, change)
    Line()
    OptionRow("Rename", Icons.Rounded.Edit) { act { Ui.naming = Ui.Naming("Rename playlist", list.name) { name -> if (name.isNotBlank()) edit { it.copy(name = name.trim()) } } } }
    OptionRow("Description", Icons.Rounded.Notes) { act { Ui.naming = Ui.Naming("Description", list.about ?: "", "Description", 5) { text -> edit { it.copy(about = text.trim().ifEmpty { null }) } } } }
    OptionRow(if (list.cover == null) "Choose a cover photo" else "Change the cover photo", Icons.Rounded.Image) { act { Files.open(arrayOf("image/*")) { uri -> Files.cover(uri)?.let { cover -> edit { it.copy(cover = cover) } } ?: Notice.show("That picture did not open") } } }
    if (list.cover != null) OptionRow("Remove the cover photo", Icons.Rounded.HideImage) { act { edit { it.copy(cover = null) } } }
    OptionRow("Folder: ${list.folder ?: "none"}", Icons.Rounded.Folder) { act { Ui.choose("Move to folder", listOf(Ui.Choice("New folder", Icons.Rounded.CreateNewFolder) { Ui.naming = Ui.Naming("New folder", "") { name -> if (name.isNotBlank()) edit { it.copy(folder = name.trim()) } } }, Ui.Choice("No folder", on = list.folder == null) { edit { it.copy(folder = null) } }) + Store.folders.map { name -> Ui.Choice(name, Icons.Rounded.Folder, list.folder == name) { edit { it.copy(folder = name) } } }) } }
    OptionRow("Playlist radio", Icons.Rounded.Radio, detail = "New songs like the ones in it") { act { Notice.show("Making the radio…"); Encore.scope.launch { val picks = Suggest.from(Seeds.spread(list.items), list.items.mapNotNull { it.videoId }.toSet(), 50); if (picks.isEmpty()) Notice.show("The radio did not load") else Player.play(picks, 0, "${list.name} radio") } } }
    val copies = Rules.duplicates(list.items)
    if (copies.isNotEmpty()) OptionRow("Remove ${if (copies.size == 1) "1 duplicate" else "${copies.size} duplicates"}", Icons.Rounded.FilterList) { act { val before = list.items; edit { it.copy(items = it.items.filterIndexed { at, _ -> at !in copies }) }; Notice.show("Removed ${copies.size}", "Undo") { edit { it.copy(items = before) } } } }
    OptionRow("New songs at the top", Icons.Rounded.VerticalAlignTop, list.addsToTop) { act { edit { it.copy(addsToTop = !it.addsToTop) } } }
    OptionRow("Collect songs you like", Icons.Rounded.Favorite, list.collectsLikes, "Songs liked from now on are added here too") { act { edit { it.copy(collectsLikes = !it.collectsLikes) } } }
    OptionRow("Keep its plays private", Icons.Rounded.Lock, list.playsPrivate) { act { edit { it.copy(playsPrivate = !it.playsPrivate) } } }
    OptionRow("Duplicate", Icons.Rounded.ContentCopy) { act { Store.duplicate(list.id); Notice.show("Playlist copied") } }
    if (Store.playlists.size > 1) OptionRow("Combine with another", Icons.Rounded.Merge) { act { Ui.choose("Combine ${list.name} with", Store.playlists.filter { it.id != list.id }.map { other -> Ui.Choice(other.name) { Store.combine(list.id, other.id)?.let { Ui.open(Route.Phone(it.id)) } } }) } }
    OptionRow("Delete playlist", Icons.Rounded.Delete) { act { Store.delete(list.id); Ui.path.removeAll { it == Route.Phone(list.id) } } }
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
