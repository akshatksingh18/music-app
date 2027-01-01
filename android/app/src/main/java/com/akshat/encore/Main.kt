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
import androidx.compose.material.icons.outlined.DownloadForOffline
import androidx.compose.material.icons.outlined.Home
import androidx.compose.material.icons.outlined.LibraryMusic
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.graphicsLayer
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
    data class ArtistSongs(val name: String) : Route
    data class Card(val item: Item) : Route
    data class Code(val item: Item) : Route
    data class Folder(val name: String) : Route
    data object LibrarySearch : Route
    data class Browse(val title: String, val id: String, val params: String?, val color: Long = 0) : Route
    data class All(val shelf: Shelf) : Route
}

enum class Tab { Home, Search, Library }

/** Which tab, page, sheet and screen shows. */
object Ui {
    var tab by mutableStateOf(Tab.Home)
    private val paths = Tab.entries.associateWith { mutableStateListOf<Route>() }
    var options by mutableStateOf<Item?>(null)
    /** Where the options were opened from, for what that place adds. */
    var optionsAt by mutableStateOf(""); private set
    fun optionsOf(item: Item, at: String) { optionsAt = at; options = item }
    fun closeOptions() { options = null; optionsAt = "" }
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
    /** The playlist songs are being added to. */
    var adding by mutableStateOf<String?>(null)
    var lyrics by mutableStateOf(false)

    data class Asking(val title: String, val text: String, val action: String, val run: () -> Unit)
    data class Naming(val title: String, val start: String, val label: String = "Name", val lines: Int = 1, val text: String? = null, val action: String = "Save", val done: (String) -> Unit)
    data class Choice(val title: String, val icon: ImageVector? = null, val on: Boolean = false, val run: () -> Unit)

    /** One more sheet, and one more page over everything, for what has no place of its own. */
    var sheet by mutableStateOf<(@Composable ColumnScope.() -> Unit)?>(null)
    var full by mutableStateOf<(@Composable () -> Unit)?>(null)

    fun choose(title: String, choices: List<Choice>) {
        sheet = { SheetTitle(title); for (one in choices) OptionRow(one.title, one.icon, one.on) { one.run() } }
    }

    /** A sheet of options for [item], with its own rows. */
    fun menu(item: Item, rows: @Composable ColumnScope.() -> Unit) { sheet = { OptionHead(item); rows() } }

    /** The playlists to add several songs to. */
    fun addTo(items: List<Item>, except: String? = null) {
        val lists = Store.playlists.filter { it.id != except }
        sheet = {
            SheetTitle("Add ${songs(items.size)} to")
            OptionRow("New playlist", Icons.Rounded.Add) { newPlaylist(items) }
            for (list in lists) OptionRow(list.name) { Notice.show("Added ${songs(Store.add(list.id, items))} to ${list.name}") }
        }
    }

    val path get() = paths.getValue(tab)

    fun select(to: Tab) {
        create = false
        if (tab != to) { tab = to; return }
        path.clear()
        retaps[to] = (retaps[to] ?: 0) + 1
    }

    fun open(route: Route) {
        player = false; queue = false; drawer = false; create = false; sheet = null; full = null; lyrics = false; closeOptions()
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

    /** A song's artist; without a link, the songs found by the artist's name. */
    fun openArtist(song: Item) {
        if (song.artistId != null) open(Route.ArtistPage(Item(Kind.artist, song.artist, browseId = song.artistId))) else if (song.artist.isNotEmpty()) open(Route.ArtistSongs(song.artist))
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
        naming = Naming("New playlist", "", action = "Create") { name ->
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
            Column {
                val strip = strip()
                strip?.let { StatusStrip(it) }
                Box(if (strip != null) Modifier.consumeWindowInsets(WindowInsets.statusBars) else Modifier) { Pages() }
            }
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
        Column(Modifier.weight(1f).padding(start = 8.dp)) { Words("YouTube Music page", 15, FontWeight.Bold); Words(if (Player.loggedIn) "Signed in" else "Sign in with the spare account only", 12, color = Look.dim) }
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
    fun at(tab: Tab, depth: Int) = "$tab/$depth/${Ui.paths.getValue(tab).getOrNull(depth - 1).hashCode()}"
    val key = at(Ui.tab, path.size)
    // A page gone back from forgets its place and search, so it opens afresh.
    val seen = remember { mutableSetOf<String>() }
    LaunchedEffect(key) {
        seen += key
        delay(400)
        val open = Tab.entries.flatMap { tab -> (0..Ui.paths.getValue(tab).size).map { at(tab, it) } }.toSet()
        for (gone in seen - open) { holder.removeState(gone); seen -= gone }
    }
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
            Row(Modifier.weight(1f).fillMaxHeight().tap(hold = { song?.let { Ui.optionsOf(it, "mini") } }, label = "Open the player") { if (song != null) Ui.player = true }, verticalAlignment = Alignment.CenterVertically) {
                Cover(song?.artwork(200), 40.dp)
                Column(Modifier.padding(start = 8.dp)) {
                    Words(song?.title ?: "Nothing playing", 13, FontWeight.Bold)
                    val line = when { Player.ad -> "Skipping an ad…"; song == null -> "Pick something to play"; Player.left != null -> if (song.artist.isEmpty()) "Resume" else "Resume · ${song.artist}"; else -> song.artist }
                    Words(line, 12, color = Look.onTile)
                }
            }
            val context = LocalContext.current
            IconTap(Icons.Rounded.Devices, "Play on another device", size = 21.dp, box = 40.dp) { pickOutput(context) }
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
        if (saved) Ui.saving = listOf(song) else saveToLikes(song)
    }
}

@Composable
fun NoticeBar() {
    AnimatedVisibility(Notice.shown != null, enter = fadeIn(), exit = fadeOut()) {
        val shown = remember { Notice.shown } ?: return@AnimatedVisibility
        val message = Notice.shown ?: shown
        Row(Modifier.padding(horizontal = 12.dp, vertical = 6.dp).fillMaxWidth().background(Color.White, RoundedCornerShape(8.dp)).padding(horizontal = 16.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            Words(message.text, 14, FontWeight.Medium, Color.Black, 2, Modifier.weight(1f))
            for ((action, run) in listOfNotNull(message.edit?.let { "Edit" to it }, message.action?.let { it to message.run })) Words(action, 14, FontWeight.Bold, Color(0xFF05755E), modifier = Modifier.tap { if (Notice.shown === message) Notice.hide(); run() }.padding(start = 18.dp))
        }
    }
}

@Composable
fun Me(size: androidx.compose.ui.unit.Dp) = Box(
    Modifier.size(size).clip(CircleShape).background(Brush.linearGradient(listOf(Color(0xFFF2A659), Color(0xFFC95C8C)))), Alignment.Center,
) { Words("M", (size.value * 0.44f).toInt(), FontWeight.Bold, Color.Black) }

@Composable
fun MenuButton() = Box(Modifier.size(44.dp).clip(CircleShape).semantics { contentDescription = "Menu" }.clickable { Ui.drawer = true }, Alignment.CenterStart) { Me(32.dp) }

/** How far the side drawer is out, from 0 to 1, following the finger. */
private val drawerOut = androidx.compose.animation.core.Animatable(0f)

/** A sideways pull on the drawer: [open] says which way it was. */
private suspend fun androidx.compose.ui.input.pointer.PointerInputScope.drawerDrags(scope: kotlinx.coroutines.CoroutineScope) {
    val speed = androidx.compose.ui.input.pointer.util.VelocityTracker()
    fun settle(open: Boolean) { if (Ui.drawer != open) Ui.drawer = open else scope.launch { drawerOut.animateTo(if (open) 1f else 0f, tween(240)) } }
    detectHorizontalDragGestures(onDragStart = { speed.resetTracking() }, onDragCancel = { settle(Ui.drawer) }, onDragEnd = {
        val fast = speed.calculateVelocity().x / size.width; val out = drawerOut.value
        settle(if (Ui.drawer) !(out < 0.75f && fast < 0.5f || fast < -0.8f) else out > 0.25f && fast > -0.5f || fast > 0.8f)
    }) { change, by -> speed.addPosition(change.uptimeMillis, change.position); scope.launch { drawerOut.snapTo((drawerOut.value + by / size.width).coerceIn(0f, 1f)) } }
}

/** A swipe right on a tab's main page pulls the drawer out. */
@Composable
fun Modifier.pullsDrawer(): Modifier { val scope = rememberCoroutineScope(); return pointerInput(Unit) { drawerDrags(scope) } }

@Composable
private fun Drawer() {
    val scope = rememberCoroutineScope()
    LaunchedEffect(Ui.drawer) { drawerOut.animateTo(if (Ui.drawer) 1f else 0f, tween(280)) }
    BackHandler(Ui.drawer) { Ui.drawer = false }
    val shown by remember { derivedStateOf { drawerOut.value > 0f } }
    if (!shown) return
    Box(Modifier.fillMaxSize().pointerInput(Unit) { drawerDrags(scope) }) {
        Box(Modifier.fillMaxSize().graphicsLayer { alpha = drawerOut.value }.background(Color(0x99000000)).clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Close menu") { Ui.drawer = false })
        Column(Modifier.padding(end = 39.dp).fillMaxSize().graphicsLayer { translationX = -size.width * (1 - drawerOut.value) }.background(Color(0xFF1A1A1A)).clickable(remember { MutableInteractionSource() }, null) {}.safeDrawingPadding().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 12.dp)) {
            Row(Modifier.padding(bottom = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                Me(48.dp)
                Column(Modifier.padding(start = 12.dp)) { Words("My music", 20, FontWeight.Bold); Words("On this phone", 13, color = Look.dim) }
            }
            Line()
            val off = ShownParts.hidden("menu")
            if ("Your stats" !in off) DrawerRow("Your stats", Icons.Rounded.BarChart, Route.Stats)
            DrawerRow("What's new", Icons.Rounded.NotificationsNone, Route.More("What's new"), WhatsNew.unseen)
            DrawerRow("Listening history", Icons.Rounded.History, Route.History)
            if ("Downloads" !in off) DrawerRow("Downloads", Icons.Outlined.DownloadForOffline, Route.More("Downloads"), Downloads.count)
            if ("Listen later" !in off) DrawerRow("Listen later", Icons.Rounded.Schedule, Route.Later, Store.later.size)
            if ("Bookmarks" !in off) DrawerRow("Bookmarks", Icons.Rounded.BookmarkBorder, Route.More("Bookmarks"), Store.bookmarks.size)
            DrawerRow("Wake-up alarm", Icons.Rounded.Alarm, Route.More("Settings", "Wake-up alarm"))
            Line()
            DrawerRow("Hidden", Icons.Rounded.VisibilityOff, Route.Hidden, listOf(Store.hidden, Store.hiddenArtists, Store.snoozed, Store.unsuggested, Store.unsuggestedArtists, Store.privateSongs).sumOf { it.size })
            DrawerRow("Recently deleted", Icons.Rounded.DeleteOutline, Route.More("Recently deleted"))
            DrawerRow("Settings", Icons.Rounded.Settings, Route.Settings)
        }
    }
}

val drawerParts = listOf("Downloads", "Your stats", "Listen later", "Bookmarks")

@Composable
fun Line() = Box(Modifier.padding(vertical = 8.dp).fillMaxWidth().height(1.dp).background(Color(0x1AFFFFFF)))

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
                CreateRow("New smart playlist", "Rules pick the songs and keep it fresh", Icons.Rounded.AutoAwesome) { Ui.open(Route.More("Rules")) }
                CreateRow("Radio from artists", "One radio from up to four of your artists", Icons.Rounded.Radio) { Ui.open(Route.More("Artist radio")) }
                CreateRow("Import from Spotify or CSV", "Bring your playlists and likes here", Icons.Rounded.FileOpen) { Ui.open(Route.More("Import")) }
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
