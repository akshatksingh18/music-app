package com.akshat.encore

import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.util.zip.ZipInputStream
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/** Lists and listening history from files the user picks: Spotify's own export, CSV and M3U. */
object Import {
    data class Listing(val name: String, val tracks: List<Rules.Track>, val likes: Boolean = false)
    data class Heard(val title: String, val artist: String, val at: Instant, val seconds: Double)
    data class Found(val lists: List<Listing> = emptyList(), val heard: List<Heard> = emptyList())

    var found by mutableStateOf<Found?>(null); private set
    var done by mutableIntStateOf(0); private set
    var total by mutableIntStateOf(0); private set
    var missing by mutableStateOf(listOf<Rules.Track>()); private set
    var result by mutableStateOf<String?>(null); private set
    private var job: Job? = null
    val working: Boolean get() = job?.isActive == true

    fun read(files: List<Uri>) {
        found = null; result = null; missing = emptyList()
        Encore.scope.launch {
            val all = withContext(Dispatchers.IO) { files.flatMap { uri -> runCatching { texts(uri) }.getOrDefault(emptyList()) } }
            val parsed = withContext(Dispatchers.Default) { all.map { (name, text) -> runCatching { parse(name, text) }.getOrDefault(Found()) } }
            found = Found(parsed.flatMap { it.lists }, parsed.flatMap { it.heard })
        }
    }

    private fun texts(uri: Uri): List<Pair<String, String>> {
        val files = Encore.app.contentResolver
        val name = files.query(uri, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null)?.use { if (it.moveToFirst()) it.getString(0) else null } ?: "Import"
        val bytes = files.openInputStream(uri)!!.use { it.readBytes() }
        if (bytes.size > 3 && bytes[0] == 'P'.code.toByte() && bytes[1] == 'K'.code.toByte()) {
            val inside = mutableListOf<Pair<String, String>>()
            ZipInputStream(bytes.inputStream()).use { zip -> while (true) { val entry = zip.nextEntry ?: break; if (!entry.isDirectory && Regex("(?i).*\\.(json|csv|m3u8?)$").matches(entry.name)) inside += entry.name.substringAfterLast('/') to zip.readBytes().decodeToString() } }
            return inside
        }
        return listOf(name to bytes.decodeToString())
    }

    fun parse(name: String, text: String): Found {
        val title = name.substringBeforeLast('.')
        val start = text.trimStart('\uFEFF', ' ', '\n', '\r', '\t')
        if (start.startsWith("[")) return Found(heard = heard(JSONArray(start)))
        if (start.startsWith("{")) {
            val json = JSONObject(start)
            fun track(song: JSONObject?, title: String, artist: String, album: String) = song?.str(title)?.let { Rules.Track(it, song.str(artist) ?: "", song.str(album) ?: "") }
            val likes = json.arr("tracks").mapNotNull { track(it as? JSONObject, "track", "artist", "album") }
            val lists = json.arr("playlists").mapNotNull { it as? JSONObject }.map { list -> Listing(list.str("name") ?: "Playlist", list.arr("items").mapNotNull { track((it as? JSONObject)?.obj("track"), "trackName", "artistName", "albumName") }) }
            return Found((if (likes.isEmpty()) emptyList() else listOf(Listing("Liked songs from Spotify", likes, true))) + lists.filter { it.tracks.isNotEmpty() })
        }
        val tracks = if (start.startsWith("#EXTM3U") || name.contains(".m3u", true)) Rules.m3u(text) else Rules.csv(text)
        return if (tracks.isEmpty()) Found() else Found(listOf(Listing(title, tracks)))
    }

    private val minute = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm")
    private fun heard(all: JSONArray): List<Heard> = all.list().mapNotNull { one ->
        val play = one as? JSONObject ?: return@mapNotNull null
        val seconds = play.optDouble("msPlayed", play.optDouble("ms_played", 0.0)) / 1000
        val at = play.str("endTime")?.let { runCatching { LocalDateTime.parse(it, minute).toInstant(ZoneOffset.UTC) }.getOrNull() } ?: play.str("ts")?.let { runCatching { Instant.parse(it) }.getOrNull() }
        val title = play.str("trackName") ?: play.str("master_metadata_track_name"); val artist = play.str("artistName") ?: play.str("master_metadata_album_artist_name")
        if (title == null || at == null || seconds < 30) null else Heard(title, artist ?: "", at, seconds)
    }

    private suspend fun match(track: Rules.Track): Item? {
        if (track.videoId != null) Music.song(track.videoId)?.let { return it }
        for (turn in 1..3) {
            val answer = runCatching { Music.search("${track.title} ${track.artist}".trim(), Filter.Songs) }
            if (answer.isSuccess) return Rules.match(track, answer.getOrThrow())
            delay(4000L * turn)
        }
        return null
    }

    /** Looks each song up on YouTube Music; lists already made stay when it is stopped. */
    fun start(lists: List<Listing>, history: Boolean) {
        val heard = if (history) found?.heard ?: emptyList() else emptyList()
        val months = heard.groupBy { Month.key(it.at) }.map { (month, plays) -> month(month, plays) }
        val tops = months.flatMap { month -> month.songs.take(10).map { it.first } }.distinctBy { it.title to it.artist }
        total = lists.sumOf { it.tracks.size } + tops.size; done = 0; missing = emptyList(); result = null
        job = Encore.scope.launch {
            var added = 0
            for (list in lists) {
                val songs = mutableListOf<Item>()
                for (track in list.tracks) { val song = match(track); if (song != null) songs += song else missing = missing + track; done++; delay(250) }
                added += songs.size
                if (list.likes) Store.like(songs) else Store.create(list.name, songs)
            }
            if (months.isNotEmpty()) {
                Store.importMonths(months)
                for (song in tops) {
                    val real = match(Rules.Track(song.title, song.artist)); done++
                    if (real != null) Store.changeSpotifyMonths { month -> month.copy(songs = month.songs.map { if (it.first.title == song.title && it.first.artist == song.artist) real to it.second else it }) }
                    delay(250)
                }
            }
            result = listOfNotNull(if (lists.isNotEmpty()) "Added ${songs(added)}." else null, if (months.isNotEmpty()) "${heard.size} plays from ${months.size} months are in Your stats." else null, if (missing.isNotEmpty()) "${missing.size} were not found." else null).joinToString(" ")
            found = null
        }
    }

    private fun month(month: String, plays: List<Heard>): Month {
        val list = plays.map { Play(Item(Kind.song, it.title, it.artist, it.artist, duration = it.seconds), it.at) }
        return Month.of(month, list)
    }

    fun stop() { job?.cancel(); job = null; result = "Stopped. What was added stays."; found = null }
    fun clear() { found = null; result = null; missing = emptyList() }
}
