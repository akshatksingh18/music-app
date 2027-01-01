package com.akshat.encore

import androidx.activity.compose.BackHandler
import androidx.compose.animation.*
import androidx.compose.animation.core.Animatable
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
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.*
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlinx.coroutines.*

/** Cards and pages around the player: the artist, what is like the song, car mode, a code to scan. */
@Composable
fun PlayerCard(title: String, action: String? = null, run: () -> Unit = {}, fill: Color = Look.surface, modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) =
    Column(modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(fill).padding(16.dp)) {
        Row(Modifier.padding(bottom = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            Words(title, 17, FontWeight.Bold, modifier = Modifier.weight(1f)); if (action != null) Words(action, 15, FontWeight.SemiBold, Look.dim, modifier = Modifier.tap(action = run))
        }
        content()
    }

@Composable
fun FollowChip(artist: Item) = Box(Modifier.border(1.dp, Color(0x80FFFFFF), CircleShape).clip(CircleShape).clickable { Store.toggleFollow(artist) }.padding(horizontal = 16.dp, vertical = 7.dp)) { Words(if (Store.isFollowed(artist)) "Following" else "Follow", 13, FontWeight.Bold) }

/** An artist's picture with their name and audience, and the start of their bio. */
@Composable
fun AboutCard(name: String, detail: String, about: String, picture: String?, heading: String? = null, modifier: Modifier = Modifier, follow: @Composable () -> Unit = {}) =
    Column(modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Look.surface)) {
        BoxWithConstraints(Modifier.fillMaxWidth().height(240.dp).clipToBounds(), Alignment.Center) {
            Cover(picture, maxWidth, 0.dp)
            Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(if (heading == null) Color.Transparent else Color(0x80000000), Color.Transparent, Color(0x73000000)))))
            if (heading != null) Words(heading, 17, FontWeight.Bold, modifier = Modifier.align(Alignment.TopStart).padding(16.dp))
        }
        Column(Modifier.padding(16.dp), Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) { Column(Modifier.weight(1f)) { Words(name, 17, FontWeight.Bold); if (detail.isNotEmpty()) Words(detail, 13, color = Look.dim) }; follow() }
            if (about.isNotEmpty()) Words(about, 13, color = Look.dim, lines = 3, modifier = Modifier.tap { Ui.sheet = { SheetTitle("About $name"); Words(about, 16, lines = 400, modifier = Modifier.padding(20.dp)) } })
        }
    }

@Composable
fun ArtistCard(song: Item) {
    val id = song.artistId ?: return
    val artist = load(id) { Music.artist(id) }.value
    val item = Item(Kind.artist, artist?.name ?: song.artist, thumbnail = artist?.thumbnail, browseId = id)
    AboutCard(item.title, artist?.detail ?: "", artist?.about ?: "", item.artwork(900), "About the artist", Modifier.tap { Ui.open(Route.ArtistPage(item)) }) { FollowChip(item) }
    if (artist == null) return
    val top = artist.shelves.firstOrNull { it.title == "Top songs" }?.items ?: emptyList()
    val alike = artist.shelves.firstOrNull { it.items.firstOrNull()?.kind == Kind.artist }
    val tiles = listOfNotNull(
        artist.songsBrowseId?.let { songs -> Triple("Songs by ${artist.name}", top.firstOrNull()) { Ui.open(Route.List(Item(Kind.playlist, "${artist.name}: songs", browseId = songs))) } },
        artist.radio?.let { mix -> Triple("${artist.name} mix", top.getOrNull(1)) { Player.play(mix, "${artist.name} mix") } },
        alike?.let { Triple("Similar artists", it.items.first()) { Ui.openAll(it) } },
    )
    if (tiles.isNotEmpty()) PlayerCard("Explore ${artist.name}") {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            for ((title, picture, go) in tiles) Box(Modifier.weight(1f).height(170.dp).clip(RoundedCornerShape(8.dp)).background(Look.raised).tap { go() }, Alignment.Center) {
                Cover(picture?.artwork(400), 170.dp, 0.dp); Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0.5f to Color.Transparent, 1f to Color(0xCC000000))))
                Words(title, 13, FontWeight.Bold, lines = 3, modifier = Modifier.align(Alignment.BottomStart).padding(10.dp))
            }
        }
    }
}

/** Songs, playlists and artists like the song playing; Show all has every shelf. */
@Composable
fun RelatedCard(song: Item) {
    val shelf = load(song.id) { delay(1200); if (Downloads.offline) emptyList() else Music.related(song.videoId ?: return@load emptyList()) }.value?.firstOrNull { it.items.isNotEmpty() }
    PlayerCard("Related music", "Show all", { Ui.full = { Related(song) } }) {
        if (shelf == null) Words("More like this song, from YouTube Music.", 13, color = Look.dim, lines = 2)
        else Side(shelf.items.take(10)) { one -> ItemCard(one, 128.dp) { if (one.isTrack) Player.play(one, shelf.title) else Ui.openOrPlay(one) } }
    }
}

@Composable
private fun Related(song: Item) = Column(Modifier.fillMaxSize().background(Look.page).safeDrawingPadding()) {
    Row(Modifier.height(48.dp).padding(start = 16.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) { Words("Related to ${song.title}", 17, FontWeight.Bold, modifier = Modifier.weight(1f)); Words("Done", 16, FontWeight.Bold, Look.accent, modifier = Modifier.tap { Ui.full = null }.padding(12.dp)) }
    val shelves = load(song.id) { Music.related(song.videoId!!) }
    LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 24.dp)) {
        if (shelves.value == null) item { shelves.problem?.let { Problem("Related did not load: $it", shelves.again) } ?: Loading() }
        else if (shelves.value.isEmpty()) item { Empty("Nothing related. YouTube Music has no Related page for this song.") }
        items(shelves.value ?: emptyList()) { ShelfPart(it) }
    }
}

/** Repeating a part of the song: the second end is set here. */
@Composable
fun PartChip() {
    val part = Extras.part ?: return
    Row(Modifier.padding(top = 10.dp).background(Look.chip, CircleShape).padding(start = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(Icons.Rounded.Repeat, null, Modifier.padding(end = 6.dp).size(14.dp))
        if (part.end == null) Words("Part starts at ${clock(part.start)} · Tap to end it here", 12, FontWeight.SemiBold, modifier = Modifier.tap { Extras.endPart() }.padding(vertical = 8.dp))
        else Words("Repeating ${clock(part.start)} – ${clock(part.end)}", 12, FontWeight.SemiBold)
        IconTap(Icons.Rounded.Close, "Stop repeating the part", size = 14.dp, box = 36.dp) { Extras.stopPart() }
    }
}

/** Next and previous: a tap changes the song, holding winds through it. */
@Composable
fun WindTap(icon: ImageVector, label: String, by: Double, size: Dp, box: Dp, action: () -> Unit) {
    val go by rememberUpdatedState(action)
    Box(Modifier.size(box).clip(CircleShape).semantics { role = Role.Button; onClick(label) { go(); true } }.pointerInput(Unit) {
        coroutineScope {
            detectTapGestures(onPress = {
                val wind = launch { delay(450); while (true) { Player.seek((Player.position + by).coerceIn(0.0, (Player.length - 1).coerceAtLeast(0.0))); delay(300) } }
                val started = System.currentTimeMillis()
                val inside = tryAwaitRelease()
                wind.cancel()
                if (inside && System.currentTimeMillis() - started < 450) go()
            })
        }
    }, Alignment.Center) { Icon(icon, label, Modifier.size(size), Color.White) }
}

/** Few, large controls for a phone in a holder; a swipe changes the song. */
@Composable
fun CarMode() {
    StayAwake()
    val song = Player.now
    Column(Modifier.fillMaxSize().background(Color.Black).pointerInput(Unit) {
        var moved = 0f
        detectHorizontalDragGestures(onDragStart = { moved = 0f }, onDragEnd = { if (moved < -size.width * 0.1f) Player.next() else if (moved > size.width * 0.1f) Player.skipPrevious(true) }) { _, by -> moved += by }
    }.safeDrawingPadding().padding(horizontal = 20.dp), Arrangement.SpaceBetween, Alignment.CenterHorizontally) {
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) {
            IconTap(Icons.Rounded.Close, "Close car mode", size = 32.dp, box = 64.dp) { Ui.full = null }
            if (song != null) { val liked = Store.isLiked(song.videoId); IconTap(if (liked) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder, if (liked) "Liked" else "Like", if (liked) Look.accent else Color.White, 38.dp, 68.dp) { if (liked) Store.unlike(setOf(song.videoId!!)) else saveToLikes(song) } }
        }
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
            val middle = androidx.compose.ui.text.style.TextAlign.Center
            Text(song?.title ?: "Nothing playing", color = Color.White, fontSize = 40.sp, lineHeight = 46.sp, fontWeight = FontWeight.Bold, maxLines = 2, textAlign = middle, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
            Words(if (Player.ad) "" else song?.artist ?: "", 28, color = Look.dim)
            Player.from?.let { Words(it, 20, color = Color(0x4DEBEBF5)) }
        }
        Row(Modifier.fillMaxWidth().height(180.dp).padding(bottom = 24.dp), verticalAlignment = Alignment.CenterVertically) {
            @Composable fun Big(name: String, icon: ImageVector, tint: Color, size: Dp, run: () -> Unit) = Box(Modifier.weight(1f).fillMaxHeight().clickable(onClick = run), Alignment.Center) { Icon(icon, name, Modifier.size(size), tint) }
            Big("Previous", Icons.Rounded.SkipPrevious, Color.White, 76.dp) { Player.skipPrevious() }
            Big(if (Player.playing) "Pause" else "Play", if (Player.playing) Icons.Rounded.Pause else Icons.Rounded.PlayArrow, Look.accent, 112.dp) { Player.toggle() }
            Big("Next", Icons.Rounded.SkipNext, Color.White, 76.dp) { Player.next() }
        }
    }
}

/** Where the sound goes: the phone's own picker. */
fun pickOutput(context: android.content.Context) {
    val shown = android.os.Build.VERSION.SDK_INT >= 34 && runCatching { android.media.MediaRouter2.getInstance(context).showSystemOutputSwitcher() }.getOrDefault(false)
    if (shown) return
    val panel = android.content.Intent("com.android.settings.panel.action.MEDIA_OUTPUT").putExtra("com.android.settings.panel.extra.PACKAGE_NAME", context.packageName)
    runCatching { context.startActivity(panel) }.onFailure { runCatching { context.startActivity(android.content.Intent(android.provider.Settings.ACTION_BLUETOOTH_SETTINGS)) } }
}

/** A link as a code: another phone's camera opens it in YouTube Music. */
@Composable
fun CodePage(item: Item) = Titled("QR code") {
    val context = LocalContext.current
    val code = remember(item) { Code.of(Share.link(item)) }
    Column(Modifier.fillMaxSize().padding(start = 24.dp, end = 24.dp, bottom = dockSpace), Arrangement.Center, Alignment.CenterHorizontally) {
        Canvas(Modifier.size(292.dp).background(Color.White, RoundedCornerShape(16.dp)).padding(16.dp)) {
            val side = size.width / code.size
            for (y in code.indices) for (x in code.indices) if (code[y][x]) drawRect(Color.Black, Offset(x * side, y * side), androidx.compose.ui.geometry.Size(side + 0.5f, side + 0.5f))
        }
        Words(item.title, 17, FontWeight.Bold, lines = 2, modifier = Modifier.padding(top = 14.dp))
        item.artist.ifEmpty { item.subtitle }.let { if (it.isNotEmpty()) Words(it, 15, color = Look.dim) }
        Words("Point a camera at the code to open it in YouTube Music.", 13, color = Look.dim, lines = 2, modifier = Modifier.padding(vertical = 20.dp))
        Pill("Share code", false) { Share.picture(context, item.title) { Share.code(code) } }
    }
}

/** A card with the cover, title and artist, shown before it is shared. */
@Composable
fun CardPage(item: Item) = Titled("Share as picture") {
    val context = LocalContext.current
    val picture = load(item.listKey) {
        val list = Store.ofList(item.browseId)
        val line = when { list != null -> "Playlist • ${songs(list.items.size)}"; item.kind == Kind.artist -> "Artist"; item.kind == Kind.album && item.artist.isNotEmpty() -> "Album • ${item.artist}"; else -> item.artist.ifEmpty { item.subtitle } }
        val cover = if (list != null) item.copy(thumbnail = list.items.firstNotNullOfOrNull { it.thumbnail }) else item
        Share.card(cover, emptyList(), item.title, line, cover.artwork(200)?.let { Pictures.hue(it) } ?: Hues.named(item.title))
    }
    Scrolled { item { Column(Modifier.fillMaxWidth().padding(vertical = 16.dp), Arrangement.spacedBy(24.dp), Alignment.CenterHorizontally) {
        val made = picture.value
        if (made == null) picture.problem?.let { Problem(it, picture.again) } ?: Loading() else {
            androidx.compose.foundation.Image(made.asImageBitmap(), "Card preview: ${item.title}", Modifier.width(330.dp).clip(RoundedCornerShape(20.dp)), contentScale = androidx.compose.ui.layout.ContentScale.FillWidth)
            Solid("Share picture") { Share.picture(context, item.title) { made } }
        }
    } } }
}
