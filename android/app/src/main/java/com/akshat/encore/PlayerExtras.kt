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

/** Cards and pages around the player: what the song leads to, car mode, a code to scan. */
@Composable
fun ExploreCard(song: Item) {
    val covers = load(song.id) { delay(1200); Music.related(song.videoId ?: return@load emptyList()) }
    val shelves = covers.value ?: return
    if (shelves.isEmpty()) return
    val artist = Rules.mainArtist(song)
    Column(Modifier.padding(horizontal = 16.dp).padding(top = 8.dp)) {
        Header(if (artist.isEmpty()) "Explore" else "Explore $artist")
        val cards = listOf(
            Triple("Songs by $artist", song.thumbnail) { Ui.openArtist(song) },
            Triple("Similar to $artist", shelves.flatMap { it.items }.firstOrNull { it.kind == Kind.artist }?.thumbnail) { Ui.open(Route.All(shelves.firstOrNull { shelf -> shelf.items.firstOrNull()?.kind == Kind.artist } ?: shelves.first())) },
            Triple("Songs like this", shelves.flatMap { it.items }.firstOrNull { it.isTrack }?.thumbnail) { Player.play(song) },
        )
        Side(cards) { (title, cover, go) ->
            Box(Modifier.size(136.dp, 200.dp).clip(RoundedCornerShape(10.dp)).background(Look.surface).tap { go() }) {
                Cover(cover, 200.dp, 0.dp); Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0.3f to Color.Transparent, 1f to Color(0xD9000000))))
                Words(title, 14, FontWeight.Bold, lines = 3, modifier = Modifier.align(Alignment.BottomStart).padding(12.dp))
            }
        }
        for (shelf in shelves.filter { shelf -> shelf.items.isNotEmpty() }.take(3)) ShelfPart(shelf.copy(items = shelf.items.take(12)))
    }
}

/** Repeating a part of the song: the second end is set here. */
@Composable
fun PartChip() {
    val part = Extras.part ?: return
    Row(Modifier.padding(top = 8.dp).background(Look.chip, CircleShape).padding(start = 14.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Words(if (part.end == null) "Part from ${clock(part.start)}" else "Repeating ${clock(part.start)} to ${clock(part.end)}", 13, FontWeight.SemiBold)
        if (part.end == null) Words("End here", 13, FontWeight.Bold, Look.accent, modifier = Modifier.tap { Extras.endPart() }.padding(10.dp))
        IconTap(Icons.Rounded.Close, "Stop repeating", size = 16.dp, box = 36.dp) { Extras.stopPart() }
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

/** Few, large controls for a phone in a holder. */
@Composable
fun CarMode() {
    StayAwake()
    val song = Player.now
    Column(Modifier.fillMaxSize().background(song?.let { Hues.card(hueOf(it.artwork(200), it.title)) } ?: Look.page).safeDrawingPadding().padding(24.dp), Arrangement.SpaceBetween, Alignment.CenterHorizontally) {
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) { Words("Car mode", 17, FontWeight.Bold); IconTap(Icons.Rounded.Close, "Leave car mode", size = 34.dp, box = 56.dp) { Ui.full = null } }
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Cover(song?.artwork(600), 220.dp, 10.dp)
            Words(song?.title ?: "Nothing playing", 30, FontWeight.Bold, lines = 2, modifier = Modifier.padding(top = 24.dp))
            Words(song?.artist ?: "", 22, color = Look.onTile)
        }
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
            IconTap(Icons.Rounded.SkipPrevious, "Previous", size = 64.dp, box = 92.dp) { Player.skipPrevious() }; WhitePlay(116.dp); IconTap(Icons.Rounded.SkipNext, "Next", size = 64.dp, box = 92.dp) { Player.next() }
        }
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceEvenly) {
            val liked = Store.isLiked(song?.videoId)
            IconTap(if (liked) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder, if (liked) "Unlike" else "Like", if (liked) Look.accent else Color.White, 44.dp, 76.dp) { song?.let { Store.setLiked(it, !liked) } }
            IconTap(Icons.Rounded.Shuffle, "Shuffle Liked songs", size = 44.dp, box = 76.dp) { Player.shuffle(Store.liked, "Liked songs", Store.likedList) }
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

@Composable
fun CodePage(item: Item) {
    val code = remember(item) { Code.of(Share.link(item)) }
    Column(Modifier.fillMaxSize().background(Look.page).safeDrawingPadding().padding(24.dp), Arrangement.Center, Alignment.CenterHorizontally) {
        Canvas(Modifier.fillMaxWidth().aspectRatio(1f).background(Color.White, RoundedCornerShape(16.dp)).padding(24.dp)) {
            val side = size.width / code.size
            for (y in code.indices) for (x in code.indices) if (code[y][x]) drawRect(Color.Black, Offset(x * side, y * side), androidx.compose.ui.geometry.Size(side + 0.5f, side + 0.5f))
        }
        Words(item.title, 20, FontWeight.Bold, lines = 2, modifier = Modifier.padding(top = 20.dp)); Words("Point another phone's camera at it", 14, color = Look.dim)
        Spacer(Modifier.height(20.dp)); Solid("Done") { Ui.full = null }
    }
}
