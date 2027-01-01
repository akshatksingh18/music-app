package com.akshat.encore

import android.content.Intent
import kotlinx.coroutines.launch

// Changes to what plays next, each with a way back.

private fun Player.queueing(items: List<Item>, text: String, place: (List<Item>) -> List<Item>) {
    val fresh = items.filter { it.videoId != null }
    if (fresh.isEmpty()) return
    val full = queued.size >= 500
    if (!full) { queued = place(fresh).take(500); changed() }
    if (Ui.queue) Notice.show(if (full) "Queue is full" else text) else Notice.show(if (full) "Queue is full" else text, "Open") { Ui.queue = true }
}
fun Player.playNext(items: List<Item>) = queueing(items, if (items.size == 1) "${items[0].title} plays next" else "${songs(items.size)} play next") { it + queued }
fun Player.addToQueue(items: List<Item>) = queueing(items, if (items.size == 1) "Added ${items[0].title} to queue" else "Added ${songs(items.size)} to the queue") { queued + it }
/** Takes the songs at these places out of the queue made by hand. */
fun Player.removeQueued(at: List<Int>) = undoable(if (at.size == 1) "Removed ${queued.getOrNull(at[0])?.title} from the queue" else "Removed ${songs(at.size)} from the queue") { queued = queued.filterIndexed { place, _ -> place !in at } }
fun Player.queueFirst(at: List<Int>) { val (first, rest) = queued.withIndex().partition { it.index in at }; queued = (first + rest).map { it.value }; changed() }
fun Player.removeAfter(at: Int) { val rest = context.ifEmpty { upcomingRadio }; undoable("Removed ${rest.getOrNull(at)?.title} from the queue") { others(rest.filterIndexed { place, _ -> place != at }) } }
/** Moves a song among those queued by hand, or among the ones after them. */
fun Player.moveIn(hand: Boolean, from: Int, to: Int) {
    val rest = (if (hand) queued else context.ifEmpty { upcomingRadio }).toMutableList()
    if (from !in rest.indices || to !in rest.indices) return
    rest.add(to, rest.removeAt(from))
    if (hand) queued = rest else others(rest)
    changed()
}
fun Player.clearQueue() = undoable("Cleared ${songs(queued.size)} from the queue") { queued = emptyList() }

/** Changes the queue, offering to put it back as it was. */
fun Player.undoable(text: String, edit: () -> Unit) {
    val hand = queued; val rest = context; val more = radio
    edit(); changed()
    Notice.show(text, "Undo") { queued = hand; context = rest; radio = more; changed() }
}

private fun Player.others(songs: List<Item>) { if (context.isNotEmpty()) context = songs else radio = radio?.let { it.copy(items = it.items.take(it.items.indexOfFirst { song -> song.videoId == now?.videoId } + 1) + songs) } }

/** Songs after this one, the queue by hand first. */
val Player.coming: List<Item> get() = queued + context.ifEmpty { upcomingRadio }

fun Player.toTop(songs: List<Item>) = undoable(if (songs.size == 1) "${songs[0].title} plays next" else "${songs(songs.size)} play next") {
    val ids = songs.map { it.videoId }.toSet()
    others(context.ifEmpty { upcomingRadio }.filter { it.videoId !in ids }); queued = songs + queued.filter { it.videoId !in ids }
}
fun Player.arrange(name: String, order: (List<Item>) -> List<Item>) = undoable("Queue sorted: $name") { if (queued.size > 1) queued = order(queued) else others(order(context.ifEmpty { upcomingRadio })) }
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
