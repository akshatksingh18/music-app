@file:OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)

package com.akshat.encore

import androidx.activity.compose.BackHandler
import androidx.compose.animation.*
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.*
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.*
import androidx.compose.ui.focus.*
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.*
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.*
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import kotlinx.coroutines.*

import android.net.Uri
import android.provider.DocumentsContract

/** A daily copy of the library in a folder picked once, made when the app goes to the background. */
object AutoBackup {
    var folder by mutableStateOf(Encore.prefs.getString("backupFolder", null)); private set
    var last by mutableStateOf(Encore.prefs.getString("backupDay", null)); private set
    fun choose() = Files.folder { uri ->
        runCatching { Encore.app.contentResolver.takePersistableUriPermission(uri, android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION or android.content.Intent.FLAG_GRANT_WRITE_URI_PERMISSION) }
        folder = uri.toString(); last = null
        Encore.prefs.edit().putString("backupFolder", folder).remove("backupDay").remove("backupFile").apply()
        run()
    }
    fun stop() { folder = null; Encore.prefs.edit().remove("backupFolder").remove("backupFile").apply() }
    fun run() {
        val to = folder?.let(Uri::parse) ?: return
        val today = LocalDate.now().toString()
        if (last == today) return
        Encore.scope.launch {
            val text = Store.backup()
            val kept = Encore.prefs.getString("backupFile", null)?.let(Uri::parse)
            var done = kept != null && Files.write(kept, text)
            if (!done) {
                val made = withContext(Dispatchers.IO) { runCatching { DocumentsContract.createDocument(Encore.app.contentResolver, DocumentsContract.buildDocumentUriUsingTree(to, DocumentsContract.getTreeDocumentId(to)), "application/json", "Encore library backup.json") }.getOrNull() }
                done = made != null && Files.write(made, text)
                if (done) Encore.prefs.edit().putString("backupFile", made.toString()).apply()
            }
            if (done) { last = today; Encore.prefs.edit().putString("backupDay", today).apply() } else Notice.show("The automatic backup was not saved. Pick its folder again in Settings.")
        }
    }
}

/** One row of Settings: a switch when it has a key, else something to open. */
private class Setting(val group: String, val title: String, val detail: String, val key: String? = null, val start: Boolean = true, val on: Boolean? = null, val value: String? = null, val run: (Boolean) -> Unit = {})

private val groups = listOf(
    "Playback & lyrics" to Icons.Rounded.PlayCircleOutline, "Downloads & storage" to Icons.Rounded.Download, "Home & Library" to Icons.Rounded.Home, "Privacy & history" to Icons.Rounded.Lock,
    "Backup & restore" to Icons.Rounded.SaveAlt, "Account & sync" to Icons.Rounded.Sync, "Wake-up alarm" to Icons.Rounded.Alarm, "About & diagnostics" to Icons.Rounded.Info,
)

private fun settings(context: android.content.Context, changed: () -> Unit): List<Setting> {
    val prefs = Encore.prefs
    val playing = "Playback & lyrics"; val saving = "Downloads & storage"; val home = "Home & Library"; val privacy = "Privacy & history"; val backup = "Backup & restore"; val account = "Account & sync"; val about = "About & diagnostics"
    val minutes = prefs.getInt("nightMinutes", 0)
    fun hour(at: Int) = java.time.LocalTime.of(at, 0).format(DateTimeFormatter.ofPattern("h a"))
    fun hours(title: String, key: String) = Ui.choose(title, (0..23).map { Ui.Choice(hour(it)) { prefs.edit().putInt(key, it).apply(); changed() } })
    val limit = prefs.getInt("downloadLimitMb", 2000)
    return listOfNotNull(
        Setting(playing, "Keep playing when locked", "Opens this phone's app settings: under Battery choose Unrestricted, so Android does not stop the music") { runCatching { context.startActivity(android.content.Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}"))) } },
        Setting(playing, "Resume when headphones reconnect", "Also Bluetooth and the car, within 10 minutes of the pause", "resumeOnReconnect"),
        Setting(playing, "Carry on long mixes", "Tracks of 20 minutes or more start where you left them", "longMixes"),
        Setting(playing, "Resume when the app opens", "The last song carries on by itself", "resumeOnOpen", false),
        Setting(playing, "Skip non-music parts of videos", "Asks SponsorBlock with four characters of a code, never the song", "skipParts"),
        Setting(playing, "Sleep timer at night", "Starts by itself for songs played in the night hours", value = if (minutes == 0) "Off" else "$minutes min") { Ui.choose("Sleep timer at night", listOf(0, 15, 30, 45, 60, 90).map { Ui.Choice(if (it == 0) "Off" else "$it minutes", on = it == minutes) { prefs.edit().putInt("nightMinutes", it).apply(); changed() } }) },
        Setting(playing, "Night starts", "", value = hour(prefs.getInt("nightFrom", 22))) { hours("Night starts", "nightFrom") }.takeIf { minutes > 0 },
        Setting(playing, "Night ends", "", value = hour(prefs.getInt("nightTo", 6))) { hours("Night ends", "nightTo") }.takeIf { minutes > 0 },
        Setting(playing, "Time-synced lyrics", "Asks LRCLIB, a free lyrics site, with the song's title, artist, album and length", "syncedLyrics"),
        Setting(saving, "Your downloads", "${songs(Downloads.count)}, ${Downloads.size(Downloads.bytes)}; ${Downloads.size(Downloads.space)} free") { Ui.open(Route.More("Downloads")) },
        Setting(saving, "Download on Wi-Fi only", "Off, downloads may use mobile data", "wifiOnly") { Downloads.conditions() },
        Setting(saving, "Smart downloads", "Keeps the songs of your On repeat mix on this phone", "smartDownloads", false) { Downloads.follow() },
        Setting(saving, "Keep songs played to the end", "They download after you have heard them", "keepPlayed", false),
        Setting(saving, "Storage limit", "Past it, songs not liked and played longest ago go first", value = if (limit == 0) "None" else if (limit < 1000) "$limit MB" else "${limit / 1000} GB") { Ui.choose("Storage limit", listOf(500, 1000, 2000, 5000, 10_000, 0).map { Ui.Choice(if (it == 0) "No limit" else if (it < 1000) "$it MB" else "${it / 1000} GB", on = it == limit) { prefs.edit().putInt("downloadLimitMb", it).apply(); Downloads.makeRoom(); changed() } }) },
        Downloads.stale().let { old -> Setting(saving, "Remove unplayed downloads", "${songs(old.size)} not played in 90 days") { if (old.isEmpty()) Notice.show("Every download was played lately") else Ui.asking = Ui.Asking("Remove ${songs(old.size)}?", "Downloads not played in 90 days leave this phone. They stay in your library.", "Remove") { Downloads.remove(old); changed() } } },
        Setting(saving, "Remove all downloads", "The songs stay in your library") { if (Downloads.count == 0) Notice.show("Nothing is downloaded") else Ui.asking = Ui.Asking("Remove all downloads?", "${songs(Downloads.count)} leave this phone. They stay in your library.", "Remove") { Downloads.lists.forEach { Downloads.forgetList(it.item.listKey) }; Downloads.remove(Downloads.saved.mapNotNull { it.item.videoId }); changed() } },
        Setting(home, "Home's sections", "Hide or reorder them") { Ui.open(Route.More("Edit Home")) },
        Setting(home, "Side menu", "Hide what you do not use") { Ui.open(Route.More("Edit menu")) },
        Setting(home, "Like songs you add to playlists", "They join Liked songs too", "autoLike", false),
        Setting(privacy, "Private session", "Songs and searches stay out of history, stats and mixes; ends after six hours", on = Extras.privateSession) { Extras.privateSession = it; changed() },
        Setting(privacy, "Remember searches", "Keeps your last ones on this phone", "rememberSearches"),
        Setting(privacy, "Clear recent searches", "") { Store.clearSearches(); Notice.show("Recent searches cleared") },
        Setting(privacy, "Hidden and private songs", "See and undo them") { Ui.open(Route.Hidden) },
        Setting(privacy, "Export listening history", "Every play of the last 90 days as a CSV file") { Files.save("Encore history.csv", "text/csv", "History saved") { Rules.historyCsv(Store.history) } },
        Setting(privacy, "Clear listening history", "Stats and mixes start again") { Ui.asking = Ui.Asking("Clear listening history?", "Your ${Store.history.size} plays, months, stats and mixes go. This cannot be undone.", "Clear") { Store.clearHistory() } },
        Setting(backup, "Save a backup", "Likes, playlists and history in one file") { Files.save("Encore library.json", "application/json", "Backup saved") { Store.backup() } },
        Setting(backup, "Restore a backup", "Adds what is missing; nothing here is lost") { Files.open(arrayOf("application/json", "text/*", "application/octet-stream")) { uri -> Encore.scope.launch { Notice.show(runCatching { Store.restore(Files.read(uri) ?: "") }.getOrElse { it.message ?: "That file did not open." }) } } },
        Setting(backup, "Automatic backup", if (AutoBackup.folder == null) "A daily copy in a folder you choose" else "Last saved: ${AutoBackup.last ?: "not yet"}", on = AutoBackup.folder != null) { if (it) AutoBackup.choose() else AutoBackup.stop() },
        Setting(backup, "Import from Spotify, CSV or M3U", "Playlists, likes and listening history") { Ui.open(Route.More("Import")) },
        Setting(account, if (Player.loggedIn) "Signed in to YouTube Music" else "Sign in to YouTube Music", if (Player.loggedIn) "Opens its page, where you can switch or sign out" else "Use the spare account, never the main one") { Ui.page = true },
        Setting(account, "Account sync", "Likes, playlists and saved lists are written to the signed-in account, and its new likes join yours", on = AccountSync.on) { AccountSync.turn(it) },
        Setting(account, if (AccountSync.held != null) "Removals wait for you" else "Sync now", listOfNotNull(AccountSync.held, AccountSync.problem, AccountSync.status, AccountSync.pending.takeIf { it > 0 }?.let { "$it to go" }).joinToString(" • ")) {
            if (AccountSync.held == null) AccountSync.now() else Ui.choose(AccountSync.held!!, listOf(Ui.Choice("Remove them on the account", Icons.Rounded.Delete) { AccountSync.allowRemovals() }, Ui.Choice("Keep them on the account", Icons.Rounded.Check) { AccountSync.keepAccount() }))
        }.takeIf { AccountSync.on },
        Setting(account, "Start sync over", "For another account: its likes are read again and playlists made again") { Ui.asking = Ui.Asking("Start sync over?", "Playlists are made again on the account, so it may show copies.", "Start over") { AccountSync.forget() } }.takeIf { AccountSync.on },
        if (Scrobbler.user == null) Setting(account, "Connect ListenBrainz", Scrobbler.problem ?: "Sends finished songs to your ListenBrainz page; paste the user token from its settings") { Ui.naming = Ui.Naming("ListenBrainz user token", "", "Token") { token -> Encore.scope.launch { Notice.show(if (Scrobbler.connect(token)) "Connected" else Scrobbler.problem ?: "Not connected") } } }
        else Setting(account, "Send songs to ListenBrainz", "As ${Scrobbler.user}" + (Scrobbler.problem?.let { " • $it" } ?: "") + if (Scrobbler.waiting > 0) " • ${Scrobbler.waiting} waiting" else "", on = Scrobbler.on) { Scrobbler.turn(it) },
        Setting(account, "Disconnect ListenBrainz", "Forgets the token and what waits") { Scrobbler.disconnect() }.takeIf { Scrobbler.user != null },
        Setting("Wake-up alarm", "Wake-up alarm", "Plays a playlist at a time you choose") { Ui.open(Route.More("Wake-up alarm")) },
        Setting(about, "Remove ads", "Off only to compare", "adRemoval") { Page.remake() },
        Setting(about, "Ads removed", "Skipped or stopped since the app opened", value = "${Player.adsRemoved}"),
        Setting(about, "Keep page scripts up to date", PageScripts.summary, "updatePageScripts") { if (!it) PageScripts.forget() },
        Setting(about, "Reload YouTube Music", "When songs or pages stop loading") { Page.reload(); Notice.show("Loading again…") },
        Setting(about, "Log", "What the page reported; stays on this phone") { Ui.open(Route.More("Log")) },
        Setting(about, "Version", "Encore for Android", value = BuildInfo.version),
    )
}

@Composable
private fun SettingRow(one: Setting) {
    var kept by remember(one.key) { mutableStateOf(one.key?.let { Encore.prefs.getBoolean(it, one.start) }) }
    val on = if (one.key != null) kept else one.on
    fun turn() { if (one.key != null) { kept = kept != true; Encore.prefs.edit().putBoolean(one.key, kept == true).apply(); one.run(kept == true) } else one.run(on != true) }
    Row(Modifier.fillMaxWidth().tap { turn() }.padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f).padding(end = 12.dp)) { Words(one.title, 16, lines = 2); if (one.detail.isNotEmpty()) Words(one.detail, 13, color = Look.dim, lines = 4) }
        one.value?.let { Words(it, 14, color = Look.dim) }
        if (on != null) Switch(on, { turn() }, colors = SwitchDefaults.colors(checkedTrackColor = Look.accent, checkedThumbColor = Color.Black))
    }
}

@Composable
fun SettingsPage(group: String = "") {
    val context = LocalContext.current
    var turn by remember { mutableIntStateOf(0) }
    var find by rememberSaveable { mutableStateOf("") }
    val all = turn.let { settings(context) { turn++ } }
    Titled(group.ifEmpty { "Settings" }) {
        if (group.isEmpty()) FindField("Search settings", find) { find = it }
        Scrolled {
            if (group.isNotEmpty()) items(all.filter { it.group == group }) { SettingRow(it) }
            else if (find.isNotBlank()) {
                val found = all.filter { Item(Kind.unknown, it.title, artist = it.detail, album = it.group).matches(find) }
                if (found.isEmpty()) item { Empty("No setting matches.") }
                items(found) { SettingRow(it) }
            } else {
                item { SettingRow(Setting("", "Offline mode", "Plays only what is downloaded", on = Downloads.offlineMode) { Downloads.changeOffline(it) }) }
                item { SettingRow(all.first { it.title == "Private session" }) }
                item { Line() }
                items(groups) { (name, icon) ->
                    Row(Modifier.fillMaxWidth().tap { Ui.open(if (name == "Wake-up alarm") Route.More(name) else Route.More("Settings", name)) }.heightIn(min = 54.dp), verticalAlignment = Alignment.CenterVertically) {
                        Icon(icon, null, tint = Color.White); Words(name, 16, modifier = Modifier.weight(1f).padding(start = 16.dp)); Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = Look.dim)
                    }
                }
            }
        }
    }
}
