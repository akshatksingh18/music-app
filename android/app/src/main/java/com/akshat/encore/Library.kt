package com.akshat.encore

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import java.util.UUID
import org.json.JSONArray
import org.json.JSONObject

/** What the library holds besides items, with the iPhone app's own field names (`MusicCore`). */
data class Play(val item: Item, val at: Instant, val from: String? = null) {
    fun toJson() = JSONObject().put("item", item.toJson()).put("at", stamp(at)).putOpt("from", from)
}

data class Snooze(val item: Item, val until: Instant)
data class Bookmark(val id: String, val item: Item, val position: Double, val at: Instant)
data class Deleted(val playlist: Playlist, val at: Instant) {
    val daysLeft: Int get() = (30 - ChronoUnit.DAYS.between(at, Instant.now())).toInt().coerceAtLeast(1)
    val kept: Boolean get() = at.plus(30, ChronoUnit.DAYS) > Instant.now()
}

data class Playlist(
    val id: String, val name: String, val items: List<Item> = emptyList(), val updated: Instant = Instant.now(),
    val about: String? = null, val cover: String? = null, val pinned: Boolean = false, val folder: String? = null,
    val addsToTop: Boolean = false, val playsPrivate: Boolean = false, val collectsLikes: Boolean = false,
    val notes: Map<String, String> = emptyMap(),
    /** Other fields of the iPhone app's, kept so its backup loses nothing here. */
    val raw: JSONObject = JSONObject(),
) {
    val listId: String get() = "phone:$id"
    val asItem: Item get() = Item(Kind.playlist, name, subtitle = songs(items.size), thumbnail = items.firstOrNull()?.thumbnail, browseId = listId)

    fun with(new: List<Item>): Playlist {
        val seen = items.mapNotNull { it.videoId }.toMutableSet()
        val fresh = new.filter { it.videoId != null && seen.add(it.videoId) }
        return copy(items = if (addsToTop) fresh + items else items + fresh)
    }

    fun toJson(): JSONObject = JSONObject(raw.toString()).put("id", id).put("name", name).put("items", items.json()).put("updated", stamp(updated))
        .put("pinned", pinned).put("addsToTop", addsToTop).put("playsPrivate", playsPrivate).put("collectsLikes", collectsLikes).put("notes", JSONObject(notes)).apply {
            for ((key, value) in listOf("about" to about, "cover" to cover, "folder" to folder)) if (value == null) remove(key) else put(key, value)
        }

    companion object {
        fun from(json: JSONObject?): Playlist? {
            val name = json?.str("name") ?: return null
            val notes = json.obj("notes")
            return Playlist(
                json.str("id") ?: newId(), name, json.items("items"), instant(json.opt("updated")) ?: Instant.EPOCH, json.str("about"), json.str("cover"), json.optBoolean("pinned"),
                json.str("folder"), json.optBoolean("addsToTop"), json.optBoolean("playsPrivate"), json.optBoolean("collectsLikes"),
                notes?.keys()?.asSequence()?.associateWith { notes.optString(it) } ?: emptyMap(), json,
            )
        }
    }
}

/** A playlist made from rules, kept current as you listen. */
data class Smart(
    val id: String = newId(), val name: String = "", val source: String = LIKED, val artist: String = "", val titleContains: String = "", val downloadedOnly: Boolean = false,
    val playedWithinDays: Int? = null, val notPlayedForDays: Int? = null, val minimumPlays: Int = 0, val minimumMinutes: Int? = null, val maximumMinutes: Int? = null,
    val leavesOutSkipped: Boolean = false, val order: String = MOST, val limit: Int? = 50,
) {
    val asItem: Item get() = Item(Kind.playlist, name, subtitle = "Smart playlist", browseId = "phone:smart:$id")
    val summary: String get() = listOfNotNull(
        source, artist.trim().ifEmpty { null }?.let { "by $it" }, titleContains.trim().ifEmpty { null }?.let { "title has \"$it\"" }, "downloaded".takeIf { downloadedOnly },
        playedWithinDays?.let { "played in $it days" }, notPlayedForDays?.let { "not played in $it days" }, minimumPlays.takeIf { it > 0 }?.let { "$it+ plays" },
        minimumMinutes?.let { "$it min or longer" }, maximumMinutes?.let { "under $it min" }, "not skipped often".takeIf { leavesOutSkipped }, order.lowercase(), limit?.let { "up to $it" } ?: "no limit",
    ).joinToString(" · ")

    fun toJson(): JSONObject = JSONObject().put("id", id).put("name", name).put("source", source).put("artist", artist).put("titleContains", titleContains).put("downloadedOnly", downloadedOnly)
        .putOpt("playedWithinDays", playedWithinDays).putOpt("notPlayedForDays", notPlayedForDays).put("minimumPlays", minimumPlays).putOpt("minimumMinutes", minimumMinutes)
        .putOpt("maximumMinutes", maximumMinutes).put("leavesOutSkipped", leavesOutSkipped).put("order", order).putOpt("limit", limit)

    companion object {
        const val LIKED = "Liked songs"; const val PLAYED = "Songs played lately"; const val EVERYTHING = "Liked, playlists and played"
        const val MOST = "Most played"; const val RECENT = "Recently played"; const val LEAST = "Least recently played"; const val NEWEST = "Newest first"; const val TITLE = "Title"
        val sources = listOf(LIKED, PLAYED, EVERYTHING)
        val orders = listOf(MOST, RECENT, LEAST, NEWEST, TITLE)

        fun from(json: JSONObject?): Smart? {
            if (json == null) return null
            fun number(key: String) = (json.opt(key) as? Number)?.toInt()
            return Smart(
                json.str("id") ?: newId(), json.str("name") ?: "Smart playlist", json.str("source")?.takeIf { it in sources } ?: LIKED, json.str("artist") ?: "", json.str("titleContains") ?: "",
                json.optBoolean("downloadedOnly"), number("playedWithinDays"), number("notPlayedForDays"), number("minimumPlays") ?: 0, number("minimumMinutes"), number("maximumMinutes"),
                json.optBoolean("leavesOutSkipped"), json.str("order")?.takeIf { it in orders } ?: MOST, number("limit"),
            )
        }
    }
}

/** A month of listening, kept after its plays leave the 90 days of history. */
data class Month(
    val month: String, val plays: Int = 0, val seconds: Double = 0.0, val songs: List<Pair<Item, Int>> = emptyList(), val artists: List<Pair<String, Int>> = emptyList(),
    val first: Play? = null, val days: List<Double>? = emptyList(),
) {
    val minutes: Int get() = (seconds / 60).toInt()
    val topShare: Int? get() = artists.firstOrNull()?.takeIf { plays >= 10 }?.let { it.second * 100 / plays }
    /** The day of the month listened to most, with its minutes. */
    val busiest: Pair<Int, Int>? get() = days?.withIndex()?.maxByOrNull { it.value }?.takeIf { it.value > 0 }?.let { it.index + 1 to (it.value / 60).toInt() }
    val date: LocalDate get() = LocalDate.parse("$month-01")

    fun with(new: List<Play>): Month {
        if (new.isEmpty()) return this
        return merge(of(month, new))
    }

    fun merge(other: Month): Month {
        if (plays == 0) return other.copy(month = month)
        if (other.plays == 0) return this
        val known = (songs + other.songs).groupBy { it.first.id }.map { (_, same) -> same.first().first to same.sumOf { it.second } }.sortedByDescending { it.second }.take(50)
        val names = (artists + other.artists).groupBy { Item.plain(it.first) }.map { (_, same) -> same.first().first to same.sumOf { it.second } }.sortedByDescending { it.second }.take(20)
        val each = if (days == null || other.days == null) null else (0 until maxOf(days.size, other.days.size)).map { (days.getOrNull(it) ?: 0.0) + (other.days.getOrNull(it) ?: 0.0) }
        return Month(month, plays + other.plays, seconds + other.seconds, known, names, if (first == null || other.first == null) null else minOf(first, other.first, compareBy { it.at }), each)
    }

    fun toJson(): JSONObject = JSONObject().put("month", month).put("plays", plays).put("seconds", seconds)
        .put("songs", JSONArray(songs.map { JSONObject().put("item", it.first.toJson()).put("plays", it.second) })).put("artists", JSONArray(artists.map { JSONObject().put("name", it.first).put("plays", it.second) }))
        .putOpt("first", first?.toJson()).putOpt("days", days?.let { JSONArray(it) })

    companion object {
        fun key(at: Instant): String = at.atZone(ZoneId.systemDefault()).let { "%04d-%02d".format(it.year, it.monthValue) }

        fun of(month: String, plays: List<Play>, length: (Play) -> Double = { it.item.duration ?: 210.0 }): Month {
            val days = MutableList(plays.maxOfOrNull { it.at.atZone(ZoneId.systemDefault()).dayOfMonth } ?: 0) { 0.0 }
            for (play in plays) days[play.at.atZone(ZoneId.systemDefault()).dayOfMonth - 1] += length(play)
            return Month(
                month, plays.size, plays.sumOf(length), Mixes.counted(plays).take(50), plays.map { Rules.mainArtist(it.item) }.filter { it.isNotEmpty() }.groupBy { Item.plain(it) }
                    .map { it.value.first() to it.value.size }.sortedByDescending { it.second }.take(20), plays.minByOrNull { it.at }, days,
            )
        }

        fun from(json: JSONObject?): Month? = json?.str("month")?.takeIf { Regex("\\d{4}-\\d{2}").matches(it) }?.let { month ->
            Month(
                month, json.optInt("plays"), json.optDouble("seconds", 0.0), json.arr("songs").mapNotNull { (it as? JSONObject)?.let { song -> Item.from(song.obj("item"))?.to(song.optInt("plays")) } },
                json.arr("artists").mapNotNull { (it as? JSONObject)?.let { artist -> artist.str("name")?.to(artist.optInt("plays")) } }, play(json.obj("first")),
                (json.opt("days") as? JSONArray)?.list()?.map { (it as? Number)?.toDouble() ?: 0.0 },
            )
        }
    }
}

fun songs(count: Int) = if (count == 1) "1 song" else "$count songs"
fun newId() = UUID.randomUUID().toString().uppercase()
fun stamp(at: Instant): String = at.truncatedTo(ChronoUnit.SECONDS).toString()
fun List<Item>.json() = JSONArray(map { it.toJson() })
fun JSONObject.items(key: String): List<Item> = arr(key).mapNotNull { Item.from(it as? JSONObject) }
fun play(json: JSONObject?): Play? = Item.from(json?.obj("item"))?.let { item -> instant(json?.opt("at"))?.let { Play(item, it, json?.str("from")) } }

/** ISO dates from a backup, or the iPhone's own seconds since 2001. */
fun instant(value: Any?): Instant? = when (value) {
    is String -> runCatching { Instant.parse(value) }.getOrNull()
    is Number -> Instant.ofEpochSecond(978_307_200L + value.toLong())
    else -> null
}
