package com.akshat.encore

import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.lifecycle.lifecycleScope
import androidx.compose.animation.*
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Home
import androidx.compose.material.icons.outlined.LibraryMusic
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.zIndex
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

sealed interface Route {
    data class List(val item: Item) : Route
    data class ArtistPage(val item: Item) : Route
    data class Phone(val id: String) : Route
    data class Smart(val id: String) : Route
    data class More(val page: String, val arg: String = "") : Route
    data object Liked : Route
    data object History : Route
    data object Stats : Route
    data object Later : Route
    data object Hidden : Route
    data object Settings : Route
    data object MadeForYou : Route
    data class Browse(val title: String, val id: String, val params: String?, val color: Long = 0) : Route
    data class All(val shelf: Shelf) : Route
}

enum class Tab { Home, Search, Library }

/** Which tab, page, sheet and screen shows. */
object Ui {
    var tab by mutableStateOf(Tab.Home)
    private val paths = Tab.entries.associateWith { mutableStateListOf<Route>() }
    var options by mutableStateOf<Item?>(null)
    var saving by mutableStateOf<List<Item>?>(null)
    var player by mutableStateOf(false)
    var queue by mutableStateOf(false)
    var drawer by mutableStateOf(false)
    var create by mutableStateOf(false)
    var naming by mutableStateOf<Naming?>(null)
    /** YouTube Music's own page in front, to sign in. */
    var page by mutableStateOf(false)
    val retaps = mutableStateMapOf<Tab, Int>()

    var asking by mutableStateOf<Asking?>(null)
    var sleeping by mutableStateOf(false)
    var speeding by mutableStateOf(false)
    var lyrics by mutableStateOf(false)

    data class Asking(val title: String, val text: String, val action: String, val run: () -> Unit)
    data class Naming(val title: String, val start: String, val label: String = "Name", val lines: Int = 1, val done: (String) -> Unit)
    data class Choice(val title: String, val icon: ImageVector? = null, val on: Boolean = false, val run: () -> Unit)

    /** One more sheet, and one more page over everything, for what has no place of its own. */
    var sheet by mutableStateOf<(@Composable ColumnScope.() -> Unit)?>(null)
    var full by mutableStateOf<(@Composable () -> Unit)?>(null)

    fun choose(title: String, choices: List<Choice>) {
        sheet = { SheetTitle(title); for (one in choices) OptionRow(one.title, one.icon, one.on) { sheet = null; one.run() } }
    }

    val path get() = paths.getValue(tab)

    fun select(to: Tab) {
        create = false
        if (tab != to) { tab = to; return }
        path.clear()
        retaps[to] = (retaps[to] ?: 0) + 1
    }

    fun open(route: Route) {
        player = false; queue = false; drawer = false; create = false; sheet = null; full = null; lyrics = false
        if (path.lastOrNull() != route) path.add(route)
    }

    fun openOrPlay(item: Item) {
        when {
            item.browseId == Store.LIKED -> open(Route.Liked)
            item.browseId?.startsWith("phone:smart:") == true -> open(Route.Smart(item.browseId.removePrefix("phone:smart:")))
            item.browseId?.startsWith("phone:") == true -> open(Route.Phone(item.browseId.removePrefix("phone:")))
            item.kind == Kind.artist && item.browseId != null -> open(Route.ArtistPage(item))
            item.kind == Kind.album && item.browseId != null -> open(Route.List(item))
            item.kind == Kind.playlist && item.browseId != null -> open(Route.List(item))
            item.kind == Kind.playlist && item.playlistId?.startsWith("RD") == false -> open(Route.List(item.copy(browseId = "VL${item.playlistId}")))
            else -> Player.play(item)
        }
    }

    /** A song's artist, found by name when YouTube Music gives no link (often with several artists). */
    fun openArtist(song: Item) {
        song.artistId?.let { return open(Route.ArtistPage(Item(Kind.artist, song.artist, browseId = it))) }
        if (song.artist.isEmpty()) return
        Encore.scope.launch {
            val artist = runCatching { Music.search(Rules.mainArtist(song), Filter.Artists) }.getOrNull()?.firstOrNull { it.kind == Kind.artist && it.browseId != null }
            if (artist != null) open(Route.ArtistPage(artist)) else Notice.show("This artist did not load")
        }
    }

    fun openAll(shelf: Shelf) {
        val link = shelf.more
        when {
            link?.isList == true -> open(Route.List(Item(Kind.playlist, shelf.title, browseId = link.browseId)))
            link?.isArtist == true -> open(Route.ArtistPage(Item(Kind.artist, shelf.title, browseId = link.browseId)))
            else -> open(Route.All(shelf))
        }
    }

    fun newPlaylist(with: List<Item> = emptyList()) {
        naming = Naming("New playlist", "") { name ->
            val list = Store.create(name, with)
            if (with.isEmpty()) open(Route.Phone(list.id)) else Notice.show("Added to ${list.name}")
        }
    }
}

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge(SystemBarStyle.dark(0), SystemBarStyle.dark(0))
        Page.attach(this)
        Files.host = this
        come(intent)
        setContent {
            MaterialTheme(darkColorScheme(primary = Look.accent, background = Look.page, surface = Look.sheet, onPrimary = Color.Black)) { Screen() }
        }
    }

    override fun onNewIntent(intent: android.content.Intent) { super.onNewIntent(intent); come(intent) }

    override fun onStart() { super.onStart(); Page.front = true; AccountSync.start(); Scrobbler.flush(); lifecycleScope.launch { PageScripts.look() } }
    override fun onStop() { Page.front = false; AutoBackup.run(); super.onStop() }

    /** Opened from a shortcut, the widget or a shared link. */
    private fun come(intent: android.content.Intent?) {
        PhoneControls.act(intent?.action ?: return, intent)
        setIntent(android.content.Intent(this, MainActivity::class.java))
    }

    override fun onDestroy() {
        if (Files.host === this) Files.host = null
        Page.web?.let { (it.parent as? ViewGroup)?.removeView(it) }
        Page.detach(this)
        super.onDestroy()
    }
}

@Composable
private fun Screen() {
    val activity = androidx.activity.compose.LocalActivity.current
    // Back at the start leaves the app without closing it, so the music goes on.
    BackHandler { activity?.moveTaskToBack(true) }
    Box(Modifier.fillMaxSize().background(Look.page)) {
        // The page stays in the window, under the app's screens, where it keeps playing.
        Page.web?.let { web ->
            Box(Modifier.fillMaxSize().zIndex(if (Ui.page) 5f else 0f).background(Look.page).then(if (Ui.page) Modifier.safeDrawingPadding().padding(top = 48.dp) else Modifier)) {
                key(web) {
                    AndroidView({ context -> FrameLayout(context).apply { (web.parent as? ViewGroup)?.removeView(web); addView(web, FrameLayout.LayoutParams(-1, -1)) } }, Modifier.fillMaxSize()) {
                        // Behind the app's screens a screen reader must not read it.
                        it.importantForAccessibility = if (Ui.page) View.IMPORTANT_FOR_ACCESSIBILITY_AUTO else View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
                    }
                }
            }
        }
        Fetcher.web?.let { web ->
            Box(Modifier.size(320.dp, 568.dp).zIndex(0f)) { key(web) { AndroidView({ context -> FrameLayout(context).apply { (web.parent as? ViewGroup)?.removeView(web); addView(web, FrameLayout.LayoutParams(-1, -1)); importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS } }, Modifier.fillMaxSize()) } }
        }
        Box(Modifier.fillMaxSize().zIndex(1f).background(Look.page)) {
            Pages()
            CreateCard()
            Column(Modifier.align(Alignment.BottomCenter)) { NoticeBar(); Dock() }
            AnimatedVisibility(Ui.player, enter = slideInVertically(tween(280)) { it }, exit = slideOutVertically(tween(240)) { it }) { PlayerScreen() }
            if (Ui.player) Box(Modifier.align(Alignment.TopCenter).statusBarsPadding().padding(top = 52.dp)) { NoticeBar() }
            Drawer()
            Sheets()
        }
        if (Ui.page) PageBar(Modifier.zIndex(6f))
    }
}

@Composable
private fun PageBar(modifier: Modifier) {
    BackHandler { if (Page.canGoBack) Page.web?.goBack() else Ui.page = false }
    Row(modifier.fillMaxWidth().background(Look.page).statusBarsPadding().height(48.dp).padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Words("YouTube Music", 15, FontWeight.Bold, modifier = Modifier.weight(1f).padding(start = 8.dp))
        Words("Done", 15, FontWeight.Bold, Look.accent, modifier = Modifier.tap {
            Ui.page = false
            if (android.net.Uri.parse(Page.web?.url ?: "").host != "music.youtube.com") Page.reload()
        }.padding(12.dp))
    }
}

@Composable
private fun Pages() {
    val holder = rememberSaveableStateHolder()
    val path = Ui.path
    BackHandler(path.isNotEmpty()) { path.removeAt(path.lastIndex) }
    val key = "${Ui.tab}/${path.size}/${path.lastOrNull().hashCode()}"
    AnimatedContent(key to path.lastOrNull(), transitionSpec = { fadeIn(tween(160)) togetherWith fadeOut(tween(90)) }, label = "page") { (at, route) ->
        holder.SaveableStateProvider(at) {
            Box(Modifier.fillMaxSize().background(Look.page)) {
                if (route != null) RoutePage(route) else when (at.substringBefore('/')) {
                    Tab.Home.name -> HomePage()
                    Tab.Search.name -> SearchPage()
                    else -> LibraryPage()
                }
            }
        }
    }
}

/** How much of a page's end the player and tabs cover. */
val dockSpace = 150.dp

@Composable
private fun Dock() {
    Column(
        Modifier.fillMaxWidth().background(Brush.verticalGradient(0f to Color.Transparent, 0.45f to Look.page.copy(alpha = 0.92f), 0.7f to Look.page))
            .padding(top = 18.dp).navigationBarsPadding(),
    ) {
        MiniPlayer()
        Row(Modifier.fillMaxWidth().padding(top = 4.dp)) {
            TabButton("Home", if (Ui.tab == Tab.Home) Icons.Rounded.Home else Icons.Outlined.Home, Ui.tab == Tab.Home, Modifier.weight(1f)) { Ui.select(Tab.Home) }
            TabButton("Search", Icons.Rounded.Search, Ui.tab == Tab.Search, Modifier.weight(1f)) { Ui.select(Tab.Search) }
            TabButton("Your Library", if (Ui.tab == Tab.Library) Icons.Rounded.LibraryMusic else Icons.Outlined.LibraryMusic, Ui.tab == Tab.Library, Modifier.weight(1f)) { Ui.select(Tab.Library) }
            TabButton("Create", Icons.Rounded.Add, Ui.create, Modifier.weight(1f), if (Ui.create) 45f else 0f) { Ui.create = !Ui.create }
        }
    }
}

@Composable
private fun TabButton(title: String, icon: ImageVector, on: Boolean, modifier: Modifier, turn: Float = 0f, action: () -> Unit) {
    val tint = if (on) Color.White else Color(0xADFFFFFF)
    Column(modifier.heightIn(min = 50.dp).clickable(remember { MutableInteractionSource() }, null, onClick = action), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        Icon(icon, null, Modifier.size(25.dp).rotate(turn), tint)
        Words(title, 11, FontWeight.Medium, tint)
    }
}

@Composable
private fun MiniPlayer() {
    val song = Player.now
    val card = song?.let { Hues.card(hueOf(it.artwork(200), it.title)) } ?: Look.surface
    val shade by androidx.compose.animation.animateColorAsState(card, label = "card")
    var place by remember { mutableFloatStateOf(0f) }
    LaunchedEffect(Player.playing, song?.id) { while (true) { place = if (Player.length > 0) (Player.position / Player.length).toFloat() else 0f; delay(1000) } }
    Box(
        Modifier.padding(horizontal = 8.dp).fillMaxWidth().height(56.dp).shadow(8.dp, RoundedCornerShape(8.dp)).clip(RoundedCornerShape(8.dp)).background(shade)
            .pointerInput(Unit) {
                var moved = 0f
                detectHorizontalDragGestures(onDragStart = { moved = 0f }, onDragEnd = {
                    if (moved < -size.width * 0.15f) Player.next() else if (moved > size.width * 0.15f) Player.skipPrevious(true)
                }) { _, by -> moved += by }
            },
    ) {
        Row(Modifier.fillMaxSize().padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.weight(1f).fillMaxHeight().tap(hold = { song?.let { Ui.options = it } }, label = "Open the player") { if (song != null) Ui.player = true }, verticalAlignment = Alignment.CenterVertically) {
                Cover(song?.artwork(200), 40.dp)
                Column(Modifier.padding(start = 8.dp)) {
                    Words(song?.title ?: "Nothing playing", 13, FontWeight.Bold)
                    val line = when { Player.ad -> "Skipping an ad…"; song == null -> "Pick something to play"; Player.left != null -> "Resume · ${song.artist}"; Extras.privateSession -> "Private · ${song.artist}"; else -> song.artist }
                    Words(line, 12, color = Look.onTile)
                }
            }
            if (song != null) {
                SaveButton(song, Color.White, 24.dp)
                IconTap(if (Player.playing) Icons.Rounded.Pause else Icons.Rounded.PlayArrow, if (Player.playing) "Pause" else "Play", size = 30.dp) { Player.toggle() }
            }
        }
        Box(Modifier.align(Alignment.BottomStart).padding(horizontal = 8.dp).fillMaxWidth(place.coerceIn(0f, 1f)).height(2.dp).background(Color.White, CircleShape))
    }
}

/** The plus that saves to Liked songs, then a check that opens the playlists it is in. */
@Composable
fun SaveButton(song: Item, savedTint: Color, size: androidx.compose.ui.unit.Dp) {
    val saved = Store.isSavedSong(song.videoId)
    IconTap(if (saved) Icons.Rounded.CheckCircle else Icons.Rounded.AddCircleOutline, if (saved) "Edit saved playlists" else "Save to Liked songs", if (saved) savedTint else Color.White, size) {
        if (saved) Ui.saving = listOf(song) else { Store.setLiked(song, true); Notice.show("Added to Liked songs", "Change") { Ui.saving = listOf(song) } }
    }
}

@Composable
private fun NoticeBar() {
    AnimatedVisibility(Notice.shown != null, enter = fadeIn(), exit = fadeOut()) {
        val shown = remember { Notice.shown } ?: return@AnimatedVisibility
        val message = Notice.shown ?: shown
        Row(Modifier.padding(horizontal = 12.dp, vertical = 6.dp).fillMaxWidth().background(Color.White, RoundedCornerShape(8.dp)).padding(horizontal = 16.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            Words(message.text, 14, FontWeight.Medium, Color.Black, 2, Modifier.weight(1f))
            message.action?.let { action -> Words(action, 14, FontWeight.Bold, Color(0xFF0B7A63), modifier = Modifier.tap { message.run(); if (Notice.shown === message) Notice.hide() }.padding(start = 12.dp)) }
        }
    }
}

@Composable
fun Me(size: androidx.compose.ui.unit.Dp) = Box(
    Modifier.size(size).clip(CircleShape).background(Brush.linearGradient(listOf(Color(0xFFF2A659), Color(0xFFC95C8C)))), Alignment.Center,
) { Words("M", (size.value * 0.44f).toInt(), FontWeight.Bold, Color.Black) }

@Composable
fun MenuButton() = Box(Modifier.size(44.dp).clip(CircleShape).semantics { contentDescription = "Menu" }.clickable { Ui.drawer = true }, Alignment.CenterStart) { Me(32.dp) }

@Composable
private fun Drawer() {
    BackHandler(Ui.drawer) { Ui.drawer = false }
    AnimatedVisibility(Ui.drawer, enter = fadeIn(), exit = fadeOut()) {
        Box(Modifier.fillMaxSize().background(Color(0x99000000)).clickable(remember { MutableInteractionSource() }, null) { Ui.drawer = false })
    }
    AnimatedVisibility(Ui.drawer, enter = slideInHorizontally { -it }, exit = slideOutHorizontally { -it }) {
        Column(
            Modifier.padding(end = 39.dp).fillMaxSize().background(Color(0xFF1A1A1A)).pointerInput(Unit) {
                var moved = 0f
                detectHorizontalDragGestures(onDragStart = { moved = 0f }, onDragEnd = { if (moved < -size.width * 0.2f) Ui.drawer = false }) { _, by -> moved += by }
            }.safeDrawingPadding().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 12.dp),
        ) {
            Row(Modifier.padding(bottom = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                Me(48.dp)
                Column(Modifier.padding(start = 12.dp)) { Words("My music", 20, FontWeight.Bold); Words("On this phone", 13, color = Look.dim) }
            }
            Line()
            val off = ShownParts.hidden("menu")
            for ((title, icon, route, count) in listOf(
                DrawerItem("What's new", Icons.Rounded.NewReleases, Route.More("What's new"), WhatsNew.unseen), DrawerItem("Your stats", Icons.Rounded.BarChart, Route.Stats, 0), DrawerItem("Downloads", Icons.Rounded.Download, Route.More("Downloads"), Downloads.count),
                DrawerItem("Listen later", Icons.Rounded.Schedule, Route.Later, Store.later.size), DrawerItem("Bookmarks", Icons.Rounded.Bookmark, Route.More("Bookmarks"), Store.bookmarks.size), DrawerItem("Wake-up alarm", Icons.Rounded.Alarm, Route.More("Wake-up alarm"), 0),
                DrawerItem("Recently deleted", Icons.Rounded.DeleteOutline, Route.More("Recently deleted"), Store.deleted.size),
            )) if (title !in off) DrawerRow(title, icon, route, count)
            Line()
            DrawerRow("Listening history", Icons.Rounded.History, Route.History)
            DrawerRow("Hidden", Icons.Rounded.VisibilityOff, Route.Hidden, Store.hidden.size + Store.snoozed.size + Store.hiddenArtists.size)
            DrawerRow("Settings", Icons.Rounded.Settings, Route.Settings)
        }
    }
}

@Composable
fun Line() = Box(Modifier.padding(vertical = 8.dp).fillMaxWidth().height(1.dp).background(Color(0x1AFFFFFF)))

private data class DrawerItem(val title: String, val icon: ImageVector, val route: Route, val count: Int)
val drawerParts = listOf("What's new", "Your stats", "Downloads", "Listen later", "Bookmarks", "Wake-up alarm", "Recently deleted")

@Composable
private fun DrawerRow(title: String, icon: ImageVector, route: Route, count: Int = 0) =
    Row(Modifier.fillMaxWidth().tap { Ui.open(route) }.heightIn(min = 50.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, null, Modifier.size(24.dp), Color.White)
        Words(title, 16, modifier = Modifier.padding(start = 18.dp).weight(1f))
        if (count > 0) Words("$count", 13, color = Look.dim)
    }

@Composable
private fun CreateCard() {
    BackHandler(Ui.create) { Ui.create = false }
    AnimatedVisibility(Ui.create, enter = fadeIn(), exit = fadeOut()) {
        Box(Modifier.fillMaxSize().background(Color(0x80000000)).clickable(remember { MutableInteractionSource() }, null) { Ui.create = false }, Alignment.BottomCenter) {
            Column(Modifier.navigationBarsPadding().padding(start = 8.dp, end = 8.dp, bottom = 132.dp).fillMaxWidth().background(Look.surface, RoundedCornerShape(20.dp)).padding(vertical = 8.dp)) {
                CreateRow("New playlist", "Put songs together yourself", Icons.Rounded.QueueMusic) { Ui.newPlaylist() }
                CreateRow("Smart playlist", "Fills itself from rules you choose", Icons.Rounded.AutoAwesome) { Ui.open(Route.More("Rules")) }
                CreateRow("Radio from artists you choose", "A mix of up to four artists", Icons.Rounded.Radio) { Ui.open(Route.More("Artist radio")) }
                CreateRow("Import", "Spotify, or a CSV or M3U file", Icons.Rounded.FileOpen) { Ui.open(Route.More("Import")) }
            }
        }
    }
}

@Composable
private fun CreateRow(title: String, detail: String, icon: ImageVector, on: Boolean = true, action: () -> Unit) =
    Row(Modifier.fillMaxWidth().alpha(if (on) 1f else 0.5f).tap { if (on) { Ui.create = false; action() } }.padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(48.dp).background(Look.chip, CircleShape), Alignment.Center) { Icon(icon, null, tint = Color.White) }
        Column(Modifier.padding(start = 14.dp)) { Words(title, 16, FontWeight.Bold); Words(detail, 13, color = Look.dim) }
    }
