package com.akshat.encore

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.io.File
import java.time.Instant
import java.time.temporal.ChronoUnit
import java.util.UUID
import java.util.concurrent.Executors
import org.json.JSONArray
import org.json.JSONObject

data class Play(val item: Item, val at: Instant, val from: String?)

data class Playlist(
    val id: String, val name: String, val items: List<Item> = emptyList(), val updated: Instant = Instant.now(),
    val about: String? = null, val cover: String? = null,
    /** The iPhone app's other fields, kept so its backup loses nothing here. */
    val raw: JSONObject = JSONObject(),
) {
    val listId: String get() = "phone:$id"
    val asItem: Item get() = Item(Kind.playlist, name, subtitle = songs(items.size), thumbnail = items.firstOrNull()?.thumbnail, browseId = listId)
}

fun songs(count: Int) = if (count == 1) "1 song" else "$count songs"

/**
 * Likes, playlists and history, on this phone only. The file is the iPhone app's own backup format,
 * so "Encore library.json" from the iPhone restores here and this phone's copy restores there; what
 * this app does not show yet is carried along untouched.
 */
object Store {
    const val LIKED = "phone:liked"
    private const val HISTORY_LIMIT = 5000
    private var file: File? = null
    private val writer = Executors.newSingleThreadExecutor()
    private var raw = JSONObject()

    var liked by mutableStateOf(listOf<Item>()); private set
    var playlists by mutableStateOf(listOf<Playlist>()); private set
    var history by mutableStateOf(listOf<Play>()); private set
    var searches by mutableStateOf(listOf<String>()); private set
    var found by mutableStateOf(listOf<Item>()); private set
    var hidden by mutableStateOf(listOf<Item>()); private set
    var followed by mutableStateOf(listOf<Item>()); private set
    var saved by mutableStateOf(listOf<Item>()); private set
    var recentLists by mutableStateOf(listOf<Item>()); private set
    var later by mutableStateOf(listOf<Item>()); private set
    var pins by mutableStateOf(listOf<Item>()); private set

    val likedList: Item get() = Item(Kind.playlist, "Liked songs", subtitle = songs(liked.size), browseId = LIKED)

    fun load(folder: File) {
        val at = File(folder, "library.json")
        file = at
        val kept = listOf(at, File(folder, "library.previous.json")).firstNotNullOfOrNull { copy ->
            runCatching { JSONObject(copy.readText()) }.getOrNull()
        } ?: return
        read(kept.obj("library") ?: kept)
    }

    private fun read(from: JSONObject) {
        raw = from
        fun items(key: String) = from.arr(key).mapNotNull { Item.from(it as? JSONObject) }
        liked = items("liked"); found = items("recentFound"); hidden = items("hidden"); followed = items("followed")
        saved = items("saved"); recentLists = items("recentLists"); later = items("later"); pins = items("pins")
        searches = from.arr("recentSearches").filterIsInstance<String>()
        history = from.arr("history").mapNotNull { entry ->
            val play = entry as? JSONObject
            Item.from(play?.obj("item"))?.let { item -> date(play?.opt("at"))?.let { Play(item, it, play?.str("from")) } }
        }
        playlists = from.arr("playlists").mapNotNull { entry ->
            val list = entry as? JSONObject ?: return@mapNotNull null
            val name = list.str("name") ?: return@mapNotNull null
            Playlist(
                list.str("id") ?: newId(), name, list.arr("items").mapNotNull { Item.from(it as? JSONObject) },
                date(list.opt("updated")) ?: Instant.EPOCH, list.str("about"), list.str("cover"), list,
            )
        }
    }

    /** ISO dates from a backup, or the iPhone's own seconds since 2001. */
    private fun date(value: Any?): Instant? = when (value) {
        is String -> runCatching { Instant.parse(value) }.getOrNull()
        is Number -> Instant.ofEpochSecond(978_307_200L + value.toLong())
        else -> null
    }

    fun backup(): String {
        fun array(items: List<Item>) = JSONArray(items.map { it.toJson() })
        val library = JSONObject(raw.toString())
        library.put("liked", array(liked)).put("recentFound", array(found)).put("hidden", array(hidden)).put("followed", array(followed))
            .put("saved", array(saved)).put("recentLists", array(recentLists)).put("later", array(later)).put("pins", array(pins))
            .put("recentSearches", JSONArray(searches))
            .put("history", JSONArray(history.map { JSONObject().put("item", it.item.toJson()).put("at", day(it.at)).putOpt("from", it.from) }))
            .put("playlists", JSONArray(playlists.map { list ->
                JSONObject(list.raw.toString()).put("id", list.id).put("name", list.name).put("items", array(list.items))
                    .put("updated", day(list.updated)).putOpt("about", list.about).putOpt("cover", list.cover)
            }))
        return JSONObject().put("version", 1).put("exportedAt", day(Instant.now())).put("library", library).toString()
    }

    private fun day(at: Instant) = at.truncatedTo(ChronoUnit.SECONDS).toString()

    /** Adds a backup to what is here, losing nothing; returns what it added. */
    fun restore(text: String): String {
        val whole = runCatching { JSONObject(text) }.getOrNull()
        val library = whole?.obj("library") ?: whole
        require(library != null && listOf("liked", "playlists", "history").any { library.has(it) }) { "That file is not an Encore library backup." }
        require(whole!!.optInt("version", 1) <= 1) { "That backup was made by a newer version of the app." }
        val before = listOf(liked, found, hidden, followed, saved, recentLists, later, pins)
        val oldLists = playlists; val oldHistory = history; val oldSearches = searches; val oldRaw = raw
        read(library)
        fun joined(mine: List<Item>, theirs: List<Item>) = (mine + theirs).distinctBy { if (it.isTrack) it.id else it.listKey }
        val likes = joined(before[0], liked)
        val lists = (oldLists + playlists).groupBy { it.id }.map { (_, copies) -> copies.maxBy { it.updated } }
        val plays = (oldHistory + history).distinctBy { it.item.id to it.at.epochSecond }.sortedByDescending { it.at }.take(HISTORY_LIMIT)
        val summary = "Added ${songs(likes.size - before[0].size)}, ${lists.size - oldLists.size} playlists and ${plays.size - oldHistory.size} plays."
        liked = likes; playlists = lists; history = plays
        found = joined(before[1], found).take(10); hidden = joined(before[2], hidden); followed = joined(before[3], followed)
        saved = joined(before[4], saved); recentLists = joined(before[5], recentLists).take(12); later = joined(before[6], later); pins = joined(before[7], pins)
        searches = (oldSearches + searches).distinctBy { it.lowercase() }.take(10)
        // This phone's own copies of the fields not shown here win over the backup's.
        raw = JSONObject(library.toString()).also { all -> oldRaw.keys().forEach { all.put(it, oldRaw.get(it)) } }
        save()
        return summary
    }

    private fun save() {
        val at = file ?: return
        // The lists are immutable, so writing them later is safe; a half-written file never replaces a good one.
        writer.execute {
            runCatching {
                val text = backup()
                val next = File(at.parentFile, "library.next.json")
                next.writeText(text)
                if (at.exists()) at.copyTo(File(at.parentFile, "library.previous.json"), overwrite = true)
                next.renameTo(at)
            }
        }
    }

    fun newId() = UUID.randomUUID().toString().uppercase()

    // Songs

    fun isLiked(id: String?) = id != null && liked.any { it.videoId == id }
    fun isSavedSong(id: String?) = id != null && (isLiked(id) || playlists.any { list -> list.items.any { it.videoId == id } })

    fun setLiked(item: Item, on: Boolean) {
        liked = liked.filter { it.videoId != item.videoId }.let { if (on) listOf(item) + it else it }
        save()
    }

    fun isHidden(item: Item) = item.videoId != null && hidden.any { it.videoId == item.videoId }
    fun toggleHidden(item: Item) {
        hidden = if (isHidden(item)) hidden.filter { it.videoId != item.videoId } else listOf(item) + hidden
        save()
    }

    // Lists

    private fun toggled(list: List<Item>, item: Item) =
        if (list.any { it.listKey == item.listKey }) list.filter { it.listKey != item.listKey } else listOf(item) + list

    fun isSaved(item: Item) = saved.any { it.listKey == item.listKey }
    fun toggleSaved(item: Item) { saved = toggled(saved, item); save() }
    fun isFollowed(item: Item) = item.browseId != null && followed.any { it.browseId == item.browseId }
    fun toggleFollow(item: Item) { followed = toggled(followed, item); save() }
    fun isPinned(item: Item) = pins.any { it.listKey == item.listKey }
    fun togglePin(item: Item) { pins = toggled(pins, item); save() }
    fun isLater(item: Item) = later.any { it.id == item.id }
    fun toggleLater(item: Item) { later = if (isLater(item)) later.filter { it.id != item.id } else later + item; save() }

    fun noteList(item: Item) {
        recentLists = (listOf(item) + recentLists.filter { it.listKey != item.listKey }).take(12)
        save()
    }

    fun forgetList(item: Item) { recentLists = recentLists.filter { it.listKey != item.listKey }; save() }

    // Playlists

    fun playlist(id: String) = playlists.firstOrNull { it.id == id }
    fun ofList(browseId: String?) = browseId?.takeIf { it.startsWith("phone:") }?.let { playlist(it.removePrefix("phone:")) }

    fun create(name: String, items: List<Item> = emptyList()): Playlist {
        val list = Playlist(newId(), name.trim().ifEmpty { "My playlist" }, items)
        playlists = listOf(list) + playlists
        save()
        return list
    }

    fun change(id: String, edit: (Playlist) -> Playlist) {
        playlists = playlists.map { if (it.id == id) edit(it).copy(updated = Instant.now()) else it }
        save()
    }

    fun toggleIn(id: String, item: Item) = change(id) { list ->
        if (list.items.any { it.videoId == item.videoId }) list.copy(items = list.items.filter { it.videoId != item.videoId })
        else list.copy(items = list.items + item)
    }

    fun delete(id: String) { playlists = playlists.filter { it.id != id }; recentLists = recentLists.filter { it.browseId != "phone:$id" }; save() }

    // History and searches

    fun played(item: Item, from: String?) {
        history = (listOf(Play(item, Instant.now(), from)) + history).take(HISTORY_LIMIT)
        if (isLater(item)) later = later.filter { it.id != item.id }
        save()
    }

    fun clearHistory() { history = emptyList(); save() }
    fun noteSearch(text: String) { searches = (listOf(text) + searches.filter { !it.equals(text, true) }).take(10); save() }
    fun noteFound(item: Item) { found = (listOf(item) + found.filter { it.id != item.id }).take(10); save() }
    fun forgetSearch(text: String) { searches = searches - text; save() }
    fun forgetFound(item: Item) { found = found.filter { it.id != item.id }; save() }
    fun clearSearches() { searches = emptyList(); found = emptyList(); save() }
}
