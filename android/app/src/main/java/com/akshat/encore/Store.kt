package com.akshat.encore

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.io.File
import java.time.Instant
import java.time.temporal.ChronoUnit
import java.util.concurrent.Executors
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

/**
 * Likes, playlists and history, on this phone only. The file is the iPhone app's own backup format,
 * so either app reads the other's; what this app does not know is carried along untouched.
 */
object Store {
    const val LIKED = "phone:liked"
    private const val HISTORY_LIMIT = 5000
    private var file: File? = null
    private val writer = Executors.newSingleThreadExecutor()
    private var raw = JSONObject()

    var liked by mutableStateOf(listOf<Item>()); private set
    var playlists by mutableStateOf(listOf<Playlist>()); private set
    var smart by mutableStateOf(listOf<Smart>()); private set
    var deleted by mutableStateOf(listOf<Deleted>()); private set
    var history by mutableStateOf(listOf<Play>()); private set
    var skips by mutableStateOf(listOf<Play>()); private set
    var months by mutableStateOf(listOf<Month>()); private set
    var spotifyMonths by mutableStateOf(listOf<Month>()); private set
    var bookmarks by mutableStateOf(listOf<Bookmark>()); private set
    var searches by mutableStateOf(listOf<String>()); private set
    var found by mutableStateOf(listOf<Item>()); private set
    var hidden by mutableStateOf(listOf<Item>()); private set
    var hiddenArtists by mutableStateOf(listOf<Item>()); private set
    var snoozed by mutableStateOf(listOf<Snooze>()); private set
    var unsuggested by mutableStateOf(listOf<Item>()); private set
    var unsuggestedArtists by mutableStateOf(listOf<Item>()); private set
    var privateSongs by mutableStateOf(listOf<Item>()); private set
    var dialSongs by mutableStateOf(listOf<Item>()); private set
    var followed by mutableStateOf(listOf<Item>()); private set
    var saved by mutableStateOf(listOf<Item>()); private set
    var recentLists by mutableStateOf(listOf<Item>()); private set
    var later by mutableStateOf(listOf<Item>()); private set
    var pins by mutableStateOf(listOf<Item>()); private set

    val likedList: Item get() = Item(Kind.playlist, "Liked songs", subtitle = songs(liked.size), browseId = LIKED)

    fun load(folder: File) {
        val at = File(folder, "library.json")
        file = at
        val kept = listOf(at, File(folder, "library.previous.json")).firstNotNullOfOrNull { copy -> runCatching { JSONObject(copy.readText()) }.getOrNull() }
        // A damaged file is kept aside, never just saved over.
        if (at.exists() && runCatching { JSONObject(at.readText()) }.isFailure) runCatching { at.copyTo(File(folder, "library.unreadable.json"), overwrite = true) }
        if (kept != null) read(kept.obj("library") ?: kept)
        snoozed = snoozed.filter { it.until > Instant.now() }
        deleted = deleted.filter { it.kept }
    }

    private fun read(from: JSONObject) {
        raw = from
        liked = from.items("liked"); found = from.items("recentFound"); hidden = from.items("hidden"); followed = from.items("followed")
        saved = from.items("saved"); recentLists = from.items("recentLists"); later = from.items("later"); pins = from.items("pins")
        hiddenArtists = from.items("hiddenArtists"); unsuggested = from.items("unsuggested"); unsuggestedArtists = from.items("unsuggestedArtists")
        privateSongs = from.items("privateSongs"); dialSongs = from.items("dialSongs")
        searches = from.arr("recentSearches").filterIsInstance<String>()
        fun entries(key: String) = from.arr(key).mapNotNull { it as? JSONObject }
        history = entries("history").mapNotNull { play(it) }; skips = entries("skips").mapNotNull { play(it) }
        months = entries("months").mapNotNull { Month.from(it) }; spotifyMonths = entries("spotifyMonths").mapNotNull { Month.from(it) }
        playlists = entries("playlists").mapNotNull { Playlist.from(it) }; smart = entries("smartPlaylists").mapNotNull { Smart.from(it) }
        deleted = entries("deletedPlaylists").mapNotNull { entry -> Playlist.from(entry.obj("playlist"))?.let { list -> instant(entry.opt("deleted"))?.let { Deleted(list, it) } } }
        snoozed = entries("snoozed").mapNotNull { entry -> Item.from(entry.obj("item"))?.let { item -> instant(entry.opt("until"))?.let { Snooze(item, it) } } }
        bookmarks = entries("bookmarks").mapNotNull { entry -> Item.from(entry.obj("item"))?.let { Bookmark(entry.str("id") ?: newId(), it, entry.optDouble("position", 0.0), instant(entry.opt("at")) ?: Instant.EPOCH) } }
    }

    fun backup(): String {
        val library = JSONObject(raw.toString())
        for ((key, items) in listOf(
            "liked" to liked, "recentFound" to found, "hidden" to hidden, "hiddenArtists" to hiddenArtists, "unsuggested" to unsuggested, "unsuggestedArtists" to unsuggestedArtists,
            "privateSongs" to privateSongs, "dialSongs" to dialSongs, "followed" to followed, "saved" to saved, "recentLists" to recentLists, "later" to later, "pins" to pins,
        )) library.put(key, items.json())
        library.put("recentSearches", JSONArray(searches)).put("history", JSONArray(history.map { it.toJson() })).put("skips", JSONArray(skips.map { it.toJson() }))
            .put("months", JSONArray(months.map { it.toJson() })).put("spotifyMonths", JSONArray(spotifyMonths.map { it.toJson() }))
            .put("playlists", JSONArray(playlists.map { it.toJson() })).put("smartPlaylists", JSONArray(smart.map { it.toJson() }))
            .put("deletedPlaylists", JSONArray(deleted.map { JSONObject().put("playlist", it.playlist.toJson()).put("deleted", stamp(it.at)) }))
            .put("snoozed", JSONArray(snoozed.map { JSONObject().put("item", it.item.toJson()).put("until", stamp(it.until)) }))
            .put("bookmarks", JSONArray(bookmarks.map { JSONObject().put("id", it.id).put("item", it.item.toJson()).put("position", it.position).put("at", stamp(it.at)) }))
        return JSONObject().put("version", 1).put("exportedAt", stamp(Instant.now())).put("library", library).toString()
    }

    /** Adds a backup to what is here, losing nothing; returns what it added. */
    fun restore(text: String): String {
        val whole = runCatching { JSONObject(text) }.getOrNull()
        val library = whole?.obj("library") ?: whole
        require(library != null && listOf("liked", "playlists", "history").any { library.has(it) }) { "That file is not an Encore library backup." }
        require(whole!!.optInt("version", 1) <= 1) { "That backup was made by a newer version of the app." }
        val itemLists = listOf(::liked, ::found, ::hidden, ::hiddenArtists, ::unsuggested, ::unsuggestedArtists, ::privateSongs, ::dialSongs, ::followed, ::saved, ::recentLists, ::later, ::pins)
        val before = itemLists.map { it.get() }
        val oldLists = playlists; val oldHistory = history; val oldSkips = skips; val oldSearches = searches; val oldRaw = raw; val oldSmart = smart; val oldMarks = bookmarks
        val oldMonths = months; val oldSpotify = spotifyMonths; val oldSnoozed = snoozed; val oldDeleted = deleted
        read(library)
        itemLists.forEachIndexed { at, list -> list.set((before[at] + list.get()).distinctBy { if (it.isTrack) it.id else it.listKey }) }
        fun plays(mine: List<Play>, theirs: List<Play>) = (mine + theirs).distinctBy { it.item.id to it.at.epochSecond }.sortedByDescending { it.at }.take(HISTORY_LIMIT)
        fun months(mine: List<Month>, theirs: List<Month>) = (mine + theirs).groupBy { it.month }.map { (_, same) -> same.maxBy { it.plays } }.sortedByDescending { it.month }
        playlists = (oldLists + playlists).groupBy { it.id }.map { (_, copies) -> copies.maxBy { it.updated } }
        history = plays(oldHistory, history); skips = plays(oldSkips, skips)
        months = months(oldMonths, months); spotifyMonths = months(oldSpotify, spotifyMonths)
        smart = (oldSmart + smart).distinctBy { it.id }; bookmarks = (oldMarks + bookmarks).distinctBy { it.id }.sortedByDescending { it.at }.take(200)
        snoozed = (oldSnoozed + snoozed).distinctBy { it.item.id }; deleted = (oldDeleted + deleted).distinctBy { it.playlist.id }.filter { gone -> playlists.none { it.id == gone.playlist.id } }
        found = found.take(12); recentLists = recentLists.take(12); searches = (oldSearches + searches).distinctBy { it.lowercase() }.take(10)
        // This phone's own copies of the fields not shown here win over the backup's.
        raw = JSONObject(library.toString()).also { all -> oldRaw.keys().forEach { all.put(it, oldRaw.get(it)) } }
        save()
        val added = listOf(liked.size - before[0].size, playlists.size - oldLists.size, history.size - oldHistory.size)
        return if (added.all { it <= 0 }) "Everything in that backup is already here." else "Added ${added[0]} liked songs, ${added[1]} playlists and ${added[2]} plays."
    }

    private fun save() {
        val at = file ?: return
        Encore.scope.launch { Downloads.follow() }
        // The lists are immutable, so writing them later is safe; a half-written file never replaces a good one.
        writer.execute {
            runCatching {
                val next = File(at.parentFile, "library.next.json")
                next.writeText(backup())
                if (at.exists()) at.copyTo(File(at.parentFile, "library.previous.json"), overwrite = true)
                check(next.renameTo(at))
            }.onFailure { Encore.scope.launchNotice("The library was not saved. Is the phone full?") }
        }
    }

    // Songs

    fun isLiked(id: String?) = id != null && liked.any { it.videoId == id }
    fun isSavedSong(id: String?) = id != null && (isLiked(id) || playlists.any { list -> list.items.any { it.videoId == id } })

    fun setLiked(item: Item, on: Boolean) {
        liked = liked.filter { it.videoId != item.videoId }.let { if (on) listOf(item) + it else it }
        if (on) { collect(listOf(item)) }
        save()
    }

    /** Likes songs not liked yet, keeping their order; how many there were. */
    fun like(items: List<Item>, collecting: Boolean = true): Int {
        val fresh = items.filter { it.isTrack && it.videoId != null && !isLiked(it.videoId) }.distinctBy { it.videoId }
        if (fresh.isEmpty()) return 0
        liked = fresh + liked
        if (collecting) { collect(fresh) }
        save()
        return fresh.size
    }

    /** Taking songs out of Liked songs, with an Undo that puts them back in their places. */
    fun unlike(ids: Set<String>) {
        val before = liked
        liked = liked.filter { it.videoId !in ids }
        save()
        Notice.show(if (ids.size == 1) "Removed from liked songs" else "Removed ${songs(before.size - liked.size)} from liked songs", "Undo") { liked = before; save() }
    }

    /** What Save to chose: in Liked songs or not, the playlists [ids], and a new one called [name]. */
    fun commit(song: Item, like: Boolean, ids: Set<String>, name: String) {
        val id = song.videoId ?: return
        val before = liked; val old = playlists
        fun inside(list: Playlist) = list.items.any { it.videoId == id }
        val changes = playlists.any { inside(it) != (it.id in ids) } || name.isNotBlank()
        if (like == isLiked(id) && !changes) return
        val now = Instant.now()
        val added = name.isNotBlank() || playlists.any { it.id in ids && !inside(it) }
        playlists = playlists.map { list -> if (inside(list) == (list.id in ids)) list else (if (list.id in ids) list.with(listOf(song)) else list.copy(items = list.items.filter { it.videoId != id })).copy(updated = now) }
        if (name.isNotBlank()) playlists = listOf(Playlist(newId(), name.trim(), listOf(song))) + playlists
        val likes = like || added && Encore.prefs.getBoolean("autoLike", false)
        if (likes && !isLiked(id)) { liked = listOf(song) + liked; collect(listOf(song)) } else if (!likes) liked = liked.filter { it.videoId != id }
        save()
        val count = playlists.count { inside(it) }
        val text = if (count > 0) "Saved in $count playlist${if (count == 1) "" else "s"}" + if (likes) " and Liked songs" else "" else if (likes) "Saved to Liked songs" else "Removed from your lists"
        Notice.show(text, "Undo") { liked = before; playlists = old; save() }
    }

    fun setLikedOrder(items: List<Item>) { liked = items; save() }
    private fun collect(items: List<Item>) { playlists = playlists.map { if (it.collectsLikes) it.with(items) else it } }

    private fun marked(list: List<Item>, item: Item, limit: Int = 500) = if (list.any { it.videoId == item.videoId }) list.filter { it.videoId != item.videoId } else (listOf(item) + list).take(limit)
    fun isHidden(item: Item) = item.videoId != null && hidden.any { it.videoId == item.videoId }
    fun toggleHidden(item: Item) { hidden = marked(hidden, item, 5000); save() }
    fun isUnsuggested(item: Item) = unsuggested.any { it.videoId == item.videoId }
    fun toggleUnsuggested(item: Item) { unsuggested = marked(unsuggested, item); save() }
    fun isPrivate(item: Item) = item.videoId != null && privateSongs.any { it.videoId == item.videoId }
    fun togglePrivate(item: Item) { privateSongs = marked(privateSongs, item); save() }
    fun isInDial(item: Item) = dialSongs.any { it.videoId == item.videoId }
    fun toggleDial(item: Item): Boolean {
        if (!isInDial(item) && dialSongs.size >= 9) return false
        dialSongs = if (isInDial(item)) dialSongs.filter { it.videoId != item.videoId } else dialSongs + item
        save()
        return true
    }
    fun setDial(items: List<Item>) { dialSongs = items; save() }

    private fun artists(list: List<Item>, name: String, id: String?): List<Item> {
        val left = list.filterNot { Rules.sameArtist(it, name, id) }
        return if (left.size < list.size) left else listOf(Item(Kind.artist, name, browseId = id)) + list
    }
    fun isArtistHidden(name: String, id: String?) = hiddenArtists.any { Rules.sameArtist(it, name, id) }
    fun toggleHiddenArtist(name: String, id: String?) { hiddenArtists = artists(hiddenArtists, name, id); save() }
    fun isArtistUnsuggested(name: String, id: String?) = unsuggestedArtists.any { Rules.sameArtist(it, name, id) }
    fun toggleUnsuggestedArtist(name: String, id: String?) { unsuggestedArtists = artists(unsuggestedArtists, name, id); save() }

    fun snoozedUntil(item: Item): Instant? = snoozed.firstOrNull { it.item.videoId == item.videoId && it.until > Instant.now() }?.until
    fun snooze(item: Item) { snoozed = listOf(Snooze(item, Instant.now().plus(30, ChronoUnit.DAYS))) + snoozed.filter { it.item.videoId != item.videoId }; save() }
    fun unsnooze(item: Item) { snoozed = snoozed.filter { it.item.videoId != item.videoId }; save() }

    /** Skipped whenever it starts: hidden, snoozed or by an artist not to play. */
    fun isBlocked(item: Item) = isHidden(item) || snoozedUntil(item) != null || Rules.byAny(item, hiddenArtists)
    fun playable(items: List<Item>) = if (hidden.isEmpty() && hiddenArtists.isEmpty() && snoozed.isEmpty()) items else items.filterNot { isBlocked(it) }
    fun suggestable(items: List<Item>) = playable(items).filterNot { isUnsuggested(it) || Rules.byAny(it, unsuggestedArtists) }

    // Bookmarks

    fun bookmark(item: Item, position: Double) {
        val second = position.toInt().toDouble()
        bookmarks = (listOf(Bookmark(newId(), item, second, Instant.now())) + bookmarks.filterNot { it.item.videoId == item.videoId && kotlin.math.abs(it.position - second) < 5 }).take(200)
        save()
    }
    fun deleteBookmark(mark: Bookmark) { val before = bookmarks; bookmarks = bookmarks - mark; save(); Notice.show("Deleted the bookmark", "Undo") { bookmarks = before; save() } }

    // Lists

    private fun toggled(list: List<Item>, item: Item) =
        if (list.any { it.listKey == item.listKey }) list.filter { it.listKey != item.listKey } else listOf(item) + list

    fun isSaved(item: Item) = saved.any { it.listKey == item.listKey }
    fun toggleSaved(item: Item) { saved = toggled(saved, item); save() }
    fun isFollowed(item: Item) = item.browseId != null && followed.any { it.browseId == item.browseId }
    fun toggleFollow(item: Item) { followed = toggled(followed, item.copy(kind = Kind.artist)); save() }
    fun isPinned(item: Item) = pins.any { it.listKey == item.listKey } || ofList(item.browseId)?.pinned == true
    fun togglePin(item: Item) {
        val list = ofList(item.browseId)
        if (list != null) { playlists = playlists.map { if (it.id == list.id) it.copy(pinned = !it.pinned) else it }; pins = pins.filter { it.listKey != item.listKey } }
        else if (!isPinned(item) && pins.size >= 20) return Notice.show("Up to 20 lists can be pinned")
        else pins = toggled(pins, item)
        save()
    }
    fun orderPins(all: List<Item>) { pins = all; save() }
    fun isLater(item: Item) = later.any { it.id == item.id }
    fun toggleLater(item: Item) { later = if (isLater(item)) later.filter { it.id != item.id } else (later + item).takeLast(300); save() }

    fun noteList(item: Item) {
        recentLists = (listOf(item) + recentLists.filter { it.listKey != item.listKey }).take(12)
        if (isLater(item)) later = later.filter { it.id != item.id }
        save()
    }

    fun forgetList(item: Item) { val before = recentLists; recentLists = recentLists.filter { it.listKey != item.listKey }; save(); Notice.show("Removed ${item.title} from Jump back in", "Undo") { recentLists = before; save() } }

    // Playlists

    /** The pinned first. */
    val ordered: List<Playlist> get() = playlists.sortedByDescending { it.pinned }
    val folders: List<String> get() = playlists.mapNotNull { it.folder }.distinct().sortedBy { it.lowercase() }
    fun playlist(id: String) = playlists.firstOrNull { it.id == id }
    fun ofList(browseId: String?) = browseId?.takeIf { it.startsWith("phone:") }?.let { playlist(it.removePrefix("phone:")) }
    fun smartOf(browseId: String?) = browseId?.takeIf { it.startsWith("phone:smart:") }?.let { id -> smart.firstOrNull { it.id == id.removePrefix("phone:smart:") } }

    fun create(name: String, items: List<Item> = emptyList(), folder: String? = null): Playlist {
        val list = Playlist(newId(), name.trim().ifEmpty { "My playlist" }, items.filter { it.videoId != null }.distinctBy { it.videoId }, folder = folder)
        playlists = listOf(list) + playlists
        save()
        return list
    }

    fun change(id: String, edit: (Playlist) -> Playlist) { playlists = playlists.map { if (it.id == id) edit(it).copy(updated = Instant.now()) else it }; save() }

    /** Adds songs to a playlist; when Settings says so they are liked too. */
    fun add(id: String, items: List<Item>): Int {
        val before = playlist(id)?.items?.size ?: return 0
        change(id) { it.with(items) }
        if (Encore.prefs.getBoolean("autoLike", false)) like(items)
        return (playlist(id)?.items?.size ?: before) - before
    }

    fun toggleIn(id: String, item: Item) {
        val list = playlist(id) ?: return
        if (list.items.any { it.videoId == item.videoId }) change(id) { it.copy(items = it.items.filter { song -> song.videoId != item.videoId }) } else add(id, listOf(item))
    }

    fun removeFrom(id: String, ids: Set<String>) {
        val before = playlist(id) ?: return
        change(id) { it.copy(items = it.items.filter { song -> song.videoId !in ids }) }
        Notice.show("Removed ${songs(before.items.size - (playlist(id)?.items?.size ?: 0))}", "Undo") { change(id) { it.copy(items = before.items) } }
    }

    fun duplicate(id: String): Playlist? {
        val at = playlists.indexOfFirst { it.id == id }.takeIf { it >= 0 } ?: return null
        val copy = playlists[at].copy(id = newId(), name = playlists[at].name + " copy", updated = Instant.now(), pinned = false, collectsLikes = false)
        playlists = playlists.toMutableList().apply { add(at + 1, copy) }
        save()
        return copy
    }

    fun combine(id: String, other: String): Playlist? {
        val one = playlist(id) ?: return null; val two = playlist(other) ?: return null
        return create("${one.name} + ${two.name}", one.items + two.items, one.folder)
    }

    fun renameFolder(from: String, to: String?) { playlists = playlists.map { if (it.folder == from) it.copy(folder = to?.trim()?.ifEmpty { null }) else it }; save() }
    fun setOrder(lists: List<Playlist>) { playlists = lists; save() }

    /** Deleted playlists wait 30 days in Recently deleted. */
    fun delete(id: String) {
        val list = playlist(id) ?: return
        val before = playlists; val recent = recentLists
        deleted = (listOf(Deleted(list, Instant.now())) + deleted.filter { it.playlist.id != id && it.kept }).take(30)
        playlists = playlists.filter { it.id != id }; recentLists = recentLists.filter { it.browseId != "phone:$id" }
        save()
        Notice.show("Deleted ${list.name}", "Undo") { playlists = before; recentLists = recent; deleted = deleted.filter { it.playlist.id != id }; save() }
    }
    fun recover(gone: Deleted) { deleted = deleted.filter { it.playlist.id != gone.playlist.id }; if (playlist(gone.playlist.id) == null) playlists = playlists + gone.playlist; save() }
    fun forget(gone: Deleted) { deleted = deleted.filter { it.playlist.id != gone.playlist.id }; save() }

    fun put(one: Smart) { val named = one.copy(name = one.name.trim().ifEmpty { "Smart playlist" }); smart = if (smart.any { it.id == one.id }) smart.map { if (it.id == one.id) named else it } else smart + named; save() }
    fun deleteSmart(id: String) { val before = smart; smart = smart.filter { it.id != id }; recentLists = recentLists.filter { it.browseId != "phone:smart:$id" }; save(); Notice.show("Smart playlist deleted", "Undo") { smart = before; save() } }

    // History and searches

    fun played(item: Item, from: String?) {
        val newest = history.firstOrNull()
        if (newest?.item?.videoId == item.videoId && newest != null && newest.at.isAfter(Instant.now().minusSeconds(60))) return
        val all = listOf(Play(item, Instant.now(), from)) + history
        val cutoff = Instant.now().minus(90, ChronoUnit.DAYS)
        val (kept, old) = all.withIndex().partition { (at, play) -> at < HISTORY_LIMIT && play.at >= cutoff }
        history = kept.map { it.value }
        archive(old.map { it.value })
        if (item.isTrack) later = later.filter { it.id != item.id }
        save()
    }

    private fun archive(old: List<Play>) {
        for ((month, plays) in old.groupBy { Month.key(it.at) }) {
            val known = months.firstOrNull { it.month == month } ?: Month(month)
            months = (months.filter { it.month != month } + known.with(plays)).sortedByDescending { it.month }
        }
    }

    fun skipped(item: Item) { val cutoff = Instant.now().minus(90, ChronoUnit.DAYS); skips = (listOf(Play(item, Instant.now())) + skips.filter { it.at >= cutoff }).take(2000); save() }
    fun unskip(item: Item) { skips.firstOrNull()?.takeIf { it.item.videoId == item.videoId }?.let { skips = skips.drop(1); save() } }
    fun removePlay(play: Play) { history = history - play; save() }
    fun clearHistory() { history = emptyList(); months = emptyList(); spotifyMonths = emptyList(); skips = emptyList(); save() }
    fun importMonths(new: List<Month>) { val names = new.map { it.month }.toSet(); spotifyMonths = (spotifyMonths.filter { it.month !in names } + new).sortedByDescending { it.month }; save() }
    fun changeSpotifyMonths(edit: (Month) -> Month) { spotifyMonths = spotifyMonths.map(edit); save() }

    fun noteSearch(text: String) { searches = (listOf(text) + searches.filter { !it.equals(text, true) }).take(10); save() }
    fun noteFound(item: Item) { found = (listOf(item) + found.filter { it.id != item.id }).take(12); save() }
    fun forgetSearch(text: String) { searches = searches - text; save() }
    fun forgetFound(item: Item) { found = found.filter { it.id != item.id }; save() }
    fun clearSearches() { searches = emptyList(); found = emptyList(); save() }
}
