package com.akshat.encore

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.media.Ringtone
import android.media.RingtoneManager
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.widget.RemoteViews
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Encore outside its own screens: the Quick Settings tile, the widget, the icon's shortcuts. */
object PhoneControls {
    private var shown = ""

    fun start() { Alarm.set() }

    /** The tile and the widget follow the song. */
    fun refresh() {
        val key = "${Player.now?.id}|${Player.playing}"
        if (key == shown) return
        shown = key
        TileService.requestListeningState(Encore.app, ComponentName(Encore.app, PlayTile::class.java))
        Encore.scope.launch { PlayWidget.draw(Encore.app) }
    }

    fun act(action: String, intent: Intent) {
        when (action.removePrefix("com.akshat.encore.")) {
            "SEARCH" -> { Ui.player = false; Ui.tab = Tab.Search; Ui.path.clear(); Ui.retaps[Tab.Search] = (Ui.retaps[Tab.Search] ?: 0) + 1 }
            "RESUME" -> Player.resume()
            "SHUFFLE" -> Player.shuffle(Store.liked, "Liked songs", Store.likedList)
            "MIX" -> Mixes.all(Store.history, Store.liked).firstOrNull()?.let { mix -> if (mix.radio != null) Player.play(mix.radio, mix.title) else Player.shuffle(mix.items, mix.title) } ?: Notice.show("Play some music first: mixes come from it")
            "PLAYER" -> if (Player.now != null) Ui.player = true
        }
    }
}

class PlayTile : TileService() {
    override fun onStartListening() {
        val tile = qsTile ?: return
        tile.state = if (Player.playing) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        tile.label = Player.now?.title ?: "Encore"
        tile.updateTile()
    }
    override fun onClick() { Page.attachIfNeeded(); Player.toggle(); onStartListening() }
}

class PlayWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) { Encore.scope.launch { draw(context) } }

    companion object {
        suspend fun draw(context: Context) {
            val manager = AppWidgetManager.getInstance(context); val me = ComponentName(context, PlayWidget::class.java)
            if (manager.getAppWidgetIds(me).isEmpty()) return
            val song = Player.now
            val views = RemoteViews(context.packageName, R.layout.widget)
            views.setTextViewText(R.id.title, song?.title ?: "Encore"); views.setTextViewText(R.id.artist, song?.artist ?: "Pick something to play")
            views.setImageViewResource(R.id.play, if (Player.playing) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play)
            val cover = song?.artwork(200)?.let { Pictures.load(it, 200) }
            if (cover != null) views.setImageViewBitmap(R.id.cover, cover) else views.setImageViewResource(R.id.cover, R.drawable.note_icon)
            for ((id, name) in listOf(R.id.previous to "previous", R.id.play to "toggle", R.id.next to "next"))
                views.setOnClickPendingIntent(id, PendingIntent.getForegroundService(context, name.hashCode(), Intent(context, PlaybackService::class.java).setAction(name), PendingIntent.FLAG_IMMUTABLE))
            views.setOnClickPendingIntent(R.id.root, PendingIntent.getActivity(context, 9, Intent(context, MainActivity::class.java).setAction("com.akshat.encore.PLAYER"), PendingIntent.FLAG_IMMUTABLE))
            manager.updateAppWidget(me, views)
        }
    }
}

/** The wake-up alarm: a list from the phone at a time, on chosen days; the phone's alarm sound when music does not start. */
object Alarm {
    var on by mutableStateOf(Encore.prefs.getBoolean("alarmOn", false)); private set
    var time by mutableStateOf(LocalTime.ofSecondOfDay(Encore.prefs.getInt("alarmAt", 7 * 3600).toLong())); private set
    /** 1 for Monday to 7; none means once. */
    var days by mutableStateOf(Encore.prefs.getStringSet("alarmDays", emptySet())!!.map { it.toInt() }.toSet()); private set
    var list by mutableStateOf(Encore.prefs.getString("alarmList", "")!!); private set
    var shuffle by mutableStateOf(Encore.prefs.getBoolean("alarmShuffle", false)); private set
    private var ringing by mutableStateOf<Ringtone?>(null)

    fun change(on: Boolean = this.on, time: LocalTime = this.time, days: Set<Int> = this.days, list: String = this.list, shuffle: Boolean = this.shuffle) {
        this.shuffle = shuffle; this.on = on; this.time = time; this.days = days; this.list = list
        Encore.prefs.edit().putBoolean("alarmOn", on).putInt("alarmAt", time.toSecondOfDay()).putStringSet("alarmDays", days.map { "$it" }.toSet()).putString("alarmList", list).putBoolean("alarmShuffle", shuffle).apply()
        set()
    }

    fun next(from: LocalDateTime = LocalDateTime.now()): LocalDateTime = (0L..7L).map { from.toLocalDate().plusDays(it).atTime(time) }.first { it > from && (days.isEmpty() || it.dayOfWeek.value in days) }

    fun set() {
        val alarms = Encore.app.getSystemService(AlarmManager::class.java)
        val fire = PendingIntent.getBroadcast(Encore.app, 1, Intent(Encore.app, AlarmReceiver::class.java).setAction("alarm"), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        alarms.cancel(fire)
        if (!on) return
        val show = PendingIntent.getActivity(Encore.app, 2, Intent(Encore.app, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        runCatching { alarms.setAlarmClock(AlarmManager.AlarmClockInfo(next().atZone(ZoneId.systemDefault()).toInstant().toEpochMilli(), show), fire) }.onFailure { Notice.show("Android did not allow the alarm") }
    }

    fun ring() {
        if (days.isEmpty()) change(on = false) else set()
        val songs = Mine.songs(list) ?: Store.liked
        // Songs on the phone need no connection at that hour.
        val here = songs.filter { Downloads.contains(it.videoId) }.ifEmpty { songs }
        PlaybackService.start(); Page.attachIfNeeded()
        Encore.scope.launch {
            if (here.isNotEmpty()) { if (Downloads.contains(here.first().videoId)) delay(200) else kotlinx.coroutines.withTimeoutOrNull(20_000) { while (!Page.ready) delay(300) }; if (shuffle) Player.shuffle(here, "Wake-up alarm", Mine.item(list)) else Player.play(here, 0, "Wake-up alarm", Mine.item(list)) }
            val from = Player.position
            delay(25_000)
            if (!Player.playing || Player.position <= from) {
                ringing = RingtoneManager.getRingtone(Encore.app, RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM))?.apply { audioAttributes = android.media.AudioAttributes.Builder().setUsage(android.media.AudioAttributes.USAGE_ALARM).build(); play() }
                delay(300_000); quiet()
            }
        }
    }

    fun quiet() { ringing?.stop(); ringing = null }
    val rings: Boolean get() = ringing != null
}

class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) { if (intent.action == "alarm") Alarm.ring() else Alarm.set() }
}
