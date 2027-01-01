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
            Column(Modifier.heightIn(min = (tall - 52.dp).coerceAtLeast(640.dp)).statusBarsPadding().padding(horizontal = 24.dp).then(close), verticalArrangement = Arrangement.SpaceBetween) {
                Row(Modifier.fillMaxWidth().height(48.dp), verticalAlignment = Alignment.CenterVertically) {
                    IconTap(Icons.Rounded.KeyboardArrowDown, "Close", size = 30.dp) { Ui.player = false }
                    Box(Modifier.weight(1f).tap { Player.fromList?.let { Ui.openOrPlay(it) } }, Alignment.Center) { Words(Player.from?.takeIf { Player.left == null } ?: if (Player.left != null) "Where you left off" else "YouTube Music", 13, FontWeight.Bold) }
                    IconTap(Icons.Rounded.MoreHoriz, "More") { Ui.optionsOf(song, "player") }
                }
                Artwork(song)
                Column {
                    Row(Modifier.padding(top = 20.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Words(song.title, 24, FontWeight.Bold, modifier = Modifier.basicMarquee().tap { song.albumId?.let { Ui.open(Route.List(Item(Kind.album, song.album, artist = song.artist, browseId = it))) } })
                            Words(if (Player.ad) "Skipping an ad…" else song.artist, 16, FontWeight.Medium, Color(0xBFFFFFFF), modifier = Modifier.tap { Ui.openArtist(song) }.padding(vertical = 3.dp))
                        }
                        SaveButton(song, Look.accent, 30.dp)
                    }
                    Scrubber()
                    Controls()
                    val context = LocalContext.current
                    Row(Modifier.fillMaxWidth().offset((-10).dp), verticalAlignment = Alignment.CenterVertically) {
                        IconTap(Icons.Rounded.Devices, "Choose where it plays", size = 21.dp) { pickOutput(context) }
                        Spacer(Modifier.weight(1f).widthIn(min = 20.dp))
                        Row(Modifier.offset(20.dp)) {
                            IconTap(Icons.Rounded.IosShare, "Share", size = 21.dp) { context.startActivity(Player.shareLink(song)) }
                            IconTap(Icons.AutoMirrored.Rounded.FormatListBulleted, "Open queue") { Ui.queue = true }
                        }
                    }
                    Column(Modifier.fillMaxWidth().padding(bottom = 12.dp), horizontalAlignment = Alignment.CenterHorizontally) { StatusLine(song); PartChip() }
                }
            }
            Column(Modifier.padding(horizontal = 16.dp), Arrangement.spacedBy(14.dp)) { LyricsCard(song, card); ArtistCard(song); RelatedCard(song) }
            Spacer(Modifier.navigationBarsPadding().height(24.dp))
        }
        val past = with(LocalDensity.current) { scroll.value > 520.dp.toPx() }
        AnimatedVisibility(past, enter = fadeIn(), exit = fadeOut()) { SlimBar(song, card) }
    }
}

/** Scrolled down to the cards: the song, saving and Play stay at the top, with how far it is under them. */
@Composable
private fun SlimBar(song: Item, card: Color) {
    var place by remember { mutableFloatStateOf(0f) }
    LaunchedEffect(song.id) { while (true) { place = if (Player.length > 0) (Player.position / Player.length).toFloat().coerceIn(0f, 1f) else 0f; delay(1000) } }
    Column(Modifier.fillMaxWidth().background(card).statusBarsPadding()) {
        Row(Modifier.padding(horizontal = 16.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) { Words(song.title, 15, FontWeight.Bold); Words(song.artist, 12, color = Look.onTile) }
            SaveButton(song, Look.accent, 26.dp)
            IconTap(if (Player.playing) Icons.Rounded.Pause else Icons.Rounded.PlayArrow, if (Player.playing) "Pause" else "Play", size = 30.dp) { Player.toggle() }
        }
        Box(Modifier.fillMaxWidth().height(2.dp).background(Color(0x33FFFFFF))) { Box(Modifier.fillMaxWidth(place).fillMaxHeight().background(Color.White)) }
    }
}

/** Shown only while a sleep timer or a private session is on. */
@Composable
private fun StatusLine(song: Item) {
    val sleep = Player.sleepAt?.let { "Sleep at " + java.text.DateFormat.getTimeInstance(java.text.DateFormat.SHORT).format(it) }
        ?: when { Player.sleepEnd -> "Sleep at the end of the list"; Player.sleepSongs == 1 -> "Sleep after this song"; Player.sleepSongs > 1 -> "Sleep after ${Player.sleepSongs} songs"; else -> null }
    val quiet = if (Extras.privateSession) "Private session" else if (Extras.keepsPrivate(song)) "Plays kept private" else null
    if (sleep == null && quiet == null) return
    Row(Modifier.padding(top = 4.dp).background(Look.chip, CircleShape).padding(horizontal = 12.dp, vertical = 5.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(if (sleep == null) Icons.Rounded.VisibilityOff else Icons.Rounded.Bedtime, null, Modifier.padding(end = 6.dp).size(14.dp)); Words(listOfNotNull(sleep, quiet).joinToString(" · "), 12, FontWeight.SemiBold)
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
            }.pointerInput(Unit) { detectTapGestures(onDoubleTap = { saveToLikes(newest); heart = true; scope.launch { delay(650); heart = false } }) },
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
                Extras.part?.takeIf { length > 0 }?.let { mark -> drawLine(Look.accent, Offset(size.width * (mark.start / length).toFloat(), y), Offset(size.width * ((mark.end ?: place).coerceAtLeast(mark.start) / length).toFloat(), y), thick * 2.4f, StrokeCap.Round) }
                drawLine(Color.White, Offset(0f, y), Offset(size.width * part, y), thick, StrokeCap.Round)
                drawCircle(Color.White, if (held != null) 8.dp.toPx() else 5.dp.toPx(), Offset(size.width * part, y))
            },
    )
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
        val shown = held?.let { it * length } ?: place
        Words(clock(shown), 12, color = Color(0xA6FFFFFF))
        // Long mixes and talks: back 15 s or on 30 s.
        if (length >= 1200 && !Player.ad) Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            IconTap(Icons.Rounded.Replay, "Back 15 seconds", size = 22.dp) { Player.seek((Player.position - 15).coerceAtLeast(0.0)) }
            IconTap(Icons.Rounded.Forward30, "Forward 30 seconds", size = 22.dp) { Player.seek((Player.position + 30).coerceAtMost(Player.length - 1)) }
        }
        Words("-" + clock(length - shown), 12, color = Color(0xA6FFFFFF))
    }
}

@Composable
private fun Controls() = Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
    IconTap(Icons.Rounded.Shuffle, "Shuffle", if (Player.shuffled) Look.accent else Color.White, 26.dp) { Player.toggleShuffle() }
    WindTap(Icons.Rounded.SkipPrevious, "Previous", -5.0, 42.dp, 52.dp) { Player.skipPrevious() }
    WhitePlay(64.dp)
    WindTap(Icons.Rounded.SkipNext, "Next", 5.0, 42.dp, 52.dp) { Player.next() }
    IconTap(Icons.Rounded.Bedtime, "Sleep timer", if (Player.sleeps) Look.accent else Color.White) { Ui.sleeping = true }
}

@Composable
fun WhitePlay(size: Dp) = Box(Modifier.size(size).clip(CircleShape).background(Color.White).clickable { Player.toggle() }, Alignment.Center) {
    if (Player.starting != null) CircularProgressIndicator(Modifier.size(size * 0.4f), Color.Black, 3.dp)
    else Icon(if (Player.playing) Icons.Rounded.Pause else Icons.Rounded.PlayArrow, if (Player.playing) "Pause" else "Play", Modifier.size(size * 0.6f), Color.Black)
}
