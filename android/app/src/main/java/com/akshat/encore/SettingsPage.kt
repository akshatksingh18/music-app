package com.akshat.encore

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.*
import androidx.compose.material.icons.outlined.DownloadForOffline
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.*
import java.time.*
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import kotlinx.coroutines.*

/** A part of Settings that the search finds by its own words, and by the words of its controls. */
private class Topic(val words: String, val controls: List<Pair<String, @Composable () -> Unit>> = emptyList(), val show: @Composable (@Composable () -> Unit) -> Unit) {
    fun found(query: String) = controls.filter { matches(query, words + " " + it.first) }
    fun matches(query: String) = if (controls.isEmpty()) matches(query, words) else found(query).isNotEmpty()

    companion object {
        private fun split(text: String) = text.lowercase().split(Regex("[^\\p{L}\\p{N}]+")).filter { it.isNotEmpty() }
        fun matches(query: String, words: String): Boolean { val all = split(words); return split(query).all { word -> all.any { it.startsWith(word) } } }
    }
}

private class Group(val title: String, val icon: ImageVector, val hint: String, val topics: List<Topic>)

private fun sizeName(mb: Int) = if (mb < 1000) "$mb MB" else "${mb / 1000} GB"

private val playback = Topic("playback", listOf(
    "remove ads" to { KeptSwitch("Remove ads", "", "adRemoval", true) { Page.remake() } },
    "keep playing when locked background battery" to {
        val context = LocalContext.current
        OpenRow("Keep playing when locked", "In this phone's app settings, set Battery to Unrestricted, so Android does not stop the music") { runCatching { context.startActivity(android.content.Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS, android.net.Uri.parse("package:${context.packageName}"))) } }
    },
    "resume when headphones reconnect bluetooth car" to { KeptSwitch("Resume when headphones reconnect", "Also Bluetooth and the car, within 10 minutes of the pause", "resumeOnReconnect", true) },
    "carry on long mixes where you left off" to { KeptSwitch("Carry on long mixes where you left off", "Tracks of 20 minutes or more", "longMixes", true) },
    "resume when the app opens" to { KeptSwitch("Resume when the app opens", "The last song plays by itself, unless something else is playing", "resumeOnOpen", false) },
    "skip non-music parts of videos sponsorblock" to { KeptSwitch("Skip non-music parts of videos", "Intros and talking in music videos, as marked on SponsorBlock", "skipParts", true) },
    "bedtime sleep timer night" to { BedtimeRows() },
)) { rows -> Panel("Playback", "Changing ad removal reloads the page. Skipping asks SponsorBlock with only the first 4 characters of a scrambled form of each song's ID, no account or cookies.") { rows() } }

private val lyrics = Topic("playback lyrics settings time-synced from LRCLIB karaoke") {
    Panel("Lyrics", "Asks lrclib.net for lyrics that follow the song, sending only the song's title, artist, album and length. Off: YouTube Music's own plain lyrics only.") { KeptSwitch("Time-synced lyrics from LRCLIB", "", "syncedLyrics", true) }
}

private val offline = Topic("downloads storage offline mode airplane travel") {
    Panel(note = "Play saved songs only and pause downloads, even with a connection.") { SwitchRow("Offline mode", on = Downloads.offlineMode) { Downloads.changeOffline(it) } }
}

private val storage = Topic("downloads storage", listOf(
    "keep on repeat downloaded" to { KeptSwitch("Keep On repeat downloaded", "Your most played songs of the last 30 days, kept up to date", "smartDownloads", false) { Downloads.follow() } },
    "download using mobile data cellular wi-fi" to { KeptSwitch("Download using mobile data", "", "wifiOnly", true, flip = true) { Downloads.conditions() } },
    "also keep songs played to the end limit for those cache" to {
        var limit by remember { mutableIntStateOf(Encore.prefs.getInt("downloadLimitMb", 2000)) }
        KeptSwitch("Also keep songs played to the end", "", "keepPlayed", false)
        ValueRow("Limit for those", sizeName(limit)) { Ui.choose("Limit for those", listOf(500, 1000, 2000, 5000, 10_000).map { Ui.Choice(sizeName(it), on = it == limit) { limit = it; Encore.prefs.edit().putInt("downloadLimitMb", it).apply(); Downloads.makeRoom() } }) }
    },
    "downloaded files remove all downloads" to {
        ValueRow("Downloaded", "${songs(Downloads.count)} · ${Downloads.size(Downloads.bytes)}")
        if (Downloads.count > 0) PressRow("Remove all downloads", true) { Ui.asking = Ui.Asking("Remove all ${Downloads.count} downloads from this phone?", "", "Remove all") { Downloads.cancelAll(); Downloads.lists.forEach { Downloads.forgetList(it.item.listKey) }; Downloads.remove(Downloads.saved.mapNotNull { it.item.videoId }) } }
    },
)) { rows -> Panel("Downloads & storage", "Without mobile data, downloads wait for Wi-Fi. Downloads stay until you remove them. On repeat downloads new additions automatically. Past the limit, unliked songs go first, least recently played first.") { rows() } }

private val privacy = Topic("privacy private session six hours") {
    Panel(note = "Keep plays out of listening history, stats, mixes and ListenBrainz. Ends six hours after the last song.") { SwitchRow("Private session", on = Extras.privateSession) { Extras.privateSession = it } }
}

private val history = Topic("privacy history", listOf(
    "remember searches" to { KeptSwitch("Remember searches", "", "rememberSearches", true) },
    "export listening history clear plays" to {
        val context = LocalContext.current
        if (Store.history.isNotEmpty()) PressRow("Export listening history") { Share.file(context, "listening-history.csv", "text/csv", Rules.historyCsv(Store.history)) }
        PressRow("Clear listening history", true, Store.history.isNotEmpty()) { askClearHistory() }
    },
)) { rows -> Panel("History") { rows() } }

fun askClearHistory() { Ui.asking = Ui.Asking("Clear all ${Store.history.size} plays" + if (Store.months.isEmpty()) "?" else " and past months?", "Stats, skips, Recently played and the mixes start again from nothing. Likes and playlists stay. A library backup can bring the history back.", "Clear history") { Store.clearHistory() } }

private val account = Topic("account YouTube Music show the page sign in on signed out login") {
    Panel("Account", "Use the spare Google account only. Sign in or out from the page's profile button.") {
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            Words("YouTube Music", 16, modifier = Modifier.weight(1f))
            Words(if (Player.loggedIn) "Signed in" else "Not signed in", 13, FontWeight.Bold, if (Player.loggedIn) Look.accent else Look.dim, modifier = Modifier.background(if (Player.loggedIn) Look.accent.copy(alpha = 0.25f) else Look.raised, CircleShape).padding(horizontal = 10.dp, vertical = 4.dp))
        }
        PressRow(if (Player.loggedIn) "Show the YouTube Music page" else "Sign in on the YouTube Music page") { Ui.page = true }
    }
}

private val diagnostics = Topic("about diagnostics ads removed today that still started tests and log reload the page version troubleshoot") {
    Panel(note = "Ad counts, and the log kept on this phone.") {
        ValueRow("Ads removed today", "${Ads.removed}"); ValueRow("Ads that still started today", "${Ads.played}")
        OpenRow("Tests and log") { Ui.open(Route.More("Log")) }
        PressRow("Reload the page") { Page.reload(); Notice.show("Loading again…") }
        ValueRow("Version", BuildInfo.version)
    }
}

private val groups = listOf(
    Group("Account & sync", Icons.Rounded.AccountCircle, "YouTube Music, ListenBrainz", listOf(
        account, Topic("account sync likes and playlists with the account YouTube Music waiting to send in step apply keep sync now start over") { SyncPanel() },
        Topic("account scrobbling ListenBrainz user token connect disconnect waiting to send listens now") { ScrobblePanel() })),
    Group("Playback & lyrics", Icons.Rounded.PlayCircleOutline, "Headphones, lock screen, lyrics", listOf(playback, lyrics)),
    Group("Downloads & storage", Icons.Outlined.DownloadForOffline, "Wi-Fi, offline mode, storage", listOf(offline, storage)),
    Group("Home & Library", Icons.Rounded.LibraryBooks, "Sections, order, playlists", listOf(
        Topic("home library like songs you add to playlists") { Panel { KeptSwitch("Like songs you add to playlists", "", "autoLike", false) } },
        Topic("home order of sections reorder show all " + homeParts.joinToString(" ")) { ShownPanel("Home", "home", homeParts, "Hidden sections leave Home. New from artists you follow is not loaded while hidden. Your downloads still comes first offline.", true) },
        Topic("library shortcuts show all " + drawerParts.joinToString(" ")) { ShownPanel("Side menu", "menu", drawerParts, "Hide shortcuts in the menu behind the round picture. Listening history, Hidden and Settings always show.") })),
    Group("Privacy & history", Icons.Rounded.Lock, "Private session, searches, exports", listOf(privacy, history)),
    Group("Backup & restore", Icons.Rounded.CloudQueue, "Files and daily copies", listOf(Topic("backup back up now restore from a backup to files last backup automatic folder choose change for daily copies last copy turn off") { BackupPanels() })),
    Group("Wake-up alarm", Icons.Rounded.Alarm, "Schedule and playlist", listOf(Topic("wake-up alarm wakeup time repeat playlist shuffle schedule days set cancel") { AlarmPanel() })),
    Group("About & diagnostics", Icons.Rounded.Info, "Version, tests and log", listOf(diagnostics)),
)

@Composable
private fun Show(topics: List<Topic>, query: String = "") = Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = dockSpace)) {
    for (topic in topics) topic.show { for ((_, control) in if (query.isBlank()) topic.controls else topic.found(query)) control() }
}

/** Settings: its groups, or what a search finds. [at] names a group, or what to search for after "find:". */
@Composable
fun SettingsPage(at: String = "") {
    groups.firstOrNull { it.title == at }?.let { group -> Titled(group.title) { Show(group.topics) }; return }
    var find by rememberSaveable { mutableStateOf(at.removePrefix("find:")) }
    Titled("Settings") {
        FindField("Search settings", find) { find = it }
        if (find.isNotBlank()) {
            val found = groups.flatMap { it.topics }.filter { it.matches(find) }
            if (found.isEmpty()) Nothing(Icons.Rounded.Search, "No results for “${find.trim()}”", "Check the spelling or try a new search.") else Show(found, find)
            return@Titled
        }
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = dockSpace)) {
            Row(Modifier.padding(vertical = 12.dp), Arrangement.spacedBy(8.dp)) {
                QuickSwitch("Offline mode", Icons.Outlined.DownloadForOffline, Downloads.offlineMode, Modifier.weight(1f)) { Downloads.changeOffline(!Downloads.offlineMode) }
                QuickSwitch("Private session", Icons.Rounded.Lock, Extras.privateSession, Modifier.weight(1f)) { Extras.privateSession = !Extras.privateSession }
            }
            for (group in groups) Row(Modifier.fillMaxWidth().tap { Ui.open(Route.More("Settings", group.title)) }.heightIn(min = 60.dp).padding(vertical = 6.dp), Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
                Icon(group.icon, null, Modifier.width(28.dp), Color.White)
                Column(Modifier.weight(1f)) { Words(group.title, 16); Words(group.hint, 13, color = Look.dim) }
                Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = Look.dim)
            }
        }
    }
}

@Composable
private fun QuickSwitch(title: String, icon: ImageVector, on: Boolean, modifier: Modifier, turn: () -> Unit) = Row(
    modifier.height(56.dp).clip(RoundedCornerShape(6.dp)).background(if (on) Look.accent else Look.surface).toggleable(on, role = Role.Switch) { turn() }.padding(horizontal = 12.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically,
) {
    Icon(icon, null, Modifier.size(20.dp), if (on) Color.Black else Look.accent)
    Column { Words(title, 13, FontWeight.Bold, if (on) Color.Black else Color.White); Words(if (on) "On" else "Off", 12, color = (if (on) Color.Black else Color.White).copy(alpha = 0.7f)) }
}

/** What the page reported, and the switch for its scripts. */
@Composable
fun LogPage() = Titled("Tests and log") {
    Scrolled {
        item { Panel(note = PageScripts.summary) { KeptSwitch("Keep page scripts up to date", "", "updatePageScripts", true) { if (!it) PageScripts.forget() } } }
        item { Header("Log") }
        if (Page.log.isEmpty()) item { Empty("Nothing reported yet.") }
        items(Page.log.toList().asReversed()) { Words(it, 12, color = Look.dim, lines = 6, modifier = Modifier.padding(vertical = 3.dp)) }
    }
}
