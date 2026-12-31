package com.akshat.encore

import android.content.Intent
import android.os.SystemClock
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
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
    var adsRemoved by mutableIntStateOf(0); private set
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
    val sleepAfterSong: Boolean get() = sleepSongs == 1
    val sleeps: Boolean get() = sleepAt != null || sleepSongs > 0
    private var sleepJob: Job? = null
    private var counted: String? = null
    /** The song picked by hand, which plays even when it is hidden. */
    private var chosen: String? = null
    private var queueJob: Job? = null
    /** For the notification and lock screen. */
    var listener: (() -> Unit)? = null
    /** Songs Smart shuffle added to the list playing. */
    var suggested by mutableStateOf(setOf<String>()); private set
    /** The last songs left, newest last. */
    val passed: List<Item> get() = before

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
            else -> Mine.songs(item)?.let { play(it, 0, item.title, item) }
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
        val songs = list.drop(index).filterIndexed { place, song -> song.videoId != null && (place == 0 && !Downloads.offline || !Store.isBlocked(song)) && (!Downloads.offline || Downloads.contains(song.videoId)) }
        val first = songs.firstOrNull() ?: return Notice.show("None of these songs are on this phone")
        begin(first, null, songs.drop(1), name, source)
        before = list.take(index).filter { it.videoId != null }.takeLast(50)
        whole = list.filter { it.videoId != null }
    }

    /** A song from a moment in it, as a bookmark keeps. */
    fun playAt(item: Item, at: Double) { play(item); seekTo = at }

    fun shuffle(list: List<Item>, name: String, source: Item? = null) {
        val songs = Store.playable(list.filter { it.videoId != null && (!Downloads.offline || Downloads.contains(it.videoId)) })
        if (songs.isEmpty()) return
        play(Rules.spread(songs), 0, name, source)
        shuffled = true
        order = songs
        keep()
    }

    private fun begin(first: Item, playlist: String?, rest: List<Item>, name: String, source: Item?) {
        fresh(rest, name, source)
        whole = listOf(first) + rest
        starting = first
        chosen = first.videoId
        if (source != null) Store.noteList(source)
        send(first.videoId, playlist)
    }

    private fun fresh(rest: List<Item>, name: String?, source: Item?) {
        context = rest; whole = rest; order = null; shuffled = false; before = emptyList()
        suggested = emptySet(); from = name; fromList = source; radio = null; left = null; seekTo = 0.0; counted = null
    }

    private fun send(video: String?, playlist: String?) {
        left = null
        askedAt = SystemClock.elapsedRealtime()
        val file = Downloads.file(video)
        if (file == null && Downloads.offline) {
            Notice.show(if (Downloads.offlineMode) "Offline mode is on: this song is not downloaded" else "No connection, and this song is not downloaded")
            now?.let { left = it; leftAt = 0.0 }
            starting = null; playing = false; listener?.invoke()
            return
        }
        PlaybackService.start()
        if (file != null) {
            watch?.cancel()
            Page.command("pause")
            SavedPlayer.start(video!!, file)
            keep()
            return
        }
        SavedPlayer.stop()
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
        if (SavedPlayer.active) { if (playing) SavedPlayer.play() else SavedPlayer.pause() } else Page.command(if (playing) "play" else "pause")
        place = position; placeAt = SystemClock.elapsedRealtime()
        if (playing) PlaybackService.start()
    }

    fun pause() { if (playing) { place = position; playing = false; if (SavedPlayer.active) SavedPlayer.pause() else Page.command("pause"); listener?.invoke() } }
    fun resume() { if (!playing) toggle() }

    /** Next pressed: a song left early counts as skipped, and one well under way can be gone back to. */
    fun next() {
        val song = now; val at = position; val total = length
        if (song != null && left == null && !ad) {
            val early = counted != song.videoId
            if (early && at > 1 && !Extras.keepsPrivate(song)) Store.skipped(song)
            if (at >= 10 && (total <= 0 || at < total - 15)) Notice.show("Skipped ${song.title}", "Undo") {
                Store.unskip(song)
                now?.let { context = listOf(it) + context }
                before = before.dropLastWhile { it.videoId == song.videoId }
                starting = song; counted = null; send(song.videoId, null); seekTo = at
            }
        }
        skipNext()
    }

    /** Whether the song changing now was asked for, so it does not count as ended. */
    private var skipping = false

    fun skipNext() {
        skipping = true
        if (repeat == "all" && queued.isEmpty() && context.isEmpty() && whole.size > 1) { refill() }
        if (left != null) { next?.let { song -> starting = song; advance(song.videoId); send(song.videoId, null) }; return }
        // A song on the phone, or none to stream: the app itself goes on.
        if (SavedPlayer.active || Downloads.offline) { goOn(); return }
        Page.command("next")
    }

    /** The next song that can play now, started by the app. */
    private fun goOn() {
        val song = if (Downloads.offline) coming.firstOrNull { Downloads.contains(it.videoId) } else next
        if (song == null) { pause(); seek(0.0); return }
        advance(song.videoId)
        starting = song
        send(song.videoId, if (context.isEmpty() && queued.isEmpty() && radio != null) radio?.playlistId else null)
    }

    fun savedEnded() {
        skipping = false
        songEnded()
        if (repeat == "one") { SavedPlayer.seek(0.0); SavedPlayer.play(); counted = null; return }
        if (playing) goOn()
    }

    fun savedFailed() { now?.let { left = it; leftAt = 0.0 }; SavedPlayer.stop(); starting = null; playing = false; listener?.invoke() }

    fun savedReport(id: String, at: Double, long: Double, on: Boolean) {
        val song = Downloads.item(id) ?: now ?: return
        val changed = id != videoId
        if (changed) { counted = null; if (!known(id)) radio = null }
        left = null; ad = false; videoId = id
        title = song.title; artist = song.artist; album = song.album; artwork = song.thumbnail; duration = long
        place = at; placeAt = SystemClock.elapsedRealtime(); playing = on
        heard(id, changed)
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
        if (SavedPlayer.active) SavedPlayer.seek(to) else Page.command("seek", to)
        listener?.invoke()
    }

    fun cycleRepeat() {
        repeat = when (repeat) { "off" -> "all"; "all" -> "one"; else -> "off" }
        Page.run("window.__musicApp.setRepeat('$repeat')")
        if (repeat == "all" && context.isEmpty() && whole.size > 1) refill()
        keep()
    }

    private fun refill() { context = if (shuffled) Rules.spread(Store.playable(whole)) else Store.playable(whole); offerNext() }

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
            context = Rules.spread(rest)
            shuffled = true
        }
        offerNext()
        keep()
    }

    fun changeSpeed(value: Float, onlyThis: Boolean = Extras.songSpeed(now) != null) {
        Extras.keepSpeed(now, value, onlyThis)
        if (!onlyThis) Encore.prefs.edit().putFloat("speed", value).apply()
        applySpeed(value)
    }

    fun applySpeed(value: Float = Extras.songSpeed(now) ?: Encore.prefs.getFloat("speed", 1f)) {
        speed = value
        SavedPlayer.speed(value)
        Page.run("window.__musicApp.setSpeed($value, ${!Encore.prefs.getBoolean("pitchFollows", false)})")
    }

    /** Songs left before the music stops, counting the one playing. */
    var sleepSongs by mutableIntStateOf(0); private set

    fun sleep(minutes: Int?) { sleepUntil(minutes?.let { System.currentTimeMillis() + it * 60_000L }) }

    private fun sleepUntil(at: Long?) {
        sleepJob?.cancel()
        sleepSongs = 0
        sleepAt = at
        if (at != null) sleepJob = Encore.scope.launch { delay(at - System.currentTimeMillis()); pause(); sleepAt = null }
    }

    fun sleepAfter(songs: Int) { sleepUntil(null); sleepSongs = songs }
    fun sleepLonger() { sleepAt?.let { sleepUntil(it + 600_000L) } ?: run { if (sleepSongs > 0) sleepSongs++ } }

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
    fun clearQueue() = undoable("Queue cleared") { queued = emptyList() }

    /** Changes the queue, offering to put it back as it was. */
    fun undoable(text: String, edit: () -> Unit) {
        val hand = queued; val rest = context; val more = radio
        edit(); changed()
        Notice.show(text, "Undo") { queued = hand; context = rest; radio = more; changed() }
    }

    private fun others(songs: List<Item>) { if (context.isNotEmpty()) context = songs else radio = radio?.let { it.copy(items = it.items.take(it.items.indexOfFirst { song -> song.videoId == now?.videoId } + 1) + songs) } }

    /** Songs after this one, the queue by hand first. */
    val coming: List<Item> get() = queued + context.ifEmpty { upcomingRadio }

    fun drop(songs: Set<String>, text: String) = undoable(text) { queued = queued.filter { it.videoId !in songs }; others(context.ifEmpty { upcomingRadio }.filter { it.videoId !in songs }) }
    fun toTop(songs: List<Item>) = undoable("Playing next") {
        val ids = songs.map { it.videoId }.toSet()
        others(context.ifEmpty { upcomingRadio }.filter { it.videoId !in ids }); queued = songs + queued.filter { it.videoId !in ids }
    }
    fun arrange(name: String, order: (List<Item>) -> List<Item>) = undoable("Queue sorted: $name") { if (queued.size > 1) queued = order(queued) else others(order(context.ifEmpty { upcomingRadio })) }
    fun moveComing(song: Item, by: Int) {
        if (queued.any { it === song }) return moveQueued(queued.indexOfFirst { it === song }, by)
        val rest = context.ifEmpty { upcomingRadio }.toMutableList()
        val at = rest.indexOfFirst { it === song }; val to = at + by
        if (at < 0 || to !in rest.indices) return
        rest.add(to, rest.removeAt(at)); others(rest); changed()
    }
    fun shuffleAgain() { val rest = context.ifEmpty { upcomingRadio }; if (rest.size > 1) { if (order == null) order = listOfNotNull(now) + rest; context = Rules.spread(rest); shuffled = true; changed(); Notice.show("Shuffled again") } }

    /** Smart shuffle: suggestions from the radios of the list's first three songs. */
    fun smartShuffle(list: List<Item>, name: String, source: Item?) {
        shuffle(list, name, source)
        val mine = source
        Encore.scope.launch {
            val picks = Suggest.from(list.shuffled().take(3), list.mapNotNull { it.videoId }.toSet(), 30)
            if (fromList != mine || picks.isEmpty()) return@launch
            val (mixed, added) = Rules.mixIn(context, picks)
            context = mixed; suggested = added; changed()
        }
    }
    fun keepSuggestion(song: Item) { suggested = suggested - setOfNotNull(song.videoId) }

    /** Another kind of this radio after the song, which carries on. */
    fun tune(tuning: Tuning) {
        val id = now?.videoId ?: return
        Encore.scope.launch {
            val new = runCatching { Music.queue(id, tuning.playlistId, tuning.params) }.getOrNull() ?: return@launch Notice.show("The radio did not change")
            undoable("Radio: ${tuning.title}") { context = emptyList(); radio = new; context = new.items.filter { it.videoId != id } }
        }
    }

    // Set aside

    var aside by mutableStateOf(runCatching { JSONObject(Encore.prefs.getString("aside", null) ?: "") }.getOrNull()); private set
    val asideName: String? get() = aside?.let { it.str("from") ?: Item.from(it.obj("song"))?.title }

    /** Keeps this queue for later, and takes back the one kept before. */
    fun swapAside() {
        val back = aside
        aside = state(); Encore.prefs.edit().putString("aside", aside.toString()).apply()
        if (back == null) { pause(); left = null; videoId = null; title = ""; queued = emptyList(); fresh(emptyList(), null, null); Notice.show("Queue set aside") } else { pause(); videoId = null; title = ""; use(back); toggle() }
        keep()
    }

    private fun changed() { offerNext(); keep() }

    /** The song heard long enough to count, kept on the phone at its end when Settings asks for that. */
    private var finished: Item? = null

    private fun songEnded() {
        if (skipping) { skipping = false; return }
        finished?.takeIf { Encore.prefs.getBoolean("keepPlayed", false) }?.let { Downloads.add(listOf(it)) }
        finished = null
        if (sleepSongs > 0) { sleepSongs--; if (sleepSongs == 0) pause() }
    }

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
        applySpeed()
        offerNext()
        if (!opened) { opened = true; if (left != null && Encore.prefs.getBoolean("resumeOnOpen", false) && !Encore.app.getSystemService(android.media.AudioManager::class.java).isMusicActive) toggle() }
    }
    private var opened = false

    fun event(name: String, detail: Any?) {
        when (name) {
            "upNextStarted" -> (detail as? String)?.let { id ->
                val song = (queued + context).firstOrNull { it.videoId == id }
                advance(id)
                starting = song
                askedAt = SystemClock.elapsedRealtime()
                songEnded()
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
        if (repeat == "all" && queued.isEmpty() && context.isEmpty() && whole.size > 1) context = whole.filter { it.videoId !in suggested }.let { if (shuffled) Rules.spread(it) else it }
        offerNext()
        keep()
    }

    fun report(message: JSONObject) {
        loggedIn = message.optBoolean("loggedIn")
        if (SavedPlayer.active) return
        message.optBoolean("adShowing").let { if (it && !ad) adsRemoved++; ad = it }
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
        // The page's own next song started by itself; one of the app's is counted when it says so.
        if (changed && videoId != null && starting == null) songEnded()
        left = null
        if (changed) { counted = null; if (!known(id)) radio = null }
        videoId = id ?: videoId
        title = name; artist = message.str("artist") ?: ""; album = message.str("album") ?: ""; artwork = message.str("artwork")
        duration = message.optDouble("duration", 0.0)
        place = message.optDouble("position", 0.0); placeAt = SystemClock.elapsedRealtime()
        playing = message.optBoolean("playing")
        heard(id, changed)
    }

    /** What follows from the song playing now, from the page or the phone. */
    private fun heard(id: String?, changed: Boolean) {
        if (starting?.videoId == id && duration > 0) {
            starting = null
            if (seekTo == 0.0) seekTo = Extras.placeOf(id) ?: 0.0
            if (seekTo > 0) { seek(seekTo); seekTo = 0.0 }
        }
        if (changed) { applySpeed(); Extras.started(id) }
        if ((changed || radio == null) && !Downloads.offline) loadRadio()
        now?.let { song ->
            if (playing && counted != id && place >= if (duration > 0) minOf(30.0, duration / 2) else 30.0) { counted = id; finished = song; if (!Extras.keepsPrivate(song)) Store.played(song, from) }
            Extras.follow(song, place, duration, playing, changed)
            if (playing && Store.isBlocked(song) && changed && song.videoId != chosen) skipNext()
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

    private fun state(): JSONObject = JSONObject().putOpt("song", now?.toJson()).put("at", position).putOpt("from", from).putOpt("list", fromList?.toJson()).put("repeat", repeat)
            .put("queued", queued.json()).put("context", context.take(500).json())

    private fun keep() {
        val state = state()
        Encore.prefs.edit().putString("playing", state.toString()).apply()
    }

    private fun recall() {
        val state = runCatching { JSONObject(Encore.prefs.getString("playing", null) ?: return) }.getOrNull() ?: return
        use(state)
    }

    private fun use(state: JSONObject) {
        fun items(key: String) = state.items(key)
        left = Item.from(state.obj("song")); leftAt = state.optDouble("at", 0.0)
        queued = items("queued"); context = items("context"); whole = listOfNotNull(left) + context
        from = state.str("from"); fromList = Item.from(state.obj("list")); repeat = state.str("repeat") ?: "off"
    }

    fun shareLink(song: Item) = Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, Share.link(song)), null)
}
