package com.akshat.encore

import android.net.Uri
import java.net.HttpURLConnection
import java.net.URL
import kotlin.math.abs
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/** YouTube Music's catalogue, asked for through the page. Pages seen are kept for a while. */
object Music {
    private val kept = object : LinkedHashMap<String, Pair<Long, Any>>(32, 0.75f, true) {
        override fun removeEldestEntry(eldest: Map.Entry<String, Pair<Long, Any>>) = size > 40
    }

    fun forget() = kept.clear()

    @Suppress("UNCHECKED_CAST")
    private suspend fun <T : Any> ask(endpoint: String, body: JSONObject, minutes: Int = 30, parse: (JSONObject) -> T): T {
        val key = "$endpoint|$body|${Player.loggedIn}"
        kept[key]?.takeIf { System.currentTimeMillis() - it.first < minutes * 60_000L }?.let { return it.second as T }
        var last: Exception? = null
        repeat(2) { attempt ->
            try {
                val answer = Page.request(endpoint, body)
                val value = withContext(Dispatchers.Default) { parse(answer) }
                if (minutes > 0) kept[key] = System.currentTimeMillis() to value
                return value
            } catch (stopped: kotlinx.coroutines.TimeoutCancellationException) {
                last = PageError("YouTube Music did not answer.")
            } catch (stopped: kotlinx.coroutines.CancellationException) {
                throw stopped
            } catch (problem: Exception) {
                last = problem
            }
            if (attempt == 0) delay(800)
        }
        throw last ?: PageError("YouTube Music did not answer.")
    }

    private fun browse(id: String, params: String? = null) = JSONObject().put("browseId", id).putOpt("params", params)

    suspend fun home(chip: Chip?): HomeFeed = ask("browse", browse("FEmusic_home", chip?.params)) { Parser.home(it) }
    suspend fun moreHome(token: String): HomeFeed = ask("browse", JSONObject().put("continuation", token)) { Parser.home(it) }
    suspend fun moods(): List<MoodGroup> = ask("browse", browse("FEmusic_moods_and_genres"), 600) { Parser.moods(it) }
    suspend fun shelves(id: String, params: String?): List<Shelf> = ask("browse", browse(id, params)) { Parser.shelves(it) }
    suspend fun search(text: String): Results = ask("search", JSONObject().put("query", text)) { Parser.search(it) }
    suspend fun search(text: String, filter: Filter): List<Item> =
        ask("search", JSONObject().put("query", text).putOpt("params", filter.params)) { root -> Parser.items(root).distinctBy { it.id } }
    suspend fun suggestions(text: String): Suggestions = ask("music/get_search_suggestions", JSONObject().put("input", text)) { Parser.suggestions(it) }
    suspend fun artist(id: String): Artist = ask("browse", browse(id)) { Parser.artist(it) ?: throw PageError("This artist's page did not load.") }

    suspend fun collection(id: String): Collection {
        val page = ask("browse", browse(id)) { Parser.collection(it) ?: throw PageError("This list did not load.") }
        // Long playlists send the rest in parts.
        var tracks = page.tracks
        var token = page.continuation
        var parts = 0
        while (token != null && parts < 20) {
            val more = runCatching { ask("browse", JSONObject().put("continuation", token)) { Parser.moreTracks(it).let { (items, next) -> More(items, next) } } }.getOrNull() ?: break
            tracks = tracks + more.items.map { it.copy(playlistId = it.playlistId ?: page.playlistId) }
            token = more.next.takeIf { it != token }
            parts++
        }
        return page.copy(tracks = tracks)
    }

    private data class More(val items: List<Item>, val next: String?)

    suspend fun queue(videoId: String, playlistId: String?): Queue? =
        ask("next", JSONObject().put("videoId", videoId).putOpt("playlistId", playlistId).put("isAudioOnly", true), 5) { Asked(Parser.queue(it)) }.queue

    private data class Asked<T>(val queue: T?)

    /** Playlists and albums saved in the signed-in account. */
    suspend fun accountLists(): List<Item> = listOf("FEmusic_liked_playlists", "FEmusic_liked_albums").flatMap { id ->
        runCatching { ask("browse", browse(id), 10) { root -> Parser.items(root).filter { it.kind == Kind.playlist || it.kind == Kind.album } } }.getOrDefault(emptyList())
    }.distinctBy { it.listKey }

    // Lyrics

    data class Line(val time: Double, val text: String)
    data class Lyrics(val lines: List<Line>, val plain: String, val source: String)

    /**
     * Lyrics from LRCLIB, as in the iPhone app: it is sent only the song's title, artist, album and
     * length, and can be turned off in Settings. Without a match, YouTube Music's own plain lyrics.
     */
    suspend fun lyrics(song: Item): Lyrics? {
        val id = song.videoId ?: return null
        val key = "lyrics|$id"
        (kept[key]?.second as? Lyrics)?.let { return it }
        val found = lrclib(song) ?: runCatching {
            val page = queue(id, null)?.lyricsId ?: return@runCatching null
            Parser.lyrics(Page.request("browse", browse(page)))?.let { Lyrics(emptyList(), it, "YouTube Music") }
        }.getOrNull()
        if (found != null) kept[key] = System.currentTimeMillis() to found
        return found
    }

    private suspend fun lrclib(song: Item): Lyrics? {
        if (!Encore.prefs.getBoolean("syncedLyrics", true) || song.artist.isEmpty()) return null
        // "Song (Official Video)" is not how the database names it.
        val title = song.title.replace(Regex("\\s*[(\\[](official|lyric|audio|video|visuali[sz]er|remaster|hd|4k)[^)\\]]*[)\\]]", RegexOption.IGNORE_CASE), "")
        val url = Uri.parse("https://lrclib.net/api/search").buildUpon()
            .appendQueryParameter("track_name", title).appendQueryParameter("artist_name", song.artist.substringBefore(" & ").substringBefore(", ")).build()
        val records = withContext(Dispatchers.IO) {
            runCatching {
                val connection = URL(url.toString()).openConnection() as HttpURLConnection
                connection.connectTimeout = 8000
                connection.readTimeout = 8000
                connection.setRequestProperty("User-Agent", "MusicApp/${BuildInfo.version} (personal use)")
                try { if (connection.responseCode == 200) JSONArray(connection.inputStream.bufferedReader().readText()).list() else emptyList() } finally { connection.disconnect() }
            }.getOrDefault(emptyList())
        }.filterIsInstance<JSONObject>()
        // The recording whose length fits, timed lyrics before plain ones.
        val fits = records.filter { song.duration == null || abs(it.optDouble("duration", 0.0) - song.duration) <= 8 }
        fits.firstNotNullOfOrNull { record -> record.str("syncedLyrics")?.let { lines(it) }?.takeIf { it.isNotEmpty() } }
            ?.let { return Lyrics(it, it.joinToString("\n") { line -> line.text }, "LRCLIB") }
        return fits.firstNotNullOfOrNull { it.str("plainLyrics")?.ifBlank { null } }?.let { Lyrics(emptyList(), it, "LRCLIB") }
    }

    private val stamp = Regex("\\[(\\d+):(\\d+(?:\\.\\d+)?)]")

    fun lines(lrc: String): List<Line> = lrc.lines().flatMap { raw ->
        val text = raw.replace(stamp, "").replace(Regex("<\\d+:\\d+(?:\\.\\d+)?>"), "").trim()
        stamp.findAll(raw).map { Line(it.groupValues[1].toInt() * 60 + it.groupValues[2].toDouble(), text) }
    }.sortedBy { it.time }
}
