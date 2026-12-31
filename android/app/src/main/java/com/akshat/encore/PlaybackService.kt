package com.akshat.encore

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.media.AudioManager
import android.media.MediaMetadata
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/** Keeps the music going with the app away, and gives the lock screen, notification and headphones their controls. */
class PlaybackService : Service() {
    private lateinit var session: MediaSession
    private var wake: PowerManager.WakeLock? = null
    private var wifi: WifiManager.WifiLock? = null
    private var cover: Bitmap? = null
    private var coverOf: String? = null
    private var coverJob: Job? = null
    private var shown = ""
    private val unplugged = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) { if (Player.playing) { Player.pause(); unpluggedAt = System.currentTimeMillis() } }
    }
    /** When headphones went away while playing; back within ten minutes, the music goes on. */
    private var unpluggedAt = 0L
    private val devices = object : android.media.AudioDeviceCallback() {
        override fun onAudioDevicesAdded(added: Array<out android.media.AudioDeviceInfo>) {
            val ears = added.any { it.isSink && it.type in listOf(3, 4, 8, 11, 22, 26, 27) } // Wired, Bluetooth and USB headphones.
            if (!ears || Player.playing || System.currentTimeMillis() - unpluggedAt > 600_000 || !Encore.prefs.getBoolean("resumeOnReconnect", true)) return
            unpluggedAt = 0
            Encore.scope.launch { kotlinx.coroutines.delay(1500); Player.resume() }
        }
    }

    override fun onBind(intent: Intent?) = null

    override fun onCreate() {
        super.onCreate()
        Page.attachIfNeeded()
        val channel = NotificationChannel(CHANNEL, "Playing now", NotificationManager.IMPORTANCE_LOW).apply { setShowBadge(false) }
        getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        session = MediaSession(this, "Encore").apply {
            setCallback(object : MediaSession.Callback() {
                override fun onPlay() = Player.resume()
                override fun onPause() { unpluggedAt = 0; Player.pause() }
                override fun onStop() = Player.pause()
                override fun onSkipToNext() = Player.next()
                override fun onSkipToPrevious() = Player.skipPrevious()
                override fun onSeekTo(position: Long) = Player.seek(position / 1000.0)
                override fun onCustomAction(action: String, extras: Bundle?) { if (action == LIKE) like() }
            })
            setSessionActivity(open())
            isActive = true
        }
        wake = getSystemService(PowerManager::class.java).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "encore:playing").apply { setReferenceCounted(false) }
        @Suppress("DEPRECATION")
        wifi = applicationContext.getSystemService(WifiManager::class.java)
            ?.createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "encore:playing")?.apply { setReferenceCounted(false) }
        registerReceiver(unplugged, IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY))
        getSystemService(AudioManager::class.java).registerAudioDeviceCallback(devices, null)
        Player.listener = { refresh(); PhoneControls.refresh() }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            "toggle" -> Player.toggle()
            "next" -> Player.next()
            "previous" -> Player.skipPrevious()
            LIKE -> like()
        }
        shown = ""
        refresh()
        return START_NOT_STICKY
    }

    private fun like() {
        Player.now?.let { Store.setLiked(it, !Store.isLiked(it.videoId)) }
        refresh()
    }

    private fun refresh() {
        val song = Player.now
        val playing = Player.playing || Player.starting != null
        val liked = Store.isLiked(song?.videoId)
        val url = song?.artwork(600)
        if (url != coverOf) {
            coverOf = url
            cover = null
            coverJob?.cancel()
            coverJob = Encore.scope.launch { cover = url?.let { Pictures.load(it, 600) }; shown = ""; refresh() }
        }
        val actions = PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE or PlaybackState.ACTION_PLAY_PAUSE or PlaybackState.ACTION_SEEK_TO or
            PlaybackState.ACTION_SKIP_TO_NEXT or PlaybackState.ACTION_SKIP_TO_PREVIOUS
        session.setPlaybackState(
            PlaybackState.Builder().setActions(actions)
                .setState(if (playing) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED, (Player.position * 1000).toLong(), if (playing) Player.speed else 0f)
                .addCustomAction(LIKE, if (liked) "Unlike" else "Like", if (liked) R.drawable.liked else R.drawable.like).build(),
        )
        val key = "${song?.id}|${song?.title}|$playing|$liked|${Player.length.toInt()}|${cover != null}"
        if (key == shown) return
        shown = key
        session.setMetadata(
            MediaMetadata.Builder().putString(MediaMetadata.METADATA_KEY_TITLE, song?.title ?: "Encore").putString(MediaMetadata.METADATA_KEY_ARTIST, song?.artist)
                .putString(MediaMetadata.METADATA_KEY_ALBUM, song?.album).putLong(MediaMetadata.METADATA_KEY_DURATION, (Player.length * 1000).toLong())
                .putBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART, cover).build(),
        )
        if (playing) { wake?.acquire(6 * 3600_000L); wifi?.acquire() } else { wake?.release(); wifi?.release() }
        val notification = notification(song, playing)
        // Paused, the notification can be swiped away; the controls stay until then.
        runCatching {
            if (Build.VERSION.SDK_INT >= 29) startForeground(1, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK) else startForeground(1, notification)
            if (!playing) stopForeground(STOP_FOREGROUND_DETACH)
        }
    }

    private fun notification(song: Item?, playing: Boolean): Notification {
        fun action(icon: Int, title: String, name: String) = Notification.Action.Builder(
            android.graphics.drawable.Icon.createWithResource(this, icon), title,
            PendingIntent.getForegroundService(this, name.hashCode(), Intent(this, PlaybackService::class.java).setAction(name), PendingIntent.FLAG_IMMUTABLE),
        ).build()
        return Notification.Builder(this, CHANNEL).setSmallIcon(R.drawable.note_icon).setContentTitle(song?.title ?: "Encore").setContentText(song?.artist)
            .setLargeIcon(cover).setContentIntent(open()).setVisibility(Notification.VISIBILITY_PUBLIC).setOngoing(playing).setShowWhen(false)
            .addAction(action(android.R.drawable.ic_media_previous, "Previous", "previous"))
            .addAction(if (playing) action(android.R.drawable.ic_media_pause, "Pause", "toggle") else action(android.R.drawable.ic_media_play, "Play", "toggle"))
            .addAction(action(android.R.drawable.ic_media_next, "Next", "next"))
            .setStyle(Notification.MediaStyle().setMediaSession(session.sessionToken).setShowActionsInCompactView(0, 1, 2)).build()
    }

    private fun open() = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)

    override fun onTaskRemoved(rootIntent: Intent?) {
        // Swiped away from recents while paused: nothing is left to keep.
        if (!Player.playing) stopSelf()
    }

    override fun onDestroy() {
        Player.listener = null
        unregisterReceiver(unplugged)
        getSystemService(AudioManager::class.java).unregisterAudioDeviceCallback(devices)
        wake?.release()
        wifi?.release()
        session.release()
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL = "playing"
        private const val LIKE = "like"
        fun start() {
            runCatching { Encore.app.startForegroundService(Intent(Encore.app, PlaybackService::class.java)) }
        }
    }
}
