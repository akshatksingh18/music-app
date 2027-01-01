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
    suspend fun search(text: String, filter: Filter): List<Item> = if (filter == Filter.Videos) search(text).rest[Kind.video] ?: emptyList() else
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

    suspend fun queue(videoId: String, playlistId: String?, params: String? = null): Queue? =
        ask("next", JSONObject().put("videoId", videoId).putOpt("playlistId", playlistId).putOpt("params", params).put("isAudioOnly", true), 5) { Asked(Parser.queue(it)) }.queue

    /** The song's own details, as a pasted link gives only its video. */
    suspend fun song(videoId: String): Item? = queue(videoId, null)?.items?.firstOrNull { it.videoId == videoId }

    suspend fun credits(videoId: String): List<Pair<String, List<String>>> = ask("browse", browse("MPTC$videoId")) { Parser.credits(it) }
    suspend fun related(videoId: String): List<Shelf> = queue(videoId, null)?.relatedId?.let { shelves(it, null) } ?: emptyList()

    private data class Asked<T>(val queue: T?)

    /** Playlists and albums saved in the signed-in account. */
    suspend fun accountLists(): List<Item> = listOf("FEmusic_liked_playlists", "FEmusic_liked_albums").flatMap { id ->
        runCatching { ask("browse", browse(id), 10) { root -> Parser.items(root).filter { it.kind == Kind.playlist || it.kind == Kind.album } } }.getOrDefault(emptyList())
    }.distinctBy { it.listKey }

    /** A list's answers, part by part, always asked anew: account sync must not act on a kept page. */
    suspend fun pages(id: String, each: (JSONObject) -> Unit) {
        var body = browse(id)
        var last: String? = null
        for (part in 0 until 60) {
            val answer = Page.request("browse", body)
            each(answer)
            val token = Parser.anyToken(answer)
            if (token == null || token == last) return
            last = token
            body = JSONObject().put("continuation", token)
            delay(400)
        }
    }

    /** Songs liked in the signed-in account, newest first. */
    suspend fun accountLikes(): List<Item> {
        val found = mutableListOf<Item>()
        pages("VLLM") { answer -> found += Parser.collection(answer)?.tracks?.ifEmpty { null } ?: Parser.moreTracks(answer).let { (items, _) -> items } }
        return found
    }

    // Lyrics

    data class Line(val time: Double, val text: String)
    data class Lyrics(val lines: List<Line>, val plain: String, val source: String) {
        val texts: List<String> get() = if (lines.isNotEmpty()) lines.map { it.text } else plain.lines()
        /** LRCLIB says the song has no words. */
        val instrumental: Boolean get() = plain.isBlank()
    }
    data class Version(val title: String, val artist: String, val album: String, val length: Double, val lyrics: Lyrics)

    /**
     * Lyrics from LRCLIB, as in the iPhone app: it is sent only the song's title, artist, album and
     * length, and can be turned off in Settings. Without timed ones, YouTube Music's own plain lyrics.
     */
    suspend fun lyrics(song: Item): Lyrics? {
        val id = song.videoId ?: return null
        LyricsKept.pick(id)?.let { return it }
        Downloads.lyrics(id)?.let { return it }
        val key = "lyrics|$id"
        (kept[key]?.second as? Lyrics)?.let { return it }
        val fits = versions(song).filter { song.duration == null || it.length <= 0 || abs(it.length - song.duration) <= 8 }.map { it.lyrics }
        val found = fits.firstOrNull { it.lines.isNotEmpty() } ?: runCatching {
            val page = queue(id, null)?.lyricsId ?: return@runCatching null
            Parser.lyrics(Page.request("browse", browse(page)))?.let { Lyrics(emptyList(), it, "YouTube Music") }
        }.getOrNull() ?: fits.firstOrNull { !it.instrumental } ?: fits.firstOrNull()
        if (found != null) kept[key] = System.currentTimeMillis() to found
        return found
    }

    /** Every version LRCLIB has for a song. */
    suspend fun versions(song: Item): List<Version> {
        if (!Encore.prefs.getBoolean("syncedLyrics", true) || song.artist.isEmpty()) return emptyList()
        // "Song (Official Video)" is not how the database names it.
        val title = song.title.replace(Regex("\\s*[(\\[](official|lyric|audio|video|visuali[sz]er|remaster|hd|4k)[^)\\]]*[)\\]]", RegexOption.IGNORE_CASE), "")
        val url = Uri.parse("https://lrclib.net/api/search").buildUpon()
            .appendQueryParameter("track_name", title).appendQueryParameter("artist_name", Rules.mainArtist(song)).build()
        val records = Web.get(url.toString())?.let { runCatching { JSONArray(it).list() }.getOrNull() } ?: return emptyList()
        return records.filterIsInstance<JSONObject>().mapNotNull { record ->
            val timed = record.str("syncedLyrics")?.let { lines(it) } ?: emptyList()
            val plain = if (timed.isNotEmpty()) timed.joinToString("\n") { it.text } else record.str("plainLyrics") ?: ""
            if (plain.isBlank() && !record.optBoolean("instrumental")) null else Version(record.str("trackName") ?: "", record.str("artistName") ?: "", record.str("albumName") ?: "", record.optDouble("duration", 0.0), Lyrics(timed, plain, "LRCLIB"))
        }
    }

    private val stamp = Regex("\\[(\\d+):(\\d+(?:\\.\\d+)?)]")

    fun lines(lrc: String): List<Line> = lrc.lines().flatMap { raw ->
        val text = raw.replace(stamp, "").replace(Regex("<\\d+:\\d+(?:\\.\\d+)?>"), "").trim()
        stamp.findAll(raw).map { Line(it.groupValues[1].toInt() * 60 + it.groupValues[2].toDouble(), text) }
    }.sortedBy { it.time }
}
