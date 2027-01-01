package com.akshat.encore

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.io.File
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

/** What the account holds of this phone's library, as of the last sync. */
data class Linked(val accountId: String, val name: String, val about: String, val videoIds: List<String>)
data class Mirror(val likes: Set<String> = emptySet(), val playlists: Map<String, Linked> = emptyMap(), val saved: Set<String> = emptySet(), val readLikes: Boolean = false, val writes: List<Long> = emptyList())

sealed interface Change {
    data class Like(val id: String, val on: Boolean) : Change
    data class Save(val id: String, val on: Boolean) : Change
    data class Create(val list: String, val name: String, val about: String, val ids: List<String>) : Change
    data class Rename(val list: String, val account: String, val name: String, val about: String) : Change
    data class Add(val list: String, val account: String, val ids: List<String>) : Change
    data class Remove(val list: String, val account: String, val ids: List<String>) : Change
    data class Delete(val list: String, val account: String) : Change

    val removes: Boolean get() = this is Remove || this is Delete || this is Like && !on || this is Save && !on
    val summary: String get() = when (this) {
        is Like -> if (on) "Liking a song" else "Unliking a song"; is Save -> if (on) "Saving an album or playlist" else "Removing an album or playlist"
        is Create -> "Making “$name”"; is Rename -> "Renaming “$name”"; is Add -> "Adding ${songs(ids.size)} to a playlist"; is Remove -> "Removing ${songs(ids.size)} from a playlist"; is Delete -> "Deleting a playlist"
    }
}

/** Which writes bring the account in step, a port of `AccountSync.swift` with the same limits. */
object SyncRules {
    const val BATCH = 100
    fun bare(id: String) = if (id.startsWith("VL") && id.length > 2) id.drop(2) else id
    private fun name(name: String) = name.replace("<", "").replace(">", "").trim().ifEmpty { "Playlist" }

    fun changes(liked: List<Item>, saved: List<Item>, playlists: List<Playlist>, mirror: Mirror): List<Change> {
        val all = mutableListOf<Change>()
        val lists = playlists.filter { !it.playsPrivate }.sortedByDescending { it.updated }
        for (list in lists) {
            val ids = list.items.mapNotNull { it.videoId }.distinct(); val about = list.about?.trim() ?: ""
            val linked = mirror.playlists[list.id]
            if (linked == null) { all += Change.Create(list.id, name(list.name), about, ids.take(BATCH)); continue }
            if (linked.name != name(list.name) || linked.about != about) all += Change.Rename(list.id, linked.accountId, name(list.name), about)
            ids.filter { it !in linked.videoIds.toSet() }.chunked(BATCH).forEach { all += Change.Add(list.id, linked.accountId, it) }
            linked.videoIds.filter { it !in ids.toSet() }.chunked(BATCH).forEach { all += Change.Remove(list.id, linked.accountId, it) }
        }
        for ((id, linked) in mirror.playlists.toSortedMap()) if (lists.none { it.id == id }) all += Change.Delete(id, linked.accountId)
        val own = mirror.playlists.values.map { it.accountId }.toSet()
        val wanted = saved.mapNotNull { it.playlistId?.let(::bare) }.distinct().filter { it !in own }
        wanted.filter { it !in mirror.saved }.forEach { all += Change.Save(it, true) }
        (mirror.saved - wanted.toSet()).sorted().forEach { all += Change.Save(it, false) }
        val likes = liked.mapNotNull { it.videoId }.distinct()
        (mirror.likes - likes.toSet()).sorted().forEach { all += Change.Like(it, false) }
        likes.filter { it !in mirror.likes }.forEach { all += Change.Like(it, true) }
        return all
    }

    /** Large removals wait for the user: a lost library must not empty the account. */
    fun held(changes: List<Change>): String? {
        val unlikes = changes.count { it is Change.Like && !it.on }; val deletes = changes.count { it is Change.Delete }
        val unsaves = changes.count { it is Change.Save && !it.on }; val removed = changes.sumOf { (it as? Change.Remove)?.ids?.size ?: 0 }
        val parts = listOfNotNull(
            "unlike $unlikes songs".takeIf { unlikes > 25 }, "delete $deletes playlists".takeIf { deletes > 3 }, "remove $unsaves saved albums and playlists".takeIf { unsaves > 10 }, "take $removed songs out of playlists".takeIf { removed > 100 },
        )
        return if (parts.isEmpty()) null else "Sync would ${parts.joinToString(", ")} on the account."
    }

    fun apply(change: Change, to: Mirror, created: String? = null): Mirror {
        fun edit(id: String, how: (Linked) -> Linked) = to.playlists[id]?.let { to.copy(playlists = to.playlists + (id to how(it))) } ?: to
        return when (change) {
            is Change.Like -> to.copy(likes = if (change.on) to.likes + change.id else to.likes - change.id)
            is Change.Save -> to.copy(saved = if (change.on) to.saved + change.id else to.saved - change.id)
            is Change.Create -> if (created == null) to else to.copy(playlists = to.playlists + (change.list to Linked(bare(created), change.name, change.about, change.ids)))
            is Change.Rename -> edit(change.list) { it.copy(name = change.name, about = change.about) }
            is Change.Add -> edit(change.list) { it.copy(videoIds = it.videoIds + change.ids) }
            is Change.Remove -> edit(change.list) { it.copy(videoIds = it.videoIds - change.ids.toSet()) }
            is Change.Delete -> to.copy(playlists = to.playlists - change.list)
        }
    }

    /** When the next write may go: 3 seconds apart, 200 a day. */
    fun nextWrite(writes: List<Long>, now: Long): Long? {
        val recent = writes.filter { now - it < 86_400_000 }
        if (recent.size >= 200) return recent.min() + 86_400_000
        return recent.maxOrNull()?.plus(3000)?.takeIf { it > now }
    }

    fun request(change: Change, entries: Map<String, List<String>> = emptyMap()): Pair<String, JSONObject>? {
        fun target(key: String, id: String) = JSONObject().put("target", JSONObject().put(key, id))
        fun edit(account: String, actions: List<JSONObject>) = if (actions.isEmpty()) null else "browse/edit_playlist" to JSONObject().put("playlistId", bare(account)).put("actions", JSONArray(actions))
        return when (change) {
            is Change.Like -> (if (change.on) "like/like" else "like/removelike") to target("videoId", change.id)
            is Change.Save -> (if (change.on) "like/like" else "like/removelike") to target("playlistId", change.id)
            is Change.Create -> "playlist/create" to JSONObject().put("title", change.name).put("description", change.about).put("privacyStatus", "PRIVATE").put("videoIds", JSONArray(change.ids))
            is Change.Rename -> edit(change.account, listOfNotNull(JSONObject().put("action", "ACTION_SET_PLAYLIST_NAME").put("playlistName", change.name), change.about.ifEmpty { null }?.let { JSONObject().put("action", "ACTION_SET_PLAYLIST_DESCRIPTION").put("playlistDescription", it) }))
            is Change.Add -> edit(change.account, change.ids.map { JSONObject().put("action", "ACTION_ADD_VIDEO").put("addedVideoId", it).put("dedupeOption", "DEDUPE_OPTION_SKIP") })
            is Change.Remove -> edit(change.account, change.ids.flatMap { id -> (entries[id] ?: emptyList()).map { JSONObject().put("action", "ACTION_REMOVE_VIDEO").put("setVideoId", it).put("removedVideoId", id) } })
            is Change.Delete -> "playlist/delete" to JSONObject().put("playlistId", bare(change.account))
        }
    }

    /** Why YouTube Music did not do it; null when it did. */
    fun refusal(change: Change, answer: JSONObject): String? = when {
        (answer.arr("actions").firstOrNull() as? JSONObject)?.has("showEngagementPanelEndpoint") == true -> "YouTube Music asked to confirm"
        change is Change.Create -> if (answer.str("playlistId").isNullOrEmpty()) "no playlist in the answer" else null
        change is Change.Rename || change is Change.Add || change is Change.Remove -> answer.str("status").let { if (it?.contains("SUCCEEDED") == true) null else "YouTube Music answered ${it ?: "without a status"}" }
        else -> null
    }
}

/** Keeps the signed-in account's likes, playlists and saved lists in step with this phone, once turned on. */
object AccountSync {
    var on by mutableStateOf(Encore.prefs.getBoolean("accountSync", false)); private set
    var status by mutableStateOf<String?>(null); private set
    /** When everything last matched. */
    var stepAt: java.time.LocalTime by mutableStateOf(java.time.LocalTime.now()); private set
    var problem by mutableStateOf<String?>(null); private set
    var held by mutableStateOf<String?>(null); private set
    var pending by mutableIntStateOf(0); private set
    private val file get() = File(Encore.app.filesDir, "account.json")
    private var mirror: Mirror = Mirror()
    /** A record that did not read is never replaced by an empty one, which would write everything again. */
    private var unread = false
    private var job: Job? = null
    private var allowed = false
    private var lastRead = 0L
    private var retryAt = 0L
    private var wait = 120_000L
    private var refused: Pair<Change, Int>? = null
    private var skipped = 0

    init {
        if (file.exists()) runCatching { mirror = read(JSONObject(file.readText())) }.onFailure { unread = true }
    }

    private fun read(json: JSONObject) = Mirror(
        json.arr("likes").filterIsInstance<String>().toSet(),
        json.obj("playlists")?.let { all -> all.keys().asSequence().associateWith { id -> all.getJSONObject(id).let { Linked(it.getString("accountId"), it.getString("name"), it.optString("about"), it.arr("videoIds").filterIsInstance<String>()) } } } ?: emptyMap(),
        json.arr("saved").filterIsInstance<String>().toSet(), json.optBoolean("readLikes"), json.arr("writes").mapNotNull { (it as? Number)?.toLong() },
    )

    private fun keep(new: Mirror) {
        mirror = new
        val json = JSONObject().put("likes", JSONArray(new.likes)).put("saved", JSONArray(new.saved)).put("readLikes", new.readLikes).put("writes", JSONArray(new.writes))
            .put("playlists", JSONObject().apply { for ((id, one) in new.playlists) put(id, JSONObject().put("accountId", one.accountId).put("name", one.name).put("about", one.about).put("videoIds", JSONArray(one.videoIds))) })
        runCatching { File(file.path + ".next").also { it.writeText(json.toString()) }.renameTo(file) }
    }

    fun turn(to: Boolean) { on = to; Encore.prefs.edit().putBoolean("accountSync", to).apply(); problem = null; if (to) now() else { job?.cancel(); job = null; status = null; held = null; pending = 0 } }
    fun now() { job?.cancel(); job = null; retryAt = 0; wait = 120_000; lastRead = 0; problem = null; start() }
    fun allowRemovals() { allowed = true; held = null; now() }
    /** The account's extra things stay there, and are forgotten here. */
    fun keepAccount() {
        var left = mirror
        for (change in SyncRules.changes(Store.liked, Store.saved, Store.playlists, mirror)) if (change.removes) left = SyncRules.apply(change, left)
        keep(left); held = null; now()
    }
    /** Starts over, as for another account: likes there are read again and playlists made again. */
    fun forget() { keep(Mirror()); unread = false; now() }

    /** Runs while the app is open; a library change is picked up by the next look. */
    fun start() {
        if (!on || unread || job?.isActive == true) { if (unread) problem = "The sync record did not read. Choose Start over to write it again."; return }
        job = Encore.scope.launch { while (isActive && on) { val rest = pass(); delay(rest) } }
    }

    private fun blocker() = when {
        Downloads.offlineMode -> "Offline mode is on"; !Downloads.online -> "Waiting for a connection"; !Page.front -> "Carries on when the app is open"
        !Page.ready -> "Waiting for YouTube Music to load"; !Player.loggedIn -> "Waiting for the spare account's sign-in"; else -> null
    }

    /** One look: at most one write. Returns how long until the next. */
    private suspend fun pass(): Long {
        blocker()?.let { status = it; return 5000 }
        val now = System.currentTimeMillis()
        if (retryAt > now) { status = "Trying again shortly"; return 5000 }
        if (now - lastRead > 300_000) {
            runCatching { readLikes() }.onFailure { if (it is kotlinx.coroutines.CancellationException && it !is kotlinx.coroutines.TimeoutCancellationException) throw it; failed("The account's liked songs did not load"); return 5000 }
            lastRead = now
        }
        var changes = SyncRules.changes(Store.liked, Store.saved, Store.playlists, mirror)
        held = if (allowed) null else SyncRules.held(changes)
        if (held != null) changes = changes.filter { !it.removes }
        pending = changes.size
        val next = changes.firstOrNull() ?: run { status = if (held == null) "In step" else "Removals wait for you"; if (held == null) { allowed = false; stepAt = java.time.LocalTime.now() }; return 8000 }
        SyncRules.nextWrite(mirror.writes, now)?.let { at -> if (at - now > 60_000) status = "The day's limit is reached; it carries on later"; return (at - now).coerceIn(500, 60_000) }
        status = next.summary
        try {
            val entries = if (next is Change.Remove) entries(next.account) else emptyMap()
            val request = SyncRules.request(next, entries)
            if (request == null) { keep(SyncRules.apply(next, mirror)); return 100 }
            val answer = Page.request(request.first, request.second)
            keep(mirror.copy(writes = mirror.writes.filter { now - it < 86_400_000 } + System.currentTimeMillis()))
            val no = SyncRules.refusal(next, answer)
            if (no == null) { keep(SyncRules.apply(next, mirror, answer.str("playlistId"))); wait = 120_000; problem = null; refused = null; skipped = 0; return 3000 }
            val count = (refused?.takeIf { it.first == next }?.second ?: 0) + 1
            refused = next to count
            // One thing YouTube keeps refusing does not hold up the rest.
            if (count >= 3 && skipped < 3 && next !is Change.Create) { keep(SyncRules.apply(next, mirror)); refused = null; skipped++; return 3000 }
            failed("${next.summary} failed ($no)")
        } catch (stopped: kotlinx.coroutines.CancellationException) {
            if (stopped is kotlinx.coroutines.TimeoutCancellationException) failed("${next.summary} failed (no answer)") else throw stopped
        } catch (error: Exception) {
            val list = when (next) { is Change.Add -> next.list; is Change.Remove -> next.list; is Change.Rename -> next.list; is Change.Delete -> next.list; else -> null }
            // The account's copy is gone (deleted elsewhere): made again.
            if (list != null && error.message?.contains("404") == true) keep(mirror.copy(playlists = mirror.playlists - list)) else failed("${next.summary} failed (${error.message})")
        }
        return 3000
    }

    private fun failed(why: String) { problem = why; Page.note("Account sync: $why"); retryAt = System.currentTimeMillis() + wait; wait = (wait * 2).coerceAtMost(3_600_000) }

    /** Songs liked on the account join this phone's: after what is here the first time, on top later. */
    private suspend fun readLikes() {
        val fresh = Music.accountLikes().filter { it.videoId != null && it.videoId !in mirror.likes }.distinctBy { it.videoId }
        val here = Store.liked.mapNotNull { it.videoId }.toSet()
        val new = fresh.filter { it.videoId !in here }
        if (new.isNotEmpty()) Store.setLikedOrder(if (mirror.readLikes) new + Store.liked else Store.liked + new)
        keep(mirror.copy(likes = mirror.likes + fresh.mapNotNull { it.videoId }, readLikes = true))
    }

    /** Each song's own entries in the account's playlist, which a removal must name. */
    private suspend fun entries(account: String): Map<String, List<String>> {
        val found = HashMap<String, List<String>>()
        fun walk(value: Any?) {
            when (value) {
                is JSONArray -> value.list().forEach(::walk)
                is JSONObject -> {
                    value.obj("playlistItemData")?.let { data -> val id = data.str("videoId"); val entry = data.str("playlistSetVideoId"); if (id != null && entry != null) found[id] = ((found[id] ?: emptyList()) + entry).distinct() }
                    value.keys().forEach { walk(value.opt(it)) }
                }
            }
        }
        Music.pages("VL" + SyncRules.bare(account)) { walk(it) }
        return found
    }
}
