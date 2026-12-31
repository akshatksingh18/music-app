package com.akshat.encore

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.net.HttpURLConnection
import java.net.URL
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/** Finished songs sent to ListenBrainz with the user's own token, once connected in Settings. */
object Scrobbler {
    private const val HOST = "https://api.listenbrainz.org/1/"
    var user by mutableStateOf(Encore.prefs.getString("listenUser", null)); private set
    var on by mutableStateOf(Encore.prefs.getBoolean("scrobbling", false)); private set
    var problem by mutableStateOf<String?>(null); private set
    private val token: String? get() = Encore.prefs.getString("listenToken", null)
    private var queue: List<JSONObject> = runCatching { JSONArray(Encore.prefs.getString("listens", "[]")).list().filterIsInstance<JSONObject>() }.getOrDefault(emptyList())
    val waiting: Int get() = queue.size
    private var sending = false
    private var counted: String? = null
    private var startedAt = 0L

    fun follow(song: Item, at: Double, length: Double, playing: Boolean, changed: Boolean) {
        if (!on || token == null || Extras.keepsPrivate(song)) return
        if (changed || startedAt == 0L) { counted = null; startedAt = System.currentTimeMillis() / 1000 - at.toLong(); if (playing) Encore.scope.launch { post(JSONObject().put("listen_type", "playing_now").put("payload", JSONArray().put(JSONObject().put("track_metadata", track(song))))) } }
        if (!playing || counted == song.videoId || length <= 30 || at < minOf(length / 2, 240.0)) return
        counted = song.videoId
        queue = (queue + JSONObject().put("listened_at", startedAt).put("track_metadata", track(song))).takeLast(1000)
        keep(); flush()
    }

    private fun track(song: Item) = JSONObject().put("artist_name", song.artist.ifEmpty { "Unknown artist" }).put("track_name", song.title).apply { if (song.album.isNotEmpty()) put("release_name", song.album) }.put(
        "additional_info", JSONObject().put("media_player", "Encore").put("submission_client", "Encore").put("submission_client_version", BuildInfo.version).put("music_service", "music.youtube.com")
            .put("origin_url", "https://music.youtube.com/watch?v=${song.videoId}").apply { song.duration?.let { put("duration_ms", (it * 1000).toLong()) } },
    )

    private fun keep() = Encore.prefs.edit().putString("listens", JSONArray(queue).toString()).apply()

    fun flush() {
        if (!on || sending || queue.isEmpty() || token == null) return
        sending = true
        Encore.scope.launch {
            var size = 100
            while (queue.isNotEmpty()) {
                val batch = queue.take(size)
                val status = post(JSONObject().put("listen_type", if (batch.size == 1) "single" else "import").put("payload", JSONArray(batch)))
                when {
                    status == 200 -> { queue = queue.drop(batch.size); problem = null }
                    // One bad listen refuses them all: one at a time finds it.
                    (status == 400 || status == 413) && batch.size > 1 -> size = 1
                    status == 400 || status == 413 -> { queue = queue.drop(1); problem = "ListenBrainz refused a listen" }
                    status == 401 || status == 403 -> { problem = "ListenBrainz did not accept the token. Connect again."; break }
                    else -> { problem = "Not sent yet: listens wait on the phone"; break }
                }
                keep()
            }
            keep(); sending = false
        }
    }

    private suspend fun post(body: JSONObject): Int = withContext(Dispatchers.IO) {
        runCatching {
            val connection = URL(HOST + "submit-listens").openConnection() as HttpURLConnection
            connection.requestMethod = "POST"; connection.doOutput = true; connection.connectTimeout = 15_000; connection.readTimeout = 15_000
            connection.setRequestProperty("Content-Type", "application/json"); connection.setRequestProperty("Authorization", "Token $token")
            connection.outputStream.use { it.write(body.toString().toByteArray()) }
            connection.responseCode.also { connection.disconnect() }
        }.getOrDefault(0)
    }

    suspend fun connect(typed: String): Boolean {
        val key = typed.trim()
        if (key.isEmpty()) return false
        val name = withContext(Dispatchers.IO) {
            runCatching {
                val connection = URL(HOST + "validate-token").openConnection() as HttpURLConnection
                connection.connectTimeout = 15_000; connection.readTimeout = 15_000; connection.setRequestProperty("Authorization", "Token $key")
                JSONObject(connection.inputStream.bufferedReader().readText()).takeIf { it.optBoolean("valid") }?.str("user_name")
            }.getOrNull()
        }
        if (name == null) { problem = "ListenBrainz did not accept that token."; return false }
        user = name; problem = null
        Encore.prefs.edit().putString("listenToken", key).putString("listenUser", name).apply()
        turn(true)
        return true
    }

    fun turn(to: Boolean) { on = to; Encore.prefs.edit().putBoolean("scrobbling", to).apply(); if (to) flush() }
    fun disconnect() { user = null; queue = emptyList(); problem = null; Encore.prefs.edit().remove("listenToken").remove("listenUser").remove("listens").apply(); turn(false) }
}
