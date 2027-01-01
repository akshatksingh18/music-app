package com.akshat.encore

import java.time.Instant
import java.time.temporal.ChronoUnit
import kotlin.math.abs
import kotlin.math.min
import kotlin.random.Random

/** Rules without screens, ports of the iPhone app's `MusicCore` with the same limits. */
object Rules {
    // Artists

    private val joiners = Regex(" & |, | feat\\. | ft\\. | featuring ", RegexOption.IGNORE_CASE)

    fun line(item: Item): String = item.artist.ifEmpty { item.subtitle }.substringBefore(" • ").trim()
    fun credited(item: Item): List<String> = line(item).split(joiners).map { it.trim() }.filter { it.isNotEmpty() }
    fun mainArtist(item: Item): String = if (item.kind == Kind.artist) item.title else credited(item).firstOrNull() ?: ""

    /** Among a song's credited artists, so features count; the whole line counts as one name too. */
    fun isBy(item: Item, name: String, id: String? = null): Boolean {
        if (id != null && item.artistId == id) return true
        val wanted = Item.plain(name.trim())
        return wanted.isNotEmpty() && (credited(item) + line(item)).any { Item.plain(it) == wanted }
    }

    fun byAny(item: Item, artists: List<Item>) = artists.any { isBy(item, it.title, it.browseId) }
    fun sameArtist(artist: Item, name: String, id: String?) = if (id != null && artist.browseId != null) id == artist.browseId else Item.plain(artist.title) == Item.plain(name)

    /** The artists with at least [least] songs in a list, most first, as its chips. */
    fun chips(items: List<Item>, least: Int = 3, limit: Int = 8): List<String> =
        items.map { mainArtist(it) }.filter { it.isNotEmpty() }.groupBy { Item.plain(it) }.values.filter { it.size >= least }.sortedByDescending { it.size }.take(limit).map { it.first() }

    // Lists

    /** Later copies of a song: the same one, or the same title by the same main artist. */
    fun duplicates(items: List<Item>): Set<Int> {
        val ids = mutableSetOf<String>(); val names = mutableSetOf<String>(); val copies = mutableSetOf<Int>()
        items.forEachIndexed { at, item ->
            val name = Item.plain(item.title) + "\u0001" + Item.plain(mainArtist(item))
            val newId = item.videoId == null || ids.add(item.videoId)
            if (!names.add(name) || !newId) copies += at
        }
        return copies
    }

    private fun sortable(name: String) = Item.plain(name.dropWhile { !it.isLetterOrDigit() }.ifEmpty { name })

    enum class Sort(val title: String) { Own("Your order"), Title("Title"), Artist("Artist"), Album("Album"), Most("Most played"), Recent("Recently played") }

    fun sorted(items: List<Item>, by: Sort, history: List<Play> = emptyList()): List<Item> = when (by) {
        Sort.Own -> items
        Sort.Title -> items.sortedBy { sortable(it.title) }
        Sort.Artist -> items.sortedWith(compareBy({ sortable(it.artist) }, { sortable(it.title) }))
        Sort.Album -> items.sortedWith(compareBy({ sortable(it.album) }, { sortable(it.title) }))
        Sort.Most -> history.groupingBy { it.item.videoId }.eachCount().let { counts -> items.sortedByDescending { counts[it.videoId] ?: 0 } }
        Sort.Recent -> history.withIndex().groupBy { it.value.item.videoId }.mapValues { it.value.first().index }.let { places -> items.sortedBy { places[it.videoId] ?: Int.MAX_VALUE } }
    }

    fun length(items: List<Item>): String {
        val known = items.mapNotNull { it.duration }.filter { it > 0 }
        if (known.isEmpty()) return songs(items.size)
        val minutes = (known.sum() / 60).let { Math.round(it) }.toInt()
        return "${songs(items.size)} • ${if (minutes >= 60) "${minutes / 60} h ${minutes % 60} min" else "$minutes min"}${if (known.size < items.size) "+" else ""}"
    }

    fun text(name: String, about: String?, items: List<Item>, notes: Map<String, String> = emptyMap()): String =
        (listOfNotNull("$name (${songs(items.size)})", about) + items.mapIndexed { at, item ->
            "${at + 1}. ${item.title}${if (item.artist.isEmpty()) "" else " – ${item.artist}"}${notes[item.videoId]?.let { "\n   $it" } ?: ""}"
        }).joinToString("\n")

    /** Words in any order; when nothing matches, words a letter or two wrong. */
    fun find(items: List<Item>, query: String): List<Item> {
        if (query.isBlank()) return items
        return items.filter { it.matches(query) }.ifEmpty { items.filter { close(query, "${it.title} ${it.artist} ${it.album}") } }
    }

    fun close(query: String, text: String): Boolean {
        val whole = Item.plain(text); val parts = whole.split(Regex("[^\\p{L}\\p{N}]+")).filter { it.isNotEmpty() }
        val missing = Item.plain(query).split(Regex("\\s+")).filter { it.isNotEmpty() && !whole.contains(it) }
        return missing.all { word -> word.length >= 4 && parts.any { near(word, it) } }
    }

    /** Lyrics hold these words together, also across a line's end; one short word says too little. */
    fun sings(lyrics: String, query: String): Boolean {
        fun flat(text: String) = Item.plain(text).replace(Regex("[^\\p{L}\\p{N}]+"), " ").trim()
        val words = flat(query)
        return (words.contains(' ') || words.length >= 4) && " ${flat(lyrics)} ".contains(" $words")
    }

    /** The line of the lyrics that has the words. */
    fun sung(lyrics: String, query: String): String? = if (!sings(lyrics, query)) null else lyrics.lines().map { it.trim() }.let { lines -> lines.firstOrNull { sings(it, query) } ?: lines.firstOrNull { it.isNotEmpty() } }

    private fun near(typed: String, word: String): Boolean {
        val allowed = if (typed.length >= 8) 2 else 1
        if (typed.first() != word.first() || word.length < typed.length - allowed) return false
        val other = word.take(typed.length + allowed)
        var before = IntArray(0); var last = IntArray(other.length + 1) { it }
        for (i in 1..typed.length) {
            val row = IntArray(other.length + 1); row[0] = i
            for (j in 1..other.length) {
                row[j] = minOf(last[j] + 1, row[j - 1] + 1, last[j - 1] + if (typed[i - 1] == other[j - 1]) 0 else 1)
                if (i > 1 && j > 1 && typed[i - 1] == other[j - 2] && typed[i - 2] == other[j - 1]) row[j] = min(row[j], before[j - 2] + 1)
            }
            before = last; last = row
        }
        return last.min() <= allowed
    }

    // Shuffles

    /** A random order that keeps an artist's songs apart. */
    fun spread(items: List<Item>, random: Random = Random): List<Item> {
        if (items.size < 3) return items.shuffled(random)
        val order = items.shuffled(random).groupBy { Item.plain(mainArtist(it)) }.values.flatMap { songs ->
            val offset = random.nextDouble() / songs.size
            songs.mapIndexed { at, song -> (at.toDouble() / songs.size + offset + (random.nextDouble() - 0.5) * 0.2 / songs.size) to song }
        }.sortedBy { it.first }.map { it.second }.toMutableList()
        fun key(at: Int) = Item.plain(mainArtist(order[at]))
        for (at in 1 until order.size) if (key(at).isNotEmpty() && key(at) == key(at - 1)) {
            val swap = (at + 1 until order.size).firstOrNull { key(it) != key(at - 1) } ?: (1 until at - 1).firstOrNull { key(it) != key(at) && key(it - 1) != key(at) && key(it + 1) != key(at) } ?: continue
            order[at] = order[swap].also { order[swap] = order[at] }
        }
        return order
    }

    /** Smart shuffle: a suggested song after every three. */
    fun mixIn(list: List<Item>, suggestions: List<Item>): Pair<List<Item>, Set<String>> {
        val seen = list.mapNotNull { it.videoId }.toMutableSet()
        val pool = suggestions.filter { it.videoId != null && seen.add(it.videoId) }.take(30).iterator()
        val added = mutableSetOf<String>()
        return list.flatMapIndexed { at, song ->
            if ((at + 1) % 3 == 0 && at < list.lastIndex && pool.hasNext()) listOf(song, pool.next().also { added += it.videoId!! }) else listOf(song)
        } to added
    }

    /** Songs from radios in turn, none known already. */
    fun pick(radios: List<List<Item>>, without: Set<String>, limit: Int): List<Item> {
        val seen = without.toMutableSet()
        return (0 until (radios.maxOfOrNull { it.size } ?: 0)).flatMap { at -> radios.mapNotNull { it.getOrNull(at) } }.filter { it.videoId != null && seen.add(it.videoId) }.take(limit)
    }

    // Smart playlists

    fun songs(smart: Smart, liked: List<Item>, playlists: List<Playlist>, history: List<Play>, skips: List<Play>, now: Instant = Instant.now(), downloaded: (String) -> Boolean = { true }): List<Item> {
        val plays = history.groupBy { it.item.videoId }
        fun last(item: Item) = plays[item.videoId]?.maxOf { it.at } ?: Instant.EPOCH
        fun since(days: Int) = now.minus(days.toLong(), ChronoUnit.DAYS)
        val skipped = if (smart.leavesOutSkipped) mostSkipped(skips, 90, now).mapNotNull { it.first.videoId }.toSet() else emptySet()
        val from = when (smart.source) { Smart.LIKED -> liked; Smart.PLAYED -> history.map { it.item }; else -> liked + playlists.flatMap { it.items } + history.map { it.item } }
        val picked = from.filter { it.videoId != null }.distinctBy { it.videoId }.filter { item ->
            val length = item.duration ?: 0.0
            (smart.artist.isBlank() || isBy(item, smart.artist)) && (smart.titleContains.isBlank() || Item.plain(item.title).contains(Item.plain(smart.titleContains.trim())))
                && (!smart.downloadedOnly || downloaded(item.videoId!!)) && item.videoId !in skipped
                && (smart.minimumMinutes == null || length >= smart.minimumMinutes * 60) && (smart.maximumMinutes == null || length > 0 && length < smart.maximumMinutes * 60)
                && (smart.playedWithinDays == null || last(item) >= since(smart.playedWithinDays)) && (smart.notPlayedForDays == null || last(item) < since(smart.notPlayedForDays))
                && (plays[item.videoId]?.size ?: 0) >= smart.minimumPlays
        }
        val ordered = when (smart.order) {
            Smart.MOST -> picked.sortedByDescending { plays[it.videoId]?.size ?: 0 }
            Smart.RECENT -> picked.sortedByDescending { last(it) }
            Smart.LEAST -> picked.sortedBy { last(it) }
            Smart.TITLE -> picked.sortedBy { sortable(it.title) }
            else -> picked
        }
        return smart.limit?.let { ordered.take(it) } ?: ordered
    }

    fun mostSkipped(skips: List<Play>, days: Int, now: Instant = Instant.now()): List<Pair<Item, Int>> =
        Mixes.counted(skips.filter { it.at >= now.minus(days.toLong(), ChronoUnit.DAYS) }).filter { it.second >= 3 }

    // Import

    data class Track(val title: String, val artist: String, val album: String = "", val videoId: String? = null)

    fun rows(text: String): List<List<String>> {
        val rows = mutableListOf<List<String>>(); var row = mutableListOf<String>(); val field = StringBuilder(); var quoted = false; var at = 0
        val all = text.removePrefix("\uFEFF").replace("\r\n", "\n").replace('\r', '\n') + "\n"
        while (at < all.length) {
            val one = all[at]
            when {
                quoted && one == '"' && all.getOrNull(at + 1) == '"' -> { field.append('"'); at++ }
                quoted && one == '"' -> quoted = false
                quoted -> field.append(one)
                one == '"' && field.isEmpty() -> quoted = true
                one == ',' -> { row += field.toString(); field.clear() }
                one == '\n' -> { row += field.toString(); field.clear(); if (row.size > 1 || row[0].isNotEmpty()) rows += row; row = mutableListOf() }
                else -> field.append(one)
            }
            at++
        }
        return rows
    }

    fun csv(text: String): List<Track> {
        val rows = rows(text)
        val names = rows.firstOrNull()?.map { it.trim().lowercase() } ?: return emptyList()
        fun column(vararg wanted: String) = wanted.map { names.indexOf(it) }.firstOrNull { it >= 0 } ?: -1
        val title = column("track name", "title", "song", "song name", "track", "name"); val artist = column("artist name(s)", "artist", "artists", "artist name", "artist(s)", "artist names")
        val album = column("album name", "album", "album title"); val video = column("video_id")
        if (title < 0) return emptyList()
        return rows.drop(1).mapNotNull { row ->
            val name = row.getOrNull(title)?.trim()?.ifEmpty { null } ?: return@mapNotNull null
            Track(name, row.getOrNull(artist)?.trim() ?: "", row.getOrNull(album) ?: "", row.getOrNull(video)?.trim()?.ifEmpty { null })
        }
    }

    fun cell(text: String): String {
        // A leading formula sign would run in a spreadsheet.
        val safe = if (text.firstOrNull() in listOf('=', '+', '-', '@')) "'$text" else text
        return if (safe.any { it in ",\"\n\r" }) "\"" + safe.replace("\"", "\"\"") + "\"" else safe
    }

    fun toCsv(items: List<Item>): String = (listOf("title,artist,album,seconds,video_id") + items.map { item ->
        listOf(item.title, mainArtist(item), item.album, item.duration?.let { "${Math.round(it)}" } ?: "").joinToString(",") { cell(it) } + "," + (item.videoId ?: "")
    }).joinToString("\n") + "\n"

    fun historyCsv(plays: List<Play>): String = (listOf("played_at,title,artist,album,video_id") + plays.map { play ->
        listOf(stamp(play.at), play.item.title, play.item.artist, play.item.album).joinToString(",") { cell(it) } + "," + (play.item.videoId ?: "")
    }).joinToString("\n") + "\n"

    fun m3u(text: String): List<Track> {
        val tracks = mutableListOf<Track>(); var info: String? = null
        for (raw in text.removePrefix("\uFEFF").lines()) {
            val line = raw.trim()
            if (line.isEmpty()) continue
            if (line.startsWith("#")) { if (line.uppercase().startsWith("#EXTINF:")) info = line.substringAfter(',', "").trim().ifEmpty { null }; continue }
            val id = videoId(line)
            val name = info ?: id ?: line.replace('\\', '/').substringAfterLast('/').substringBeforeLast('.').replace(Regex("^\\d{1,3}[. _-]+"), "")
            info = null
            val parts = name.split(" - ").map { it.trim() }.let { if (it.size > 2 && it[0].all(Char::isDigit)) it.drop(1) else it }
            tracks += if (parts.size > 1) Track(parts.drop(1).joinToString(" - "), parts[0], videoId = id) else Track(name, "", videoId = id)
        }
        return tracks
    }

    fun bare(text: String): String = Item.plain(text).replace(Regex("\\s*[(\\[][^)\\]]*[)\\]]"), "").replace(Regex("\\s+-\\s+.*$"), "").replace(Regex("\\s(feat\\.?|ft\\.?|featuring)\\s.*$"), "")
        .replace(Regex("[^\\p{L}\\p{N}]+"), " ").trim()

    /** The search result that is the track: its title, best with a shared artist. */
    fun match(track: Track, results: List<Item>): Item? {
        val songs = results.filter { it.isTrack && it.videoId != null }
        songs.firstOrNull { track.videoId != null && it.videoId == track.videoId }?.let { return it }
        val title = bare(track.title); val artist = bare(track.artist)
        val titled = songs.filter { bare(it.title).let { other -> other == title || other.startsWith("$title ") || title.startsWith("$other ") } }
        return titled.firstOrNull { song -> bare(line(song)).let { other -> artist.isNotEmpty() && other.isNotEmpty() && (other.contains(artist) || artist.contains(other) || artist.split(" ").any { it in other.split(" ") }) } } ?: titled.firstOrNull()
    }

    // Links

    fun videoId(link: String): String? {
        val found = Regex("^(?:https?://)?(?:youtu\\.be/|(?:[a-z]+\\.)?youtube\\.com/watch\\?(?:[^#\\s]*&)?v=)([A-Za-z0-9_-]{11})(?![A-Za-z0-9_-])", RegexOption.IGNORE_CASE).find(link.trim())
        return found?.groupValues?.get(1)
    }

    /** What a pasted YouTube link opens: a song (by its video), or a list or artist page. */
    fun link(text: String): Item? {
        val link = text.trim()
        if (link.contains(' ')) return null
        videoId(link)?.let { return Item(Kind.song, "Song from the link", videoId = it) }
        val found = Regex("^(?:https?://)?(?:[a-z]+\\.)?youtube\\.com/(?:playlist\\?(?:[^#\\s]*&)?list=|browse/|channel/)([A-Za-z0-9_-]{3,})", RegexOption.IGNORE_CASE).find(link)?.groupValues?.get(1) ?: return null
        return when {
            link.contains("/playlist?", true) -> Item(Kind.playlist, "Playlist", playlistId = found, browseId = "VL$found")
            found.startsWith("MPREb_") -> Item(Kind.album, "Album", browseId = found)
            found.startsWith("UC") -> Item(Kind.artist, "Artist", browseId = found)
            found.startsWith("VL") -> Item(Kind.playlist, "Playlist", browseId = found)
            else -> null
        }
    }

    // Skipped parts

    /** Non-music parts for a video from SponsorBlock's answer, joined where they touch. */
    fun parts(answer: String, videoId: String): List<Pair<Double, Double>> {
        val found = runCatching { org.json.JSONArray(answer) }.getOrNull()?.list()?.filterIsInstance<org.json.JSONObject>()?.firstOrNull { it.str("videoID") == videoId } ?: return emptyList()
        val parts = found.arr("segments").mapNotNull { segment ->
            val one = segment as? org.json.JSONObject ?: return@mapNotNull null
            val ends = one.arr("segment").mapNotNull { (it as? Number)?.toDouble() }
            val whole = one.optDouble("videoDuration", 0.0)
            if (one.str("category") != "music_offtopic" || ends.size != 2 || ends[0] < 0 || ends[1] - ends[0] < 1 || whole > 0 && ends[1] - ends[0] >= whole * 0.9) null else ends[0] to ends[1]
        }.sortedBy { it.first }
        return parts.fold(emptyList()) { joined, part -> joined.lastOrNull()?.takeIf { part.first <= it.second + 0.5 }?.let { joined.dropLast(1) + (it.first to maxOf(it.second, part.second)) } ?: (joined + part) }
    }

    /** An album's own recordings in place of its music videos' sound. */
    fun recordings(tracks: List<Item>, songs: List<Item>, keep: Set<String>): List<Item> {
        val used = tracks.mapNotNull { it.videoId }.toMutableSet()
        return tracks.mapIndexed { at, track ->
            if (track.kind != Kind.video || track.videoId in keep) return@mapIndexed track
            fun fits(song: Item?) = song?.kind == Kind.song && song.videoId != null && song.videoId !in used && Item.plain(song.title.trim()) == Item.plain(track.title.trim())
            val own = songs.getOrNull(at).takeIf { fits(it) } ?: songs.firstOrNull { fits(it) } ?: return@mapIndexed track
            used += own.videoId!!
            track.copy(kind = Kind.song, videoId = own.videoId, duration = own.duration ?: track.duration)
        }
    }

    fun near(one: Double, other: Double, within: Double) = abs(one - other) <= within
}
