package com.akshat.encore

import androidx.activity.compose.BackHandler
import androidx.compose.animation.*
import androidx.compose.foundation.*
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
import androidx.compose.ui.unit.*
import androidx.compose.foundation.gestures.*
import kotlinx.coroutines.*
import androidx.compose.animation.core.Animatable
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.foundation.interaction.collectIsDraggedAsState
import kotlin.math.abs

/** The song playing, full screen in its cover's colour, with its lyrics and artist under it. */
@Composable
fun PlayerScreen() {
    val song = Player.now ?: return
    val card = Hues.card(hueOf(song.artwork(200), song.title))
    val shade by androidx.compose.animation.animateColorAsState(card, label = "player")
    val pull = remember { Animatable(0f) }
    val scope = rememberCoroutineScope()
    val scroll = rememberScrollState()
    BackHandler { Ui.player = false }
    BoxWithConstraints(
        Modifier.fillMaxSize().graphicsLayer { translationY = pull.value }.background(Brush.verticalGradient(0f to shade, 0.9f to lerp(shade, Color.Black, 0.62f), 1f to lerp(shade, Color.Black, 0.7f)))
            .clickable(remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, null) {},
    ) {
        val tall = maxHeight
        val close = Modifier.pointerInput(Unit) {
            detectVerticalDragGestures(
                onDragEnd = { if (pull.value > size.height * 0.2f) Ui.player = false else scope.launch { pull.animateTo(0f) } }, onDragCancel = { scope.launch { pull.animateTo(0f) } },
            ) { _, by -> if (scroll.value == 0 && (by > 0 || pull.value > 0)) scope.launch { pull.snapTo((pull.value + by).coerceAtLeast(0f)) } else scope.launch { scroll.scrollBy(-by) } }
        }
        Column(Modifier.verticalScroll(scroll)) {
            Column(Modifier.heightIn(min = (tall - 52.dp).coerceAtLeast(620.dp)).statusBarsPadding().padding(horizontal = 24.dp).then(close), verticalArrangement = Arrangement.SpaceBetween) {
                Row(Modifier.fillMaxWidth().height(48.dp), verticalAlignment = Alignment.CenterVertically) {
                    IconTap(Icons.Rounded.KeyboardArrowDown, "Close", size = 30.dp) { Ui.player = false }
                    Box(Modifier.weight(1f).tap { Player.fromList?.let { Ui.openOrPlay(it) } }, Alignment.Center) { Words(Player.from ?: "YouTube Music", 13, FontWeight.Bold) }
                    IconTap(Icons.Rounded.MoreHoriz, "More") { Ui.options = song }
                }
                Artwork(song)
                Column {
                    Row(Modifier.padding(top = 20.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Words(song.title, 24, FontWeight.Bold, modifier = Modifier.basicMarquee().tap { song.albumId?.let { Ui.open(Route.List(Item(Kind.album, song.album, artist = song.artist, browseId = it))) } })
                            Words(if (Player.ad) "Skipping an ad…" else song.artist, 16, FontWeight.Medium, Color(0xBFFFFFFF), modifier = Modifier.tap { song.artistId?.let { Ui.open(Route.ArtistPage(Item(Kind.artist, song.artist, browseId = it))) } }.padding(vertical = 3.dp))
                        }
                        SaveButton(song, Look.accent, 30.dp)
                    }
                    Scrubber()
                    Controls()
                    Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        val status = Player.sleepAt?.let { "Sleep at " + java.text.DateFormat.getTimeInstance(java.text.DateFormat.SHORT).format(it) } ?: if (Player.sleepAfterSong) "Sleep after this song" else null
                        Box(Modifier.weight(1f)) { if (status != null) Box(Modifier.background(Look.chip, CircleShape).padding(horizontal = 12.dp, vertical = 5.dp)) { Words(status, 12, FontWeight.SemiBold) } }
                        val context = LocalContext.current
                        IconTap(Icons.Rounded.Share, "Share", size = 21.dp) { context.startActivity(Player.shareLink(song)) }
                        IconTap(Icons.AutoMirrored.Rounded.QueueMusic, "Open queue") { Ui.queue = true }
                    }
                }
            }
            LyricsCard(song, card)
            ArtistCard(song)
            Spacer(Modifier.navigationBarsPadding().height(24.dp))
        }
    }
}

@Composable
private fun Artwork(song: Item) {
    val scope = rememberCoroutineScope()
    val pull = remember(song.id) { Animatable(0f) }
    var heart by remember { mutableStateOf(false) }
    BoxWithConstraints(Modifier.fillMaxWidth().aspectRatio(1f), Alignment.Center) {
        val step = with(LocalDensity.current) { (maxWidth + 48.dp).toPx() }
        val side = maxWidth
        val newest by rememberUpdatedState(song)
        Box(
            Modifier.fillMaxSize().pointerInput(song.id) {
                detectHorizontalDragGestures(onDragEnd = {
                    val moved = pull.value
                    scope.launch {
                        if (abs(moved) > size.width * 0.2f) {
                            pull.animateTo(if (moved < 0) -step else step)
                            if (moved < 0) Player.skipNext() else Player.skipPrevious(true)
                            delay(4000)
                        }
                        pull.animateTo(0f)
                    }
                }, onDragCancel = { scope.launch { pull.animateTo(0f) } }) { _, by -> scope.launch { pull.snapTo(pull.value + by) } }
            }.pointerInput(Unit) { detectTapGestures(onDoubleTap = { if (!Store.isLiked(newest.videoId)) Store.setLiked(newest, true); heart = true; scope.launch { delay(650); heart = false } }) },
        ) {
            Player.previous?.let { Cover(it.artwork(600), side, 8.dp, modifier = Modifier.graphicsLayer { translationX = pull.value - step }) }
            Player.next?.let { Cover(it.artwork(600), side, 8.dp, modifier = Modifier.graphicsLayer { translationX = pull.value + step }) }
            Cover(song.artwork(600), side, 8.dp, modifier = Modifier.graphicsLayer { translationX = pull.value }.shadow(22.dp, RoundedCornerShape(8.dp)))
        }
        AnimatedVisibility(heart, enter = fadeIn() + scaleIn(), exit = fadeOut()) { Icon(Icons.Rounded.Favorite, null, Modifier.size(100.dp), Look.accent) }
    }
}

@Composable
private fun Scrubber() {
    var place by remember { mutableDoubleStateOf(Player.position) }
    var held by remember { mutableStateOf<Float?>(null) }
    LaunchedEffect(Player.playing, Player.now?.id) { while (true) { place = Player.position; delay(if (Player.playing) 100 else 500) } }
    val length = Player.length
    val part = held ?: if (length > 0) (place / length).toFloat().coerceIn(0f, 1f) else 0f
    Box(
        Modifier.fillMaxWidth().height(36.dp).pointerInput(length) { detectTapGestures { if (length > 0 && !Player.ad) { Player.seek(length * it.x / size.width); place = Player.position } } }
            .pointerInput(length) {
                detectHorizontalDragGestures(onDragStart = { held = (it.x / size.width).coerceIn(0f, 1f) }, onDragEnd = { held?.let { if (length > 0 && !Player.ad) { Player.seek(length * it); place = length * it } }; held = null }, onDragCancel = { held = null }) { change, _ ->
                    held = (change.position.x / size.width).coerceIn(0f, 1f)
                }
            }.drawBehind {
                val y = size.height / 2; val thick = 4.dp.toPx()
                drawLine(Color(0x4DFFFFFF), Offset(0f, y), Offset(size.width, y), thick, StrokeCap.Round)
                drawLine(Color.White, Offset(0f, y), Offset(size.width * part, y), thick, StrokeCap.Round)
                drawCircle(Color.White, if (held != null) 8.dp.toPx() else 5.dp.toPx(), Offset(size.width * part, y))
            },
    )
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) {
        val shown = held?.let { it * length } ?: place
        Words(clock(shown), 12, color = Color(0xA6FFFFFF)); Words("-" + clock(length - shown), 12, color = Color(0xA6FFFFFF))
    }
}

@Composable
private fun Controls() = Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
    IconTap(Icons.Rounded.Shuffle, "Shuffle", if (Player.shuffled) Look.accent else Color.White, 26.dp) { Player.toggleShuffle() }
    IconTap(Icons.Rounded.SkipPrevious, "Previous", size = 42.dp, box = 52.dp) { Player.skipPrevious() }
    WhitePlay(64.dp)
    IconTap(Icons.Rounded.SkipNext, "Next", size = 42.dp, box = 52.dp) { Player.skipNext() }
    IconTap(Icons.Rounded.Bedtime, "Sleep timer", if (Player.sleepAt != null || Player.sleepAfterSong) Look.accent else Color.White) { Ui.sleeping = true }
}

@Composable
fun WhitePlay(size: Dp) = Box(Modifier.size(size).clip(CircleShape).background(Color.White).clickable { Player.toggle() }, Alignment.Center) {
    if (Player.starting != null) CircularProgressIndicator(Modifier.size(size * 0.4f), Color.Black, 3.dp)
    else Icon(if (Player.playing) Icons.Rounded.Pause else Icons.Rounded.PlayArrow, if (Player.playing) "Pause" else "Play", Modifier.size(size * 0.6f), Color.Black)
}

@Composable
private fun LyricsCard(song: Item, card: Color) {
    var words by remember(song.videoId) { mutableStateOf<Music.Lyrics?>(null) }
    var asked by remember(song.videoId) { mutableStateOf(false) }
    LaunchedEffect(song.videoId) { delay(700); words = Music.lyrics(song); asked = true }
    val shown = words
    Column(Modifier.padding(horizontal = 12.dp).fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(lerp(card, Color.White, 0.18f)).tap { if (shown != null) Ui.lyrics = true }.padding(16.dp)) {
        Words("Lyrics preview", 16, FontWeight.Bold, modifier = Modifier.padding(bottom = 10.dp))
        if (shown == null) Words(if (asked) "No lyrics found for this song." else "Looking for lyrics…", 16, FontWeight.Medium, Look.onTile)
        else {
            val at = if (shown.lines.isEmpty()) -1 else currentLine(shown.lines)
            val lines = if (shown.lines.isEmpty()) shown.plain.lines().filter { it.isNotBlank() } else shown.lines.map { it.text }
            val from = (at - 1).coerceAtLeast(0)
            lines.drop(from).take(5).forEachIndexed { index, line -> Words(line.ifEmpty { "♪" }, 20, FontWeight.Bold, if (at < 0 || from + index == at) Color.White else Color(0x80FFFFFF), 2, Modifier.padding(vertical = 4.dp)) }
            Words("Show lyrics", 13, FontWeight.Bold, modifier = Modifier.padding(top = 10.dp))
        }
    }
    if (Ui.lyrics && shown != null) LyricsScreen(song, shown, card)
}

@Composable
private fun currentLine(lines: List<Music.Line>): Int {
    var at by remember(lines) { mutableIntStateOf(-1) }
    LaunchedEffect(lines) { while (true) { at = lines.indexOfLast { it.time <= Player.position + 0.2 }; delay(150) } }
    return at
}

@Composable
private fun LyricsScreen(song: Item, lyrics: Music.Lyrics, card: Color) = androidx.compose.ui.window.Dialog(
    { Ui.lyrics = false }, androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
) {
    val at = currentLine(lyrics.lines)
    val list = rememberLazyListState()
    val moving by list.interactionSource.collectIsDraggedAsState()
    var following by remember { mutableStateOf(true) }
    LaunchedEffect(moving) { if (moving) following = false else { delay(3000); following = true } }
    LaunchedEffect(at, following) { if (at >= 0 && following) list.animateScrollToItem(at, -500) }
    Column(Modifier.fillMaxSize().background(lerp(card, Color.Black, 0.1f)).safeDrawingPadding()) {
        Row(Modifier.padding(horizontal = 8.dp).height(56.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f).padding(start = 12.dp)) { Words(song.title, 15, FontWeight.Bold); Words(song.artist, 13, color = Look.onTile) }
            IconTap(Icons.Rounded.KeyboardArrowDown, "Close lyrics", size = 30.dp) { Ui.lyrics = false }
        }
        LazyColumn(Modifier.weight(1f), list, PaddingValues(20.dp)) {
            if (lyrics.lines.isEmpty()) item { Words(lyrics.plain, 22, FontWeight.Bold, lines = 1000) }
            itemsIndexed(lyrics.lines) { index, line -> Words(line.text.ifEmpty { "♪" }, 25, FontWeight.Bold, if (index == at) Color.White else if (index < at) Color(0xB3FFFFFF) else Color(0x73000000), 5, Modifier.fillMaxWidth().tap { Player.seek(line.time) }.padding(vertical = 8.dp)) }
            item { Words("Lyrics from ${lyrics.source}", 12, color = Look.onTile, modifier = Modifier.padding(top = 20.dp)) }
        }
        Column(Modifier.padding(horizontal = 24.dp, vertical = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) { Scrubber(); WhitePlay(56.dp) }
    }
}

@Composable
private fun ArtistCard(song: Item) {
    val id = song.artistId ?: return
    val page = load(id) { Music.artist(id) }
    val artist = page.value ?: return
    val item = Item(Kind.artist, artist.name, thumbnail = artist.thumbnail, browseId = id)
    Column(Modifier.padding(horizontal = 12.dp).padding(top = 16.dp).fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Look.surface).tap { Ui.open(Route.ArtistPage(item)) }) {
        BoxWithConstraints(Modifier.fillMaxWidth().height(200.dp).clipToBounds()) { Cover(item.artwork(700), maxWidth, 0.dp); Words("About the artist", 16, FontWeight.Bold, modifier = Modifier.padding(16.dp)) }
        Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) { Words(artist.name, 17, FontWeight.Bold); Words(artist.detail, 13, color = Look.dim) }
            Box(Modifier.border(1.dp, Color(0x80FFFFFF), CircleShape).clip(CircleShape).clickable { Store.toggleFollow(item) }.padding(horizontal = 16.dp, vertical = 7.dp)) { Words(if (Store.isFollowed(item)) "Following" else "Follow", 13, FontWeight.Bold) }
        }
        if (artist.about.isNotEmpty()) Words(artist.about, 13, color = Look.dim, lines = 3, modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = 16.dp))
    }
    val same = artist.shelves.firstOrNull { it.rows } ?: return
    Column(Modifier.padding(horizontal = 16.dp)) { Header("More by ${artist.name}"); same.items.take(5).forEachIndexed { index, item -> ItemRow(item) { Player.play(same.items, index, artist.name) } } }
}
