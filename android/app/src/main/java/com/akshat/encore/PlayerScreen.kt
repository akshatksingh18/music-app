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
                    PartChip()
                    Row(Modifier.padding(top = 20.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Words(song.title, 24, FontWeight.Bold, modifier = Modifier.basicMarquee().tap { song.albumId?.let { Ui.open(Route.List(Item(Kind.album, song.album, artist = song.artist, browseId = it))) } })
                            Words(if (Player.ad) "Skipping an ad…" else song.artist, 16, FontWeight.Medium, Color(0xBFFFFFFF), modifier = Modifier.tap { Ui.openArtist(song) }.padding(vertical = 3.dp))
                        }
                        SaveButton(song, Look.accent, 30.dp)
                    }
                    Scrubber()
                    Controls()
                    Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        val status = Player.sleepAt?.let { "Sleep at " + java.text.DateFormat.getTimeInstance(java.text.DateFormat.SHORT).format(it) } ?: when { Player.sleepAfterSong -> "Sleep after this song"; Player.sleepSongs > 1 -> "Sleep after ${Player.sleepSongs} songs"; Extras.privateSession -> "Private session"; song.videoId in Player.suggested -> "Suggested"; else -> null }
                        Box(Modifier.weight(1f)) { if (status != null) Box(Modifier.background(Look.chip, CircleShape).padding(horizontal = 12.dp, vertical = 5.dp)) { Words(status, 12, FontWeight.SemiBold) } }
                        val context = LocalContext.current
                        IconTap(Icons.Rounded.Devices, "Choose where it plays", size = 21.dp) { pickOutput(context) }
                        IconTap(Icons.Rounded.Share, "Share", size = 21.dp) { context.startActivity(Player.shareLink(song)) }
                        IconTap(Icons.AutoMirrored.Rounded.QueueMusic, "Open queue") { Ui.queue = true }
                    }
                }
            }
            LyricsCard(song, card)
            ArtistCard(song)
            ExploreCard(song)
            Spacer(Modifier.navigationBarsPadding().height(24.dp))
        }
        val past = with(LocalDensity.current) { scroll.value > (tall * 0.75f).toPx() }
        AnimatedVisibility(past, enter = fadeIn(), exit = fadeOut()) {
            Row(Modifier.fillMaxWidth().background(card).statusBarsPadding().height(56.dp).padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                IconTap(Icons.Rounded.KeyboardArrowDown, "Close", size = 30.dp) { Ui.player = false }
                Column(Modifier.weight(1f).padding(horizontal = 6.dp).tap { scope.launch { scroll.animateScrollTo(0) } }) { Words(song.title, 14, FontWeight.Bold); Words(song.artist, 12, color = Look.onTile) }
                IconTap(if (Player.playing) Icons.Rounded.Pause else Icons.Rounded.PlayArrow, if (Player.playing) "Pause" else "Play", size = 32.dp) { Player.toggle() }
            }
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
                            if (moved < 0) Player.next() else Player.skipPrevious(true)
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
fun Scrubber() {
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
    // A long mix goes back and on by seconds in place of shuffle and the timer.
    val long = Player.length >= 1200
    if (long) IconTap(Icons.Rounded.Replay, "Back 15 seconds", size = 26.dp) { Player.seek((Player.position - 15).coerceAtLeast(0.0)) }
    else IconTap(Icons.Rounded.Shuffle, "Shuffle", if (Player.shuffled) Look.accent else Color.White, 26.dp) { Player.toggleShuffle() }
    WindTap(Icons.Rounded.SkipPrevious, "Previous", -5.0, 42.dp, 52.dp) { Player.skipPrevious() }
    WhitePlay(64.dp)
    WindTap(Icons.Rounded.SkipNext, "Next", 5.0, 42.dp, 52.dp) { Player.next() }
    if (long) IconTap(Icons.Rounded.Forward30, "Forward 30 seconds", size = 26.dp) { Player.seek((Player.position + 30).coerceAtMost(Player.length - 1)) } else
    IconTap(Icons.Rounded.Bedtime, "Sleep timer", if (Player.sleeps) Look.accent else Color.White) { Ui.sleeping = true }
}

@Composable
fun WhitePlay(size: Dp) = Box(Modifier.size(size).clip(CircleShape).background(Color.White).clickable { Player.toggle() }, Alignment.Center) {
    if (Player.starting != null) CircularProgressIndicator(Modifier.size(size * 0.4f), Color.Black, 3.dp)
    else Icon(if (Player.playing) Icons.Rounded.Pause else Icons.Rounded.PlayArrow, if (Player.playing) "Pause" else "Play", Modifier.size(size * 0.6f), Color.Black)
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
