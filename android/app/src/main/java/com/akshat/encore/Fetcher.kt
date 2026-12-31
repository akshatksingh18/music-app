package com.akshat.encore

import android.annotation.SuppressLint
import android.content.Context
import android.media.MediaMetadataRetriever
import android.os.SystemClock
import android.util.Base64
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.io.File
import java.io.FileOutputStream
import kotlin.math.abs
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import org.json.JSONObject

/**
 * The second hidden page, which brings songs to the phone with the iPhone app's own page scripts:
 * it plays a song muted while they fetch its whole file; without one, the copy of what it played counts.
 */
@SuppressLint("StaticFieldLeak")
object Fetcher {
    private class Take(val id: String, val mime: String, val whole: Boolean, val file: File) { var next = 0; var broken = false; val out = FileOutputStream(file) }

    var web by mutableStateOf<PlayingWebView?>(null); private set
    private var ready = false
    private var song: Item? = null
    private val takes = HashMap<Int, Take>()
    private var fetching = false
    private var length = 0.0
    private var playing = false
    private var furthest = 0.0
    private var startedAt = 0L
    private var movedAt = 0L
    private var watch: Job? = null

    fun fetch(item: Item) {
        song = item; fetching = false; length = 0.0; furthest = 0.0; playing = false
        startedAt = SystemClock.elapsedRealtime(); movedAt = startedAt
        val page = web ?: Page.downloadPage(::receive).also { web = it } ?: return Downloads.lost("no page")
        if (ready) page.evaluateJavascript("window.__musicApp.stopDownload = false; window.__musicApp.wholeFile = true; Boolean(window.__musicApp.play({ videoId: '${item.videoId}' }))", null)
        else page.loadUrl("${Page.ORIGIN}/watch?v=${item.videoId}")
        watch?.cancel()
        watch = Encore.scope.launch {
            while (isActive) {
                delay(5000)
                if (SystemClock.elapsedRealtime() - movedAt > 45_000) { give("it stopped moving"); break }
                if (!playing) page.evaluateJavascript("window.__musicApp && window.__musicApp.command && window.__musicApp.command('play'); void 0", null)
            }
        }
    }

    fun stop() {
        watch?.cancel(); song = null; ready = false; drop()
        web?.evaluateJavascript("if (window.__musicApp) { window.__musicApp.stopDownload = true; window.__musicApp.command && window.__musicApp.command('pause'); } void 0", null)
    }

    /** Nothing left to download: the page goes, with what it holds in memory. */
    fun rest() { if (web != null) { stop(); (web?.parent as? android.view.ViewGroup)?.removeView(web); web?.destroy(); web = null } }

    private fun drop(keep: Int? = null) { for ((id, take) in takes.toMap()) if (id != keep) { runCatching { take.out.close() }; take.file.delete(); takes.remove(id) } }

    private fun give(why: String) { stop(); Downloads.lost(why) }

    private fun receive(message: JSONObject) {
        val wanted = song?.videoId
        when (message.str("type")) {
            "page" -> { ready = message.optBoolean("ready"); if (!ready && song != null && message.has("problem")) give(message.str("problem") ?: "") }
            "state" -> {
                playing = message.optBoolean("playing")
                if (message.optBoolean("adShowing")) { movedAt = SystemClock.elapsedRealtime(); return }
                if (wanted == null || message.str("url")?.contains("v=$wanted") != true) return
                length = message.optDouble("duration", 0.0).takeIf { it > 0 } ?: length
                val at = message.optDouble("position", 0.0)
                if (at > furthest + 0.5) { furthest = at; movedAt = SystemClock.elapsedRealtime() }
                if (!fetching && length > 0) Downloads.progress = (at / length).coerceIn(0.0, 1.0)
            }
            "event" -> if (message.str("name") == "downloadGaveUp" && !fetching && SystemClock.elapsedRealtime() - startedAt > 5000 && message.obj("detail")?.str("videoId") == wanted) give("YouTube's player gave the song up")
            "log" -> android.util.Log.i("Encore", "Download page: ${message.str("text")}")
            "offline" -> if (wanted != null && message.str("videoId") == wanted) piece(message, wanted)
        }
    }

    private fun piece(message: JSONObject, id: String) {
        val number = message.optInt("take")
        when (message.str("kind")) {
            "chunk" -> {
                val index = message.optInt("index")
                val take = takes.getOrPut(number) { Take(id, message.str("mime") ?: "", number >= 1_000_000, Downloads.temporary("part-$number")) }
                if (index != take.next || index == 0 && message.str("box") !in listOf("ebml", "ftyp")) take.broken = true
                take.next = index + 1
                runCatching { take.out.write(Base64.decode(message.str("data") ?: "", Base64.DEFAULT)) }.onFailure { take.broken = true }
                movedAt = SystemClock.elapsedRealtime()
            }
            "seeked" -> if (message.optDouble("position", 0.0) > 1) for (take in takes.values) if (!take.whole) take.broken = true
            "wholeFileStart" -> { fetching = true; Downloads.progress = 0.0; movedAt = SystemClock.elapsedRealtime() }
            "wholeFileProgress" -> { Downloads.progress = maxOf(Downloads.progress, message.optDouble("fraction", 0.0)); movedAt = SystemClock.elapsedRealtime() }
            "wholeFileFailed" -> { fetching = false; android.util.Log.i("Encore", "Whole file not used: ${message.str("reason")}"); takes.remove(number)?.let { runCatching { it.out.close() }; it.file.delete() } }
            "wholeFileDone" -> takes[number]?.let { check(number, it, message.optDouble("duration", length), message.optLong("bytes")) }
            "ended" -> if (!fetching) takes.entries.lastOrNull { !it.value.whole }?.let { check(it.key, it.value, length, 0) }
        }
    }

    /** The file must open on this phone and be as long as the song. */
    private fun check(number: Int, take: Take, expected: Double, bytes: Long) {
        runCatching { take.out.close() }
        val seconds = if (take.broken || bytes > 0 && take.file.length() != bytes) 0.0 else runCatching {
            val file = MediaMetadataRetriever()
            try { file.setDataSource(take.file.path); file.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)!!.toDouble() / 1000 } finally { file.release() }
        }.getOrDefault(0.0)
        if (seconds > 0 && (expected <= 0 || abs(seconds - expected) <= 3)) {
            takes.remove(number); drop(); watch?.cancel(); song = null
            web?.evaluateJavascript("window.__musicApp.stopDownload = 'ended'; window.__musicApp.command('pause'); void 0", null)
            Downloads.done(take.id, take.file, if (take.mime.contains("webm")) "webm" else "m4a")
        } else if (take.whole) { fetching = false; takes.remove(number); take.file.delete() } // The song plays through instead.
        else give("the copy is ${seconds.toInt()} of ${expected.toInt()} s")
    }

    private inline fun <T> MediaMetadataRetriever.use(work: (MediaMetadataRetriever) -> T): T = try { work(this) } finally { release() }
}

/** Plays songs kept on the phone. */
object SavedPlayer {
    private var player: android.media.MediaPlayer? = null
    private var id: String? = null
    private var ready = false
    private var tick: Job? = null
    private var held = false
    /** Whether it should play: MediaPlayer's own answer is already no in the moment before it says a song ended. */
    private var wanted = false
    val active: Boolean get() = id != null
    private val audio get() = Encore.app.getSystemService(android.media.AudioManager::class.java)
    private val sound = android.media.AudioAttributes.Builder().setUsage(android.media.AudioAttributes.USAGE_MEDIA).setContentType(android.media.AudioAttributes.CONTENT_TYPE_MUSIC).build()
    private val focus by lazy {
        android.media.AudioFocusRequest.Builder(android.media.AudioManager.AUDIOFOCUS_GAIN).setAudioAttributes(sound).setOnAudioFocusChangeListener { change ->
            when (change) {
                android.media.AudioManager.AUDIOFOCUS_LOSS -> { held = false; pause() }
                android.media.AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> if (player?.isPlaying == true) { held = true; pause() }
                android.media.AudioManager.AUDIOFOCUS_GAIN -> if (held) { held = false; play() }
            }
        }.build()
    }

    fun start(song: String, file: File) {
        stop()
        id = song; wanted = true
        player = android.media.MediaPlayer().apply {
            setAudioAttributes(sound)
            setWakeMode(Encore.app, android.os.PowerManager.PARTIAL_WAKE_LOCK)
            setOnPreparedListener { if (it === player) { ready = true; if (wanted) play() else report() } }
            setOnCompletionListener { if (it === player) Player.savedEnded() }
            setOnErrorListener { _, what, extra -> android.util.Log.i("Encore", "Saved song: $what $extra"); Notice.show("This download does not play. Remove it and download it again."); Player.savedFailed(); true }
        }
        runCatching { player!!.setDataSource(file.path); player!!.prepareAsync() }.onFailure { Player.savedFailed() }
        tick = Encore.scope.launch { while (isActive) { delay(1000); if (wanted) report() } }
    }

    fun report() { if (ready) player?.let { one -> Player.savedReport(id ?: return, one.currentPosition / 1000.0, one.duration / 1000.0, wanted) } }
    fun play() {
        wanted = true
        if (!ready) return
        if (audio.requestAudioFocus(focus) == android.media.AudioManager.AUDIOFOCUS_REQUEST_GRANTED) { player?.start(); speed(Player.speed) } else wanted = false
        report()
    }
    fun pause() { wanted = false; if (ready) runCatching { player?.pause() }; report() }
    fun seek(to: Double) { if (ready) player?.seekTo((to * 1000).toLong(), android.media.MediaPlayer.SEEK_CLOSEST) }

    /** Setting a speed starts a paused player, so it waits for the song to play. */
    fun speed(value: Float) {
        val one = player?.takeIf { ready && it.isPlaying } ?: return
        runCatching { one.playbackParams = android.media.PlaybackParams().setSpeed(value).setPitch(if (Encore.prefs.getBoolean("pitchFollows", false)) value else 1f) }
    }

    fun stop() { tick?.cancel(); id = null; ready = false; held = false; wanted = false; player?.release(); player = null }
}
