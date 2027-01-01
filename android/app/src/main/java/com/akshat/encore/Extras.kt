package com.akshat.encore

import android.net.Uri
import android.os.SystemClock
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.time.LocalDate
import java.time.LocalTime
import java.time.temporal.IsoFields
import kotlinx.coroutines.*
import org.json.JSONObject

/** What the player does beside playing: repeating a part, private plays, places in long mixes, skipped parts and night hours. */
object Extras {
    // Private session

    private var privateFrom by mutableStateOf(Encore.prefs.getLong("privateAt", 0))
    /** Ends six hours after its last song, or when turned off. */
    var privateSession: Boolean
        get() = System.currentTimeMillis() - privateFrom < 6 * 3600_000L
        set(on) { privateFrom = if (on) System.currentTimeMillis() else 0; Encore.prefs.edit().putLong("privateAt", privateFrom).apply() }

    fun keepsPrivate(song: Item): Boolean = privateSession || Store.isPrivate(song) || Store.ofList(Player.fromList?.browseId)?.let { list -> list.playsPrivate && list.items.any { it.videoId == song.videoId } } == true

    // Repeat a part

    data class Part(val videoId: String, val start: Double, val end: Double? = null)
    var part by mutableStateOf<Part?>(null); private set
    private var partJob: Job? = null

    fun startPart() { Player.now?.videoId?.let { part = Part(it, Player.position) } }
    fun endPart() {
        val open = part ?: return
        val end = Player.position.coerceAtMost((Player.length - 1).coerceAtLeast(0.0))
        if (end - open.start < 2) return Notice.show("Play on a little before ending the part")
        part = open.copy(end = end)
        Player.seek(open.start)
        partJob?.cancel()
        partJob = Encore.scope.launch {
            while (isActive) {
                val now = part?.takeIf { it.videoId == Player.now?.videoId } ?: break
                if (Player.playing && Player.position >= (now.end ?: break)) Player.seek(now.start)
                delay(150)
            }
        }
    }
    fun stopPart() { part = null; partJob?.cancel() }

    // Speed for one song

    private val speeds = LinkedHashMap<String, Float>().apply { runCatching { JSONObject(Encore.prefs.getString("songSpeeds", "{}")!!).let { all -> all.keys().forEach { put(it, all.optDouble(it, 1.0).toFloat()) } } } }
    fun songSpeed(song: Item?): Float? = song?.videoId?.let { speeds[it] }
    fun keepSpeed(song: Item?, value: Float, only: Boolean) {
        val id = song?.videoId ?: return
        speeds.remove(id)
        if (only) speeds[id] = value
        while (speeds.size > 300) speeds.remove(speeds.keys.first())
        Encore.prefs.edit().putString("songSpeeds", JSONObject(speeds as Map<*, *>).toString()).apply()
    }

    // Long mixes carry on

    private val places = LinkedHashMap<String, Double>().apply { runCatching { JSONObject(Encore.prefs.getString("longPlaces", "{}")!!).let { all -> all.keys().forEach { put(it, all.optDouble(it, 0.0)) } } } }
    private var savedAt = 0L
    fun placeOf(id: String?): Double? = if (Encore.prefs.getBoolean("longMixes", true)) places[id] else null

    private fun notePlace(id: String, at: Double, length: Double) {
        if (length < 1200 || at < 60 || SystemClock.elapsedRealtime() - savedAt < 5000) return
        savedAt = SystemClock.elapsedRealtime()
        places.remove(id)
        if (at < length - 60) places[id] = at
        while (places.size > 30) places.remove(places.keys.first())
        Encore.prefs.edit().putString("longPlaces", JSONObject(places as Map<*, *>).toString()).apply()
    }

    // Following the song

    fun started(id: String?) {
        Progress.note(Player.fromList, id)
        if (part?.videoId != id) stopPart()
        if (id != null) skipParts(id)
        nightTimer()
    }

    fun follow(song: Item, at: Double, length: Double, playing: Boolean, changed: Boolean) {
        val id = song.videoId ?: return
        if (playing) notePlace(id, at, length)
        if (privateSession && playing && changed) privateSession = true
        Scrobbler.follow(song, at, length, playing, changed)
    }

    /** The parts of a music video that are not music, looked up with four characters of the video's hash only. */
    private fun skipParts(id: String) {
        if (!Encore.prefs.getBoolean("skipParts", true)) return
        Encore.scope.launch {
            val prefix = MessageDigest.getInstance("SHA-256").digest(id.toByteArray()).joinToString("") { "%02x".format(it) }.take(4)
            val url = Uri.parse("https://sponsor.ajay.app/api/skipSegments/$prefix").buildUpon().appendQueryParameter("categories", "[\"music_offtopic\"]").appendQueryParameter("actionType", "skip").build()
            val parts = Rules.parts(Web.get(url.toString()) ?: return@launch, id)
            if (parts.isNotEmpty() && Player.now?.videoId == id) Page.run("window.__musicApp.setSkips('$id', ${parts.joinToString(",", "[", "]") { "{start:${it.first},end:${it.second}}" }})")
        }
    }

    // Night hours

    private var offFor: String? = null
    private fun nightTimer() {
        if (!Bedtime.on || Player.sleeps || offFor == night() || !Bedtime.holds(LocalTime.now().toSecondOfDay() / 60)) return
        Player.sleep(Bedtime.minutes)
        Notice.show("Bedtime: music pauses at ${LocalTime.now().plusMinutes(Bedtime.minutes.toLong()).format(java.time.format.DateTimeFormatter.ofPattern("h:mm a"))}", "Undo") { timerOff(); Player.sleep(null) }
    }
    /** Turning the timer off by hand lasts that night. */
    fun timerOff() { offFor = night() }
    private fun night() = LocalDate.now().minusDays(if (LocalTime.now().hour < 12) 1 else 0).toString()
}

/** The night hours in which the sleep timer starts by itself; times are minutes of the day. */
object Bedtime {
    var on by mutableStateOf(Encore.prefs.getBoolean("bedtime", false)); private set
    var from by mutableStateOf(Encore.prefs.getInt("bedtimeFrom", 22 * 60)); private set
    var until by mutableStateOf(Encore.prefs.getInt("bedtimeUntil", 5 * 60)); private set
    var minutes by mutableStateOf(Encore.prefs.getInt("bedtimeMinutes", 45)); private set
    fun change(on: Boolean = this.on, from: Int = this.from, until: Int = this.until, minutes: Int = this.minutes) {
        this.on = on; this.from = from; this.until = until; this.minutes = minutes
        Encore.prefs.edit().putBoolean("bedtime", on).putInt("bedtimeFrom", from).putInt("bedtimeUntil", until).putInt("bedtimeMinutes", minutes).apply()
    }
    fun holds(at: Int) = if (from <= until) at in from until until else at >= from || at < until
}

/** Today's ads: entries taken out of the page's data, and ads that started all the same. */
object Ads {
    private var turn by mutableIntStateOf(0)
    private fun count(what: String) = turn.let { Encore.prefs.getString("ads:$what", null)?.split(" ")?.takeIf { it[0] == LocalDate.now().toString() }?.get(1)?.toInt() ?: 0 }
    val removed: Int get() = count("removed")
    val played: Int get() = count("played")
    fun add(what: String, count: Int) { Encore.prefs.edit().putString("ads:$what", "${LocalDate.now()} ${count(what) + count}").apply(); turn++ }
}

/** Small requests outside YouTube Music, without cookies. */
object Web {
    suspend fun get(url: String): String? = withContext(Dispatchers.IO) {
        runCatching {
            val connection = URL(url).openConnection() as HttpURLConnection
            connection.connectTimeout = 8000; connection.readTimeout = 10_000; connection.useCaches = false
            connection.setRequestProperty("User-Agent", "MusicApp/${BuildInfo.version} (personal use)")
            try { if (connection.responseCode == 200) connection.inputStream.bufferedReader().readText() else null } finally { connection.disconnect() }
        }.getOrNull()
    }
}

/** Songs to offer, from the radios of songs you have. */
object Suggest {
    suspend fun from(seeds: List<Item>, known: Set<String>, count: Int): List<Item> = coroutineScope {
        val radios = seeds.mapNotNull { it.videoId }.map { id -> async { runCatching { Music.queue(id, "RDAMVM$id") }.getOrNull()?.items?.drop(1) ?: emptyList() } }.awaitAll()
        Rules.pick(radios.map { Store.suggestable(it) }, known, count)
    }

    private fun known(): Set<String> = (Store.history.map { it.item } + Store.liked + (Store.months + Store.spotifyMonths).flatMap { month -> month.songs.map { it.first } }).mapNotNull { it.videoId }.toSet()

    var discover by mutableStateOf(listOf<Item>()); private set
    var basis by mutableStateOf<String?>(null); private set

    /** Other picks for Discover, asked for by hand. */
    fun renew() { Encore.scope.launch { val before = discover; refresh(again = true); Notice.show(if (discover == before) "No new picks right now" else "Discover has ${discover.size} new picks") } }

    /** Discover: new songs once a week from three of the month's top songs, or led by one song. */
    suspend fun refresh(lead: Item? = null, again: Boolean = false) {
        val week = LocalDate.now().let { "${it.get(IsoFields.WEEK_BASED_YEAR)}-${it.get(IsoFields.WEEK_OF_WEEK_BASED_YEAR)}" }
        val kept = runCatching { JSONObject(Encore.prefs.getString("discover", "{}")!!) }.getOrDefault(JSONObject())
        if (lead == null && !again && kept.str("week") == week) { discover = kept.items("songs"); basis = kept.str("basis"); return }
        val round = if (again) kept.optInt("round") + 1 else 0
        val top = Mixes.counted(Store.history.filter { it.at >= Mixes.ago(30) }).map { it.first }.take(10).filter { it.videoId != lead?.videoId }
        if (top.size < 3 && lead == null) return
        val start = (LocalDate.now().get(IsoFields.WEEK_OF_WEEK_BASED_YEAR) + round) * 3
        val seeds = (listOfNotNull(lead) + top.indices.map { top[(start + it) % top.size] }).take(3)
        val picks = from(seeds, known(), 30)
        if (picks.isEmpty()) return
        discover = picks
        basis = "Based on " + seeds.map { it.title }.let { if (it.size > 1) it.dropLast(1).joinToString(", ") + " and " + it.last() else it.first() }
        Encore.prefs.edit().putString("discover", JSONObject().put("week", week).put("round", round).put("basis", basis).put("songs", picks.json()).toString()).apply()
    }
}
