package com.akshat.encore

import android.content.Intent
import android.os.SystemClock
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

/**
 * What plays: the page's own player, with the app's queue put ahead of the page's next song.
 * Order: songs queued here, then the rest of the list playing, then YouTube Music's radio.
 */
object Player {
    var title by mutableStateOf(""); private set
    var artist by mutableStateOf(""); private set
    var album by mutableStateOf(""); private set
    var artwork by mutableStateOf<String?>(null); private set
    var videoId by mutableStateOf<String?>(null); private set
    var duration by mutableStateOf(0.0); private set
    var playing by mutableStateOf(false); private set
    var ad by mutableStateOf(false); private set
    var loggedIn by mutableStateOf(false); private set
    private var place = 0.0
    private var placeAt = 0L

    /** The song asked for, shown until the page names it. */
    var starting by mutableStateOf<Item?>(null); private set
    private var askedAt = 0L
    /** Where the last song was left, with nothing playing yet. */
    var left by mutableStateOf<Item?>(null); private set
    private var leftAt = 0.0
    private var seekTo = 0.0

    var queued by mutableStateOf(listOf<Item>()); private set
    var context by mutableStateOf(listOf<Item>()); private set
    private var whole = listOf<Item>()
    private var order: List<Item>? = null
    private var before = listOf<Item>()
    var from by mutableStateOf<String?>(null); private set
    var fromList by mutableStateOf<Item?>(null); private set
    var radio by mutableStateOf<Queue?>(null); private set
    var shuffled by mutableStateOf(false); private set
    var repeat by mutableStateOf("off"); private set
    var speed by mutableStateOf(1f); private set

    /** When music stops: at a time (ms), or after the song. */
    var sleepAt by mutableStateOf<Long?>(null); private set
    var sleepAfterSong by mutableStateOf(false); private set
    private var sleepJob: Job? = null
    private var counted: String? = null
    private var queueJob: Job? = null
    /** For the notification and lock screen. */
    var listener: (() -> Unit)? = null

    val now: Item?
        get() {
            starting?.let { return it }
            val id = videoId ?: return left
            if (title.isEmpty()) return left
            val known = whole.firstOrNull { it.videoId == id } ?: before.lastOrNull { it.videoId == id } ?: radio?.items?.firstOrNull { it.videoId == id }
            return known?.copy(duration = known.duration ?: duration.takeIf { it > 0 })
                ?: Item(Kind.song, title, artist, artist, album, artwork, id, duration = duration.takeIf { it > 0 })
        }
    val cover: String? get() = now?.artwork(600) ?: artwork
    val position: Double
        get() = if (left != null) leftAt else (if (playing && !ad) place + (SystemClock.elapsedRealtime() - placeAt) / 1000.0 * speed else place).coerceIn(0.0, maxOf(duration, 0.0))
    val length: Double get() = left?.duration ?: duration
    val next: Item? get() = queued.firstOrNull() ?: context.firstOrNull() ?: upcomingRadio.firstOrNull()
    val previous: Item? get() = before.lastOrNull()
    val upcomingRadio: List<Item>
        get() = if (context.isNotEmpty()) emptyList() else radio?.items?.let { all -> all.drop(all.indexOfFirst { it.videoId == now?.videoId } + 1) } ?: emptyList()

    init { recall() }

    // Starting

    fun play(item: Item, name: String? = null) {
        when {
            item.isTrack -> begin(item, item.playlistId?.takeIf { it.startsWith("RD") } ?: "RDAMVM${item.videoId}", emptyList(), name ?: "${item.title} radio", null)
            item.browseId != null && !item.browseId.startsWith("phone:") && item.playlistId?.startsWith("RD") != true -> openThenPlay(item, false)
            item.playlistId != null -> {
                fresh(emptyList(), name ?: item.title, item)
                starting = item.videoId?.let { item.copy(kind = Kind.song, title = item.title, artist = item.artist) }
                send(item.videoId, item.playlistId)
                Store.noteList(item)
            }
            else -> Store.ofList(item.browseId)?.let { play(it.items, 0, it.name, it.asItem) }
                ?: if (item.browseId == Store.LIKED) play(Store.liked, 0, "Liked songs", Store.likedList) else Unit
        }
    }

    fun openThenPlay(item: Item, shuffle: Boolean) {
        Encore.scope.launch {
            val page = runCatching { Music.collection(item.browseId!!) }.getOrNull()
            if (page == null || page.tracks.isEmpty()) {
                if (item.playlistId != null) { fresh(emptyList(), item.title, item); send(item.videoId, item.playlistId) } else Notice.show("${item.title} did not load")
                return@launch
            }
            if (shuffle) shuffle(page.tracks, item.title, item) else play(page.tracks, 0, item.title, item)
        }
    }

    fun play(list: List<Item>, index: Int, name: String, source: Item? = null) {
        val songs = list.drop(index).filterIndexed { place, song -> song.videoId != null && (place == 0 || !Store.isHidden(song)) }
        val first = songs.firstOrNull() ?: return
        begin(first, null, songs.drop(1), name, source)
        before = list.take(index).filter { it.videoId != null }.takeLast(50)
        whole = list.filter { it.videoId != null }
    }

    fun shuffle(list: List<Item>, name: String, source: Item? = null) {
        val songs = list.filter { it.videoId != null && !Store.isHidden(it) }
        if (songs.isEmpty()) return
        play(songs.shuffled(), 0, name, source)
        shuffled = true
        order = songs
        keep()
    }

    private fun begin(first: Item, playlist: String?, rest: List<Item>, name: String, source: Item?) {
        fresh(rest, name, source)
        whole = listOf(first) + rest
        starting = first
        if (source != null) Store.noteList(source)
        send(first.videoId, playlist)
    }

    private fun fresh(rest: List<Item>, name: String?, source: Item?) {
        context = rest; whole = rest; order = null; shuffled = false; before = emptyList()
        from = name; fromList = source; radio = null; left = null; seekTo = 0.0; counted = null
    }

    private fun send(video: String?, playlist: String?) {
        left = null
        askedAt = SystemClock.elapsedRealtime()
        PlaybackService.start()
        Page.run("window.__musicApp.play(${JSONObject().putOpt("videoId", video).putOpt("playlistId", playlist)})")
        offerNext()
        keep()
        watchStart()
    }

    private var watch: Job? = null

    /** A song that has not started after a while says why instead of loading for ever. */
    private fun watchStart() {
        val at = askedAt
        watch?.cancel()
        watch = Encore.scope.launch {
            // The page can take a while to answer; a refusal is looked for during the first minute.
            var why = JSONObject()
            for (turn in 1..4) {
                delay(15_000)
                if (at != askedAt || (duration > 0 && place > 0)) return@launch
                why = Page.why() ?: continue
                if (why.str("status").let { it != null && it.isNotEmpty() && it != "OK" }) break
            }
            android.util.Log.i("Encore", "Not started: $why")
            why.str("reason")?.takeIf { why.str("status") != "OK" && it.isNotEmpty() }?.let {
                // Refused: it waits like a song left off, ready to press again, and keeps nothing awake.
                now?.let { song -> left = song; leftAt = 0.0 }
                starting = null; playing = false
                listener?.invoke()
                Notice.show("YouTube Music: $it", "Open") { Ui.page = true }
            }
        }
    }

    /** Tells the page which song follows, so it changes on time even with the screen off. */
    private fun offerNext() {
        val song = queued.firstOrNull() ?: context.firstOrNull()
        val target = song?.let { JSONObject().put("videoId", it.videoId) }
        Page.run("window.__musicApp.setUpNext($target)")
    }

    // Controls

    fun toggle() {
        val waiting = left
        if (waiting != null) {
            val at = leftAt
            starting = waiting
            send(waiting.videoId, if (context.isEmpty() && whole.size <= 1) "RDAMVM${waiting.videoId}" else null)
            seekTo = at
            return
        }
        if (videoId == null) return
        playing = !playing
        Page.command(if (playing) "play" else "pause")
        place = position; placeAt = SystemClock.elapsedRealtime()
        if (playing) PlaybackService.start()
    }

    fun pause() { if (playing) { place = position; playing = false; Page.command("pause"); listener?.invoke() } }
    fun resume() { if (!playing) toggle() }

    fun skipNext() {
        if (repeat == "all" && queued.isEmpty() && context.isEmpty() && whole.size > 1) { refill() }
        if (left != null) { next?.let { song -> starting = song; advance(song.videoId); send(song.videoId, null) }; return }
        Page.command("next")
    }

    fun skipPrevious(always: Boolean = false) {
        val last = before.lastOrNull()
        if (!always && position > 3 && left == null) return seek(0.0)
        if (last == null) return if (whole.size > 1 || left != null) seek(0.0) else Page.command("previous")
        now?.let { context = listOf(it) + context }
        before = before.dropLast(1)
        starting = last
        counted = null
        send(last.videoId, null)
    }

    fun seek(to: Double) {
        if (left != null) { leftAt = to; return }
        place = to; placeAt = SystemClock.elapsedRealtime()
        Page.command("seek", to)
        listener?.invoke()
    }

    fun cycleRepeat() {
        repeat = when (repeat) { "off" -> "all"; "all" -> "one"; else -> "off" }
        Page.run("window.__musicApp.setRepeat('$repeat')")
        if (repeat == "all" && context.isEmpty() && whole.size > 1) refill()
        keep()
    }

    private fun refill() { context = whole; offerNext() }

    fun toggleShuffle() {
        val current = now?.videoId
        if (shuffled) {
            order?.let { songs -> context = songs.drop(songs.indexOfFirst { it.videoId == current } + 1) }
            order = null
            shuffled = false
        } else {
            val rest = context.ifEmpty { upcomingRadio }
            if (rest.isEmpty()) return
            order = whole.takeIf { context.isNotEmpty() } ?: (listOfNotNull(now) + rest)
            context = rest.shuffled()
            shuffled = true
        }
        offerNext()
        keep()
    }

    fun changeSpeed(value: Float) {
        speed = value
        Page.run("window.__musicApp.setSpeed($value, true)")
    }

    fun sleep(minutes: Int?) {
        sleepJob?.cancel()
        sleepAfterSong = false
        sleepAt = minutes?.let { System.currentTimeMillis() + it * 60_000L }
        if (minutes != null) sleepJob = Encore.scope.launch { delay(minutes * 60_000L); pause(); sleepAt = null }
    }

    fun sleepAfterSong() { sleep(null); sleepAfterSong = true }

    // Queue

    fun playNext(items: List<Item>) { queued = (items.filter { it.videoId != null } + queued).take(500); changed(); Notice.show("Playing next") }
    fun addToQueue(items: List<Item>) { queued = (queued + items.filter { it.videoId != null }).take(500); changed(); Notice.show("Added to queue") }
    fun unqueue(index: Int) { queued = queued.filterIndexed { at, _ -> at != index }; changed() }
    fun moveQueued(index: Int, by: Int) {
        val to = index + by
        if (to !in queued.indices) return
        queued = queued.toMutableList().apply { add(to, removeAt(index)) }
        changed()
    }
    fun clearQueue() { val old = queued; queued = emptyList(); changed(); Notice.show("Queue cleared", "Undo") { queued = old; changed() } }
    private fun changed() { offerNext(); keep() }

    /** A tap on a song in the queue: it plays, and the songs before it are passed over. */
    fun jump(song: Item) {
        val inRadio = queued.none { it === song } && context.none { it === song }
        now?.let { before = (before + it).takeLast(50) }
        when {
            queued.any { it === song } -> queued = queued.filter { it !== song }
            !inRadio -> context = context.drop(context.indexOfFirst { it === song } + 1)
        }
        starting = song
        counted = null
        send(song.videoId, if (inRadio) radio?.playlistId ?: song.playlistId else null)
    }

    // From the page

    fun pageReady() {
        Page.run("window.__musicApp.setBackground(true)")
        Page.run("window.__musicApp.setRepeat('$repeat')")
        if (speed != 1f) changeSpeed(speed)
        offerNext()
    }

    fun event(name: String, detail: Any?) {
        when (name) {
            "upNextStarted" -> (detail as? String)?.let { id ->
                val song = (queued + context).firstOrNull { it.videoId == id }
                advance(id)
                starting = song
                askedAt = SystemClock.elapsedRealtime()
                if (sleepAfterSong) { sleepAfterSong = false; pause() }
            }
            "userPause" -> listener?.invoke()
        }
    }

    /** The queue moves on to [id], one of its songs. */
    private fun advance(id: String?) {
        now?.takeIf { it.videoId != id }?.let { before = (before + it).takeLast(50) }
        if (queued.firstOrNull()?.videoId == id) queued = queued.drop(1)
        else context.indexOfFirst { it.videoId == id }.takeIf { it >= 0 }?.let { context = context.drop(it + 1) }
        counted = null
        if (repeat == "all" && queued.isEmpty() && context.isEmpty() && whole.size > 1) context = whole
        offerNext()
        keep()
    }

    fun report(message: JSONObject) {
        loggedIn = message.optBoolean("loggedIn")
        ad = message.optBoolean("adShowing")
        val id = Regex("[?&]v=([^&#]+)").find(message.str("url") ?: "")?.groupValues?.get(1)
        val name = message.str("title") ?: ""
        if (id == null && name.isEmpty()) return // Its start page, with no song.
        if (ad) { listener?.invoke(); return }
        if (left != null && !message.optBoolean("playing")) return
        val changed = id != null && id != videoId
        // The page's names can still be the last song's just after a change; past a while, what it plays counts.
        if (starting != null && starting?.videoId != id) {
            if (starting?.videoId != null && SystemClock.elapsedRealtime() - askedAt < 12_000) return
            starting = null
        }
        left = null
        if (changed) { counted = null; if (!known(id)) radio = null }
        videoId = id ?: videoId
        title = name; artist = message.str("artist") ?: ""; album = message.str("album") ?: ""; artwork = message.str("artwork")
        duration = message.optDouble("duration", 0.0)
        place = message.optDouble("position", 0.0); placeAt = SystemClock.elapsedRealtime()
        playing = message.optBoolean("playing")
        if (starting?.videoId == id && duration > 0) {
            starting = null
            if (seekTo > 0) { seek(seekTo); seekTo = 0.0 }
        }
        if (changed || radio == null) loadRadio()
        now?.let { song ->
            if (playing && counted != id && place >= if (duration > 0) minOf(30.0, duration / 2) else 30.0) { counted = id; Store.played(song, from) }
            if (playing && Store.isHidden(song) && changed) skipNext()
        }
        listener?.invoke()
        keep()
    }

    private fun known(id: String?) = radio?.items?.any { it.videoId == id } == true

    private fun loadRadio() {
        val id = videoId ?: return
        if (queueJob?.isActive == true || known(id)) return
        val list = if (context.isEmpty() && whole.size <= 1) (fromList?.playlistId ?: "RDAMVM$id") else "RDAMVM$id"
        queueJob = Encore.scope.launch { runCatching { Music.queue(id, list) }.getOrNull()?.let { if (videoId == id) radio = it }; delay(3000) }
    }

    // Kept between launches

    private fun keep() {
        val state = JSONObject().putOpt("song", now?.toJson()).put("at", position).putOpt("from", from).putOpt("list", fromList?.toJson()).put("repeat", repeat)
            .put("queued", JSONArray(queued.map { it.toJson() })).put("context", JSONArray(context.take(500).map { it.toJson() }))
        Encore.prefs.edit().putString("playing", state.toString()).apply()
    }

    private fun recall() {
        val state = runCatching { JSONObject(Encore.prefs.getString("playing", null) ?: return) }.getOrNull() ?: return
        fun items(key: String) = state.arr(key).mapNotNull { Item.from(it as? JSONObject) }
        left = Item.from(state.obj("song")); leftAt = state.optDouble("at", 0.0)
        queued = items("queued"); context = items("context"); whole = listOfNotNull(left) + context
        from = state.str("from"); fromList = Item.from(state.obj("list")); repeat = state.str("repeat") ?: "off"
    }

    fun shareLink(song: Item) = Intent.createChooser(
        Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, "https://music.youtube.com/" + when {
            song.videoId != null && song.isTrack -> "watch?v=${song.videoId}"
            song.kind == Kind.artist -> "channel/${song.browseId}"
            song.playlistId != null -> "playlist?list=${song.playlistId}"
            else -> "browse/${song.browseId}"
        }), null,
    )
}

/** The short message over the player, with an action such as Undo. */
object Notice {
    data class Message(val text: String, val action: String?, val run: () -> Unit)
    var shown by mutableStateOf<Message?>(null); private set
    private var job: Job? = null
    fun show(text: String, action: String? = null, run: () -> Unit = {}) {
        shown = Message(text, action, run)
        job?.cancel()
        job = Encore.scope.launch { delay(if (action == null) 2200 else 5000); shown = null }
    }
    fun hide() { shown = null }
}
