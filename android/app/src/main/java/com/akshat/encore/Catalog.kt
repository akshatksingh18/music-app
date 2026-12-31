package com.akshat.encore

import org.json.JSONArray
import org.json.JSONObject

/** What the catalogue holds, as in the iPhone app's `Catalog.swift`. */
enum class Kind { song, video, album, playlist, artist, unknown }

data class Item(
    val kind: Kind,
    val title: String,
    val subtitle: String = "",
    val artist: String = "",
    val album: String = "",
    val thumbnail: String? = null,
    val videoId: String? = null,
    val playlistId: String? = null,
    val browseId: String? = null,
    val duration: Double? = null,
    val artistId: String? = null,
    val albumId: String? = null,
    val explicit: Boolean = false,
) {
    val id: String get() = videoId ?: playlistId ?: browseId ?: "$kind:$title"
    val isTrack: Boolean get() = kind == Kind.song || kind == Kind.video
    val listKey: String get() = browseId ?: playlistId ?: "$kind|$title"

    /** The same picture at another size (YouTube Music's `=wN-hN` suffix). */
    fun artwork(size: Int): String? = thumbnail?.replace(Regex("=w\\d+-h\\d+"), "=w$size-h$size")

    /** Every word of [query] is in the title, artist or album. */
    fun matches(query: String): Boolean {
        val text = plain("$title $artist $album $subtitle")
        return plain(query).split(Regex("\\s+")).filter { it.isNotEmpty() }.all { text.contains(it) }
    }

    /** The iPhone app's own field names, so a library moves between the two. */
    fun toJson(): JSONObject = JSONObject().apply {
        put("kind", kind.name); put("title", title); put("subtitle", subtitle); put("artist", artist); put("album", album)
        putOpt("thumbnail", thumbnail); putOpt("videoId", videoId); putOpt("playlistId", playlistId); putOpt("browseId", browseId)
        putOpt("duration", duration); putOpt("artistId", artistId); putOpt("albumId", albumId)
        if (explicit) put("isExplicit", true)
    }

    companion object {
        fun from(json: JSONObject?): Item? {
            val title = json?.str("title") ?: return null
            return Item(
                Kind.entries.firstOrNull { it.name == json.str("kind") } ?: Kind.unknown, title,
                json.str("subtitle") ?: "", json.str("artist") ?: "", json.str("album") ?: "", json.str("thumbnail"),
                json.str("videoId"), json.str("playlistId"), json.str("browseId"),
                json.optDouble("duration").takeIf { !it.isNaN() }, json.str("artistId"), json.str("albumId"), json.optBoolean("isExplicit"),
            )
        }

        fun plain(text: String): String =
            java.text.Normalizer.normalize(text.lowercase(), java.text.Normalizer.Form.NFD).replace(Regex("\\p{Mn}+"), "")
    }
}

data class Shelf(
    val title: String, val items: List<Item>, val rows: Boolean,
    val more: Link? = null, val strapline: String? = null, val picture: String? = null,
) {
    val id: String get() = "$title|${items.firstOrNull()?.id}"
}

data class Link(val browseId: String, val params: String?, val pageType: String?) {
    val isList: Boolean get() = pageType == "MUSIC_PAGE_TYPE_PLAYLIST" || pageType == "MUSIC_PAGE_TYPE_ALBUM"
    val isArtist: Boolean get() = pageType == "MUSIC_PAGE_TYPE_ARTIST" && params == null
}

data class Chip(val title: String, val params: String)
data class HomeFeed(val shelves: List<Shelf>, val chips: List<Chip>, val continuation: String?)
data class Mood(val title: String, val browseId: String, val params: String?, val color: Long)
data class MoodGroup(val title: String, val moods: List<Mood>)
data class Results(val top: Item?, val rest: Map<Kind, List<Item>>) {
    val isEmpty: Boolean get() = top == null && rest.isEmpty()
}

data class Collection(
    val kind: Kind, val title: String, val subtitle: String = "", val artist: String = "", val artistId: String? = null,
    val detail: String = "", val thumbnail: String? = null, val playlistId: String? = null, val tracks: List<Item> = emptyList(),
    val more: List<Shelf> = emptyList(), val continuation: String? = null,
)

data class Artist(
    val name: String, val thumbnail: String?, val detail: String, val shuffle: Item?, val radio: Item?,
    val songsBrowseId: String?, val shelves: List<Shelf>, val about: String,
)

data class Queue(val playlistId: String?, val items: List<Item>, val lyricsId: String?, val relatedId: String?, val tunings: List<Tuning> = emptyList())
/** A kind of radio to change to. */
data class Tuning(val title: String, val playlistId: String, val params: String?, val on: Boolean)
data class Suggestions(val queries: List<String> = emptyList(), val items: List<Item> = emptyList())

/** The search filters with the request values YouTube Music's own app sends. */
enum class Filter(val title: String, val params: String?) {
    All("All", null),
    Songs("Songs", "EgWKAQIIAWoMEA4QChADEAQQCRAF"),
    Artists("Artists", "EgWKAQIgAWoMEA4QChADEAQQCRAF"),
    Albums("Albums", "EgWKAQIYAWoMEA4QChADEAQQCRAF"),
    Playlists("Playlists", "EgWKAQIoAWoMEA4QChADEAQQCRAF"),
    Videos("Videos", null),
}

// Reading helpers: a missing or odd field gives null, never an error.
fun JSONObject.str(key: String): String? = opt(key) as? String
fun JSONObject.obj(key: String): JSONObject? = opt(key) as? JSONObject
fun JSONObject.arr(key: String): List<Any?> = (opt(key) as? JSONArray)?.list() ?: emptyList()
fun JSONArray.list(): List<Any?> = (0 until length()).map { opt(it) }
fun JSONObject.path(vararg keys: String): JSONObject? = keys.fold(this as JSONObject?) { at, key -> at?.obj(key) }
