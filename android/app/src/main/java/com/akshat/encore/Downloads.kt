package com.akshat.encore

import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.io.File
import java.time.Instant
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

/** Songs kept on the phone, and the queue of those on their way (`Fetcher` brings them). */
object Downloads {
    data class Saved(val item: Item, val file: String, val bytes: Long, val at: Instant)

    private val folder get() = File(Encore.app.filesDir, "songs").apply { mkdirs() }
    private val index get() = File(folder, "songs.json")

    var saved by mutableStateOf(listOf<Saved>()); private set
    private var ids = setOf<String?>()
    var waiting by mutableStateOf(listOf<Item>()); private set
    var current by mutableStateOf<Item?>(null); private set
    var failed by mutableStateOf(listOf<Item>()); private set
    var progress by mutableDoubleStateOf(0.0)
    var paused by mutableStateOf(false); private set
    var reason by mutableStateOf<String?>(null); private set
    private val tries = HashMap<String, Int>()

    /** Offline mode: only songs on the phone play, and nothing downloads. */
    var offlineMode by mutableStateOf(false); private set
    var online by mutableStateOf(true); private set
    val offline: Boolean get() = offlineMode || !online
    private var free = true

    val count: Int get() = saved.size
    val bytes: Long get() = saved.sumOf { it.bytes }
    val active: Boolean get() = current != null || waiting.isNotEmpty()

    fun load() {
        val all = runCatching { JSONArray(index.readText()).list() }.getOrDefault(emptyList()).mapNotNull { one ->
            val json = one as? JSONObject ?: return@mapNotNull null
            Item.from(json.obj("item"))?.let { Saved(it, json.str("file") ?: "", json.optLong("bytes"), instant(json.opt("at")) ?: Instant.EPOCH) }
        }.filter { File(folder, it.file).exists() }
        set(all)
        // What no song owns is left from a download cut off by the app closing.
        val owned = all.flatMap { listOf(it.file, "${it.item.videoId}.lyrics") }.toSet() + index.name
        folder.listFiles()?.filter { it.name !in owned }?.forEach { it.delete() }
        lists = runCatching { JSONArray(listFile.readText()).list() }.getOrDefault(emptyList()).mapNotNull { one -> (one as? JSONObject)?.let { json -> Item.from(json.obj("item"))?.let { Listed(it, json.items("songs")) } } }
        waiting = runCatching { JSONObject(Encore.prefs.getString("downloadQueue", "{}")!!).items("songs") }.getOrDefault(emptyList())
        paused = Encore.prefs.getBoolean("downloadsPaused", false); offlineMode = Encore.prefs.getBoolean("offlineMode", false)
        val network = Encore.app.getSystemService(ConnectivityManager::class.java)
        fun look(can: NetworkCapabilities?) { online = can != null; free = can?.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED) ?: true; Encore.scope.launch { conditions() } }
        look(network.getNetworkCapabilities(network.activeNetwork))
        network.registerDefaultNetworkCallback(object : ConnectivityManager.NetworkCallback() {
            override fun onCapabilitiesChanged(at: android.net.Network, can: NetworkCapabilities) { Encore.scope.launch { look(can) } }
            override fun onLost(at: android.net.Network) { Encore.scope.launch { look(null) } }
        })
    }

    private fun set(all: List<Saved>) { ids = all.map { it.item.videoId }.toSet(); saved = all }
    private fun keep() {
        set(saved)
        val text = JSONArray(saved.map { JSONObject().put("item", it.item.toJson()).put("file", it.file).put("bytes", it.bytes).put("at", stamp(it.at)) }).toString()
        runCatching { File(folder, "songs.next").also { it.writeText(text) }.renameTo(index) }
    }
    private fun keepQueue() = Encore.prefs.edit().putString("downloadQueue", JSONObject().put("songs", (listOfNotNull(current) + waiting).json()).toString()).apply()

    fun contains(id: String?): Boolean { saved; return id != null && id in ids }
    fun item(id: String?): Item? = saved.firstOrNull { it.item.videoId == id }?.item
    fun file(id: String?): File? = if (!contains(id)) null else saved.first { it.item.videoId == id }.let { File(folder, it.file) }.takeIf { it.exists() }
    fun isQueued(id: String?) = id != null && (current?.videoId == id || waiting.any { it.videoId == id })
    fun lyrics(id: String): Music.Lyrics? = if (!contains(id)) null else runCatching { LyricsKept.read(JSONObject(File(folder, "$id.lyrics").readText())) }.getOrNull()

    // Queue

    /** Lists downloaded as lists: what they held then, to open without a connection and to follow what joins them. */
    data class Listed(val item: Item, val songs: List<Item>)
    var lists by mutableStateOf(listOf<Listed>()); private set
    private val listFile get() = File(Encore.app.filesDir, "download-lists.json")
    private fun keepLists(all: List<Listed>) { lists = all; runCatching { listFile.writeText(JSONArray(all.map { JSONObject().put("item", it.item.toJson()).put("songs", it.songs.json()) }).toString()) } }
    fun list(key: String): Listed? = lists.firstOrNull { it.item.listKey == key }
    fun forgetList(key: String) = keepLists(lists.filter { it.item.listKey != key })

    /** Songs that joined a downloaded list come too; ones removed by hand stay away, as they are known already. */
    fun follow() {
        if (Encore.prefs.getBoolean("smartDownloads", false)) Mixes.all(Store.history, emptyList()).firstOrNull { it.title == "On repeat" }?.let { mix ->
            val known = Encore.prefs.getStringSet("smartKnown", emptySet())!!
            val fresh = mix.items.filter { it.videoId !in known }
            if (fresh.isNotEmpty()) { Encore.prefs.edit().putStringSet("smartKnown", known + fresh.mapNotNull { it.videoId }).apply(); add(fresh) }
        }
        for (list in lists) {
            val songs = Mine.songs(list.item) ?: continue
            if (songs == list.songs) continue
            val known = list.songs.map { it.videoId }.toSet()
            keepLists(lists.map { if (it.item.listKey == list.item.listKey) Listed(it.item, songs) else it })
            add(songs.filter { it.videoId !in known })
        }
    }

    fun add(items: List<Item>, name: String? = null, source: Item? = null) {
        if (source != null) keepLists(listOf(Listed(source, items)) + lists.filter { it.item.listKey != source.listKey })
        val fresh = items.filter { it.videoId != null && !contains(it.videoId) && !isQueued(it.videoId) }.distinctBy { it.videoId }
        if (name != null) Notice.show(if (fresh.isEmpty()) "$name is on this phone" else "Downloading ${songs(fresh.size)}", "Show") { Ui.open(Route.More("Downloads")) }
        if (fresh.isEmpty()) return
        failed = failed.filter { old -> fresh.none { it.videoId == old.videoId } }
        fresh.forEach { tries.remove(it.videoId) }
        waiting = waiting + fresh
        keepQueue(); next()
    }

    fun cancel(which: List<String>) {
        waiting = waiting.filter { it.videoId !in which }
        if (current?.videoId in which) { current = null; Fetcher.stop() }
        keepQueue(); next()
    }
    fun cancelAll() { waiting = emptyList(); current = null; Fetcher.stop(); keepQueue(); reason = null }
    fun pause(on: Boolean) { paused = on; Encore.prefs.edit().putBoolean("downloadsPaused", on).apply(); conditions() }
    fun retry() { val all = failed; failed = emptyList(); add(all) }

    fun changeOffline(on: Boolean) { offlineMode = on; Encore.prefs.edit().putBoolean("offlineMode", on).apply(); if (on && Player.playing && !SavedPlayer.active) Player.pause(); conditions() }

    private fun blocker(): String? {
        return when {
            paused -> "Paused"
            offlineMode -> "Offline mode is on"
            !online -> "Waiting for a connection"
            !free && Encore.prefs.getBoolean("wifiOnly", true) -> "Waiting for Wi-Fi"
            folder.usableSpace < 1_000_000_000L -> "Less than 1 GB is free on this phone"
            else -> null
        }
    }

    /** Something changed that downloads wait for, or that stops them. */
    fun conditions() {
        val why = blocker()
        reason = why.takeIf { active }
        if (why != null) { current?.let { waiting = listOf(it) + waiting; current = null; Fetcher.stop(); keepQueue() } } else next()
    }

    private fun next() {
        if (current != null) return
        reason = blocker().takeIf { waiting.isNotEmpty() }
        if (reason != null) return
        val song = waiting.firstOrNull() ?: return Fetcher.rest()
        waiting = waiting.drop(1); current = song; progress = 0.0
        keepQueue()
        Fetcher.fetch(song)
    }

    fun done(id: String, from: File, type: String) {
        val song = current?.takeIf { it.videoId == id } ?: return
        val name = "$id.$type"
        if (!from.renameTo(File(folder, name))) return lost("the phone could not keep it")
        saved = listOf(Saved(song, name, File(folder, name).length(), Instant.now())) + saved.filter { it.item.videoId != id }
        keep(); makeRoom(id)
        current = null; keepQueue(); next()
        // Its lyrics too, for when there is no connection.
        Encore.scope.launch { runCatching { Music.lyrics(song) }.getOrNull()?.let { runCatching { File(folder, "$id.lyrics").writeText(LyricsKept.write(it).toString()) } } }
    }

    /** A try failed: another later, and after three it waits for Retry. */
    fun lost(why: String) {
        val song = current ?: return
        android.util.Log.i("Encore", "Download of ${song.videoId} failed: $why")
        current = null
        val count = (tries[song.videoId] ?: 0) + 1
        tries[song.videoId!!] = count
        if (count < 3) waiting = waiting + song else failed = failed + song
        keepQueue()
        Encore.scope.launch { delay(3000); next() }
    }

    fun remove(which: List<String>) {
        val gone = saved.filter { it.item.videoId in which && !(SavedPlayer.active && Player.videoId == it.item.videoId) }
        set(saved - gone.toSet()); keep()
        // The files stay while Undo shows.
        Notice.show("Removed ${if (gone.size == 1) "the download" else "${gone.size} downloads"}", "Undo") { set(gone + saved); keep() }
        Encore.scope.launch { delay(8000); for (one in gone) if (!contains(one.item.videoId)) { File(folder, one.file).delete(); File(folder, "${one.item.videoId}.lyrics").delete() } }
    }

    /** Past the limit, songs not liked and played longest ago go first. */
    fun makeRoom(but: String? = null) {
        val limit = Encore.prefs.getInt("downloadLimitMb", 2000) * 1_000_000L
        if (limit == 0L || bytes <= limit) return
        val last = HashMap<String?, Instant>(); for (play in Store.history) last.putIfAbsent(play.item.videoId, play.at)
        val order = saved.filter { it.item.videoId != but && it.item.videoId != Player.videoId }.sortedWith(compareBy({ Store.isLiked(it.item.videoId) }, { last[it.item.videoId] ?: it.at }))
        var over = bytes - limit
        val gone = order.takeWhile { one -> (over > 0).also { over -= one.bytes } }
        set(saved - gone.toSet()); keep()
        for (one in gone) { File(folder, one.file).delete(); File(folder, "${one.item.videoId}.lyrics").delete() }
    }

    /** Downloads not played in 90 days. */
    fun stale(): List<String> { val cutoff = Instant.now().minusSeconds(90 * 86_400L); val played = Store.history.map { it.item.videoId }.toSet(); return saved.filter { it.at < cutoff && it.item.videoId !in played }.mapNotNull { it.item.videoId } }

    fun size(bytes: Long) = if (bytes >= 1_000_000_000) "%.1f GB".format(bytes / 1e9) else "${bytes / 1_000_000} MB"
    val space: Long get() = folder.usableSpace

    fun temporary(name: String) = File(folder, name)
}
