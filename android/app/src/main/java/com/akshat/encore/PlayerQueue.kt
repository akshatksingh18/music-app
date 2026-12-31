package com.akshat.encore

import android.content.Intent
import kotlinx.coroutines.launch

// Changes to what plays next, each with a way back.

fun Player.playNext(items: List<Item>) { queued = (items.filter { it.videoId != null } + queued).take(500); changed(); Notice.show("Playing next") }
fun Player.addToQueue(items: List<Item>) { queued = (queued + items.filter { it.videoId != null }).take(500); changed(); Notice.show("Added to queue") }
fun Player.unqueue(index: Int) { queued = queued.filterIndexed { at, _ -> at != index }; changed() }
fun Player.moveQueued(index: Int, by: Int) {
    val to = index + by
    if (to !in queued.indices) return
    queued = queued.toMutableList().apply { add(to, removeAt(index)) }
    changed()
}
fun Player.clearQueue() = undoable("Queue cleared") { queued = emptyList() }

/** Changes the queue, offering to put it back as it was. */
fun Player.undoable(text: String, edit: () -> Unit) {
    val hand = queued; val rest = context; val more = radio
    edit(); changed()
    Notice.show(text, "Undo") { queued = hand; context = rest; radio = more; changed() }
}

private fun Player.others(songs: List<Item>) { if (context.isNotEmpty()) context = songs else radio = radio?.let { it.copy(items = it.items.take(it.items.indexOfFirst { song -> song.videoId == now?.videoId } + 1) + songs) } }

/** Songs after this one, the queue by hand first. */
val Player.coming: List<Item> get() = queued + context.ifEmpty { upcomingRadio }

fun Player.drop(songs: Set<String>, text: String) = undoable(text) { queued = queued.filter { it.videoId !in songs }; others(context.ifEmpty { upcomingRadio }.filter { it.videoId !in songs }) }
fun Player.toTop(songs: List<Item>) = undoable("Playing next") {
    val ids = songs.map { it.videoId }.toSet()
    others(context.ifEmpty { upcomingRadio }.filter { it.videoId !in ids }); queued = songs + queued.filter { it.videoId !in ids }
}
fun Player.arrange(name: String, order: (List<Item>) -> List<Item>) = undoable("Queue sorted: $name") { if (queued.size > 1) queued = order(queued) else others(order(context.ifEmpty { upcomingRadio })) }
fun Player.moveComing(song: Item, by: Int) {
    if (queued.any { it === song }) return moveQueued(queued.indexOfFirst { it === song }, by)
    val rest = context.ifEmpty { upcomingRadio }.toMutableList()
    val at = rest.indexOfFirst { it === song }; val to = at + by
    if (at < 0 || to !in rest.indices) return
    rest.add(to, rest.removeAt(at)); others(rest); changed()
}
fun Player.shuffleAgain() { val rest = context.ifEmpty { upcomingRadio }; if (rest.size > 1) { if (order == null) order = listOfNotNull(now) + rest; context = Rules.spread(rest); shuffled = true; changed(); Notice.show("Shuffled again") } }

/** Smart shuffle: suggestions from the radios of the list's first three songs. */
fun Player.smartShuffle(list: List<Item>, name: String, source: Item?) {
    shuffle(list, name, source)
    val mine = source
    Encore.scope.launch {
        val picks = Suggest.from(list.shuffled().take(3), list.mapNotNull { it.videoId }.toSet(), 30)
        if (fromList != mine || picks.isEmpty()) return@launch
        val (mixed, added) = Rules.mixIn(context, picks)
        context = mixed; suggested = added; changed()
    }
}
fun Player.keepSuggestion(song: Item) { suggested = suggested - setOfNotNull(song.videoId) }

/** Another kind of this radio after the song, which carries on. */
fun Player.tune(tuning: Tuning) {
    val id = now?.videoId ?: return
    Encore.scope.launch {
        val new = runCatching { Music.queue(id, tuning.playlistId, tuning.params) }.getOrNull() ?: return@launch Notice.show("The radio did not change")
        undoable("Radio: ${tuning.title}") { context = emptyList(); radio = new; context = new.items.filter { it.videoId != id } }
    }
}

fun Player.changeSpeed(value: Float, onlyThis: Boolean = Extras.songSpeed(now) != null) {
    Extras.keepSpeed(now, value, onlyThis)
    if (!onlyThis) Encore.prefs.edit().putFloat("speed", value).apply()
    applySpeed(value)
}

fun Player.shareLink(song: Item) = Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, Share.link(song)), null)
