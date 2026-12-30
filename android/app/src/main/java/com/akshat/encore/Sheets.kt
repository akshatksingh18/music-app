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

/** The sheets from the bottom: an item's options, its playlists, the queue, the sleep timer; and the questions. */
@Composable
fun Sheets() {
    Ui.options?.let { item -> Sheet({ Ui.options = null }) { Options(item) } }
    Ui.saving?.let { item -> Sheet({ Ui.saving = null }) { Saving(item) } }
    if (Ui.queue) Sheet({ Ui.queue = false }, true) { QueueSheet() }
    if (Ui.sleeping) Sheet({ Ui.sleeping = false }) {
        Words("Sleep timer", 17, FontWeight.Bold, modifier = Modifier.padding(16.dp))
        for (minutes in listOf(5, 10, 15, 30, 45, 60)) OptionRow(if (minutes == 60) "1 hour" else "$minutes minutes", Icons.Rounded.Bedtime) { Ui.sleeping = false; Player.sleep(minutes) }
        OptionRow("End of this song", Icons.Rounded.MusicNote, Player.sleepAfterSong) { Ui.sleeping = false; Player.sleepAfterSong() }
        if (Player.sleepAt != null || Player.sleepAfterSong) OptionRow("Turn off the timer", Icons.Rounded.Close) { Ui.sleeping = false; Player.sleep(null) }
    }
    if (Ui.speeding) Sheet({ Ui.speeding = false }) {
        Words("Speed", 17, FontWeight.Bold, modifier = Modifier.padding(16.dp))
        for (speed in listOf(0.5f, 0.75f, 1f, 1.25f, 1.5f, 1.75f, 2f)) OptionRow(if (speed == 1f) "Normal" else "$speed×", Icons.Rounded.Speed, Player.speed == speed) { Ui.speeding = false; Player.changeSpeed(speed) }
    }
    Ui.naming?.let { ask ->
        var name by remember(ask) { mutableStateOf(ask.start) }
        AlertDialog(
            { Ui.naming = null }, { TextButton({ Ui.naming = null; ask.done(name) }) { Words("Save", 15, FontWeight.Bold, Look.accent) } }, dismissButton = { TextButton({ Ui.naming = null }) { Words("Cancel", 15) } },
            title = { Words(ask.title, 19, FontWeight.Bold) }, text = { OutlinedTextField(name, { name = it }, singleLine = true, label = { Words("Name", 13) }) }, containerColor = Look.surface,
        )
    }
    Ui.asking?.let { ask ->
        AlertDialog(
            { Ui.asking = null }, { TextButton({ Ui.asking = null; ask.run() }) { Words(ask.action, 15, FontWeight.Bold, Color(0xFFFF6B6B)) } }, dismissButton = { TextButton({ Ui.asking = null }) { Words("Cancel", 15) } },
            title = { Words(ask.title, 19, FontWeight.Bold, lines = 2) }, text = { Words(ask.text, 14, color = Look.dim, lines = 5) }, containerColor = Look.surface,
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Sheet(close: () -> Unit, whole: Boolean = false, content: @Composable ColumnScope.() -> Unit) = ModalBottomSheet(
    close, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = whole), containerColor = Look.sheet, contentColor = Color.White,
) { if (whole) Column(Modifier.fillMaxHeight(0.92f), content = content) else Column(Modifier.verticalScroll(rememberScrollState()).padding(bottom = 16.dp), content = content) }

@Composable
fun OptionRow(title: String, icon: ImageVector, on: Boolean = false, action: () -> Unit) = Row(Modifier.fillMaxWidth().tap(action = action).heightIn(min = 54.dp).padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
    Icon(icon, null, Modifier.size(24.dp), Look.dim)
    Words(title, 16, modifier = Modifier.weight(1f).padding(start = 16.dp))
    if (on) Icon(Icons.Rounded.Check, "On", tint = Look.accent)
}

@Composable
private fun Options(item: Item) {
    val context = LocalContext.current
    fun act(run: () -> Unit) { Ui.options = null; run() }
    val playing = item.isTrack && item.videoId == Player.now?.videoId
    val phone = Store.ofList(item.browseId)
    Row(Modifier.padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        ItemCover(item, 48.dp)
        Column(Modifier.padding(start = 12.dp)) { Words(item.title, 16, FontWeight.Medium); Words(if (item.isTrack) listOf(item.artist, item.album).filter { it.isNotEmpty() }.joinToString(" • ") else item.subtitle, 13, color = Look.dim) }
    }
    Line()
    if (item.isTrack) {
        val liked = Store.isLiked(item.videoId)
        OptionRow(if (liked) "Remove from Liked songs" else "Save to Liked songs", if (liked) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder) { act { Store.setLiked(item, !liked); Notice.show(if (liked) "Removed from Liked songs" else "Added to Liked songs") } }
        OptionRow("Add to playlist", Icons.Rounded.AddCircleOutline) { act { Ui.saving = item } }
        if (!playing) { OptionRow("Play next", Icons.AutoMirrored.Rounded.PlaylistPlay) { act { Player.playNext(listOf(item)) } }; OptionRow("Add to queue", Icons.AutoMirrored.Rounded.QueueMusic) { act { Player.addToQueue(listOf(item)) } } }
        OptionRow("Go to song radio", Icons.Rounded.Radio) { act { Player.play(item) } }
        if (item.albumId != null) OptionRow("Go to album", Icons.Rounded.Album) { act { Ui.open(Route.List(Item(Kind.album, item.album, artist = item.artist, browseId = item.albumId))) } }
        if (item.artistId != null) OptionRow("Go to artist", Icons.Rounded.Person) { act { Ui.open(Route.ArtistPage(Item(Kind.artist, item.artist, browseId = item.artistId))) } }
        if (playing) OptionRow("Speed: ${if (Player.speed == 1f) "Normal" else "${Player.speed}×"}", Icons.Rounded.Speed) { act { Ui.speeding = true } }
        val hidden = Store.isHidden(item)
        OptionRow(if (hidden) "Play this song again" else "Hide this song", Icons.Rounded.VisibilityOff) { act { Store.toggleHidden(item); if (!hidden) { Notice.show("Hidden: it will be skipped", "Undo") { Store.toggleHidden(item) }; if (playing) Player.skipNext() } } }
    } else {
        fun tracks(use: (List<Item>) -> Unit) { Encore.scope.launch { (phone?.items ?: if (item.browseId == Store.LIKED) Store.liked else item.browseId?.let { runCatching { Music.collection(it) }.getOrNull()?.tracks })?.let(use) ?: Notice.show("This list did not load") } }
        if (item.kind == Kind.artist) { if (item.browseId != null) OptionRow(if (Store.isFollowed(item)) "Unfollow" else "Follow", Icons.Rounded.PersonAdd) { act { Store.toggleFollow(item) } } }
        else {
            OptionRow("Play", Icons.Rounded.PlayArrow) { act { Player.play(item) } }
            OptionRow("Shuffle", Icons.Rounded.Shuffle) { act { tracks { Player.shuffle(it, item.title, item) } } }
            OptionRow("Play next", Icons.AutoMirrored.Rounded.PlaylistPlay) { act { tracks { Player.playNext(it) } } }
            OptionRow("Add to queue", Icons.AutoMirrored.Rounded.QueueMusic) { act { tracks { Player.addToQueue(it) } } }
            if (phone == null && item.browseId != Store.LIKED) OptionRow(if (Store.isSaved(item)) "Remove from library" else "Save to library", Icons.Rounded.LibraryAdd) { act { Store.toggleSaved(item) } }
        }
        if (item.browseId != Store.LIKED) OptionRow(if (Store.isPinned(item)) "Unpin" else "Pin in Your Library", Icons.Rounded.PushPin) { act { Store.togglePin(item) } }
        if (phone != null) {
            OptionRow("Rename", Icons.Rounded.Edit) { act { Ui.naming = Ui.Naming("Rename playlist", phone.name) { name -> if (name.isNotBlank()) Store.change(phone.id) { it.copy(name = name.trim()) } } } }
            OptionRow("Delete playlist", Icons.Rounded.Delete) { act { Ui.asking = Ui.Asking("Delete ${phone.name}?", "Its ${songs(phone.items.size)} leave this playlist. This cannot be undone.", "Delete") { Store.delete(phone.id); Ui.path.removeAll { it == Route.Phone(phone.id) } } } }
        }
        if (Store.recentLists.any { it.listKey == item.listKey }) OptionRow("Remove from recents", Icons.Rounded.RemoveCircleOutline) { act { Store.forgetList(item) } }
    }
    if (item.browseId?.startsWith("phone:") != true) {
        OptionRow(if (Store.isLater(item)) "Remove from Listen later" else "Listen later", Icons.Rounded.Schedule) { act { Store.toggleLater(item) } }
        OptionRow("Share", Icons.Rounded.Share) { act { context.startActivity(Player.shareLink(item)) } }
    }
}

@Composable
private fun Saving(song: Item) {
    Words("Save in", 17, FontWeight.Bold, modifier = Modifier.padding(16.dp))
    OptionRow("New playlist", Icons.Rounded.Add) { Ui.saving = null; Ui.newPlaylist(song) }
    val liked = Store.isLiked(song.videoId)
    Row(Modifier.fillMaxWidth().tap { Store.setLiked(song, !liked) }.padding(horizontal = 16.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) { ItemCover(Store.likedList, 48.dp); Words("Liked songs", 16, modifier = Modifier.weight(1f).padding(start = 12.dp)); Tick(liked) }
    for (list in Store.playlists) {
        val inside = list.items.any { it.videoId == song.videoId }
        Row(Modifier.fillMaxWidth().tap { Store.toggleIn(list.id, song) }.padding(horizontal = 16.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            ListCover(list, 48.dp)
            Column(Modifier.weight(1f).padding(start = 12.dp)) { Words(list.name, 16); Words(songs(list.items.size), 13, color = Look.dim) }
            Tick(inside)
        }
    }
}

@Composable
private fun Tick(on: Boolean) = Icon(if (on) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked, if (on) "Saved here" else "Not saved here", tint = if (on) Look.accent else Look.dim)

@Composable
private fun ColumnScope.QueueSheet() {
    Row(Modifier.padding(start = 16.dp, end = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) { Words("Queue", 19, FontWeight.Bold); Words("Playing ${Player.from ?: "YouTube Music"}", 13, color = Look.dim) }
        IconTap(Icons.AutoMirrored.Rounded.PlaylistAdd, "Save as playlist") {
            val songs = listOfNotNull(Player.now) + Player.queued + Player.context.ifEmpty { Player.upcomingRadio }
            Ui.naming = Ui.Naming("Save queue as playlist", Player.from ?: "Queue") { Store.create(it, songs.distinctBy { song -> song.id }); Notice.show("Saved in Your Library") }
        }
    }
    LazyColumn(Modifier.weight(1f), contentPadding = PaddingValues(horizontal = 16.dp, vertical = 8.dp)) {
        Player.now?.let { now -> item { ItemRow(now, more = false) { Ui.queue = false } } }
        if (Player.queued.isNotEmpty()) item { Header("Next in queue", "Clear") { Player.clearQueue() } }
        itemsIndexed(Player.queued) { index, song ->
            ItemRow(song, more = false, trailing = {
                if (index > 0) IconTap(Icons.Rounded.KeyboardArrowUp, "Move up", Look.dim, box = 38.dp) { Player.moveQueued(index, -1) }
                if (index < Player.queued.lastIndex) IconTap(Icons.Rounded.KeyboardArrowDown, "Move down", Look.dim, box = 38.dp) { Player.moveQueued(index, 1) }
                IconTap(Icons.Rounded.Close, "Remove", Look.dim, 18.dp, 38.dp) { Player.unqueue(index) }
            }) { Player.jump(song) }
        }
        val after = Player.context.ifEmpty { Player.upcomingRadio }
        if (after.isNotEmpty()) item { Header("Next from: ${Player.from ?: "YouTube Music"}") }
        items(after.take(200)) { ItemRow(it) { Player.jump(it) } }
    }
    Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), Arrangement.SpaceEvenly) {
        QueueTool("Shuffle", Icons.Rounded.Shuffle, Player.shuffled) { Player.toggleShuffle() }
        QueueTool("Repeat", if (Player.repeat == "one") Icons.Rounded.RepeatOne else Icons.Rounded.Repeat, Player.repeat != "off") { Player.cycleRepeat() }
        QueueTool("Timer", Icons.Rounded.Bedtime, Player.sleepAt != null || Player.sleepAfterSong) { Ui.sleeping = true }
    }
}

@Composable
private fun QueueTool(title: String, icon: ImageVector, on: Boolean, action: () -> Unit) = Column(Modifier.width(84.dp).clip(RoundedCornerShape(8.dp)).clickable(onClick = action).padding(vertical = 6.dp), horizontalAlignment = Alignment.CenterHorizontally) {
    Icon(icon, null, tint = if (on) Look.accent else Color.White); Words(title, 12, color = if (on) Look.accent else Color.White, modifier = Modifier.padding(top = 4.dp))
}
