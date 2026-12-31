package com.akshat.encore

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

@Composable
fun Words(
    text: String, size: Int = 15, weight: FontWeight = FontWeight.Normal, color: Color = Color.White, lines: Int = 1, modifier: Modifier = Modifier,
) = Text(text, modifier, color, size.sp, fontWeight = weight, maxLines = lines, overflow = TextOverflow.Ellipsis, lineHeight = (size * 1.3).sp)

/** A tap without Android's ripple, dimming as the iPhone app's buttons do. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun Modifier.tap(hold: (() -> Unit)? = null, label: String? = null, action: () -> Unit): Modifier {
    val source = remember { MutableInteractionSource() }
    return this.combinedClickable(source, androidx.compose.foundation.LocalIndication.current, onClickLabel = label, onLongClick = hold, onClick = action)
}

@Composable
fun IconTap(icon: ImageVector, label: String, tint: Color = Color.White, size: Dp = 24.dp, box: Dp = 44.dp, action: () -> Unit) {
    Box(Modifier.size(box).clip(CircleShape).clickable(onClick = action), Alignment.Center) { Icon(icon, label, Modifier.size(size), tint) }
}

@Composable
fun Cover(url: String?, size: Dp, corner: Dp = 4.dp, round: Boolean = false, modifier: Modifier = Modifier) {
    val pixels = with(LocalDensity.current) { ((size.toPx().toInt() + 63) / 64 * 64).coerceAtLeast(64) }
    val sized = remember(url, pixels) { url?.replace(Regex("=w\\d+-h\\d+"), "=w$pixels-h$pixels") }
    var picture by remember(sized) { mutableStateOf(Pictures.ready(sized, pixels)) }
    LaunchedEffect(sized) { if (sized != null && picture == null) picture = Pictures.load(sized, pixels) }
    Box(modifier.size(size).clip(if (round) CircleShape else RoundedCornerShape(corner)).background(Look.raised), Alignment.Center) {
        val ready = picture
        if (ready != null) Image(remember(ready) { ready.asImageBitmap() }, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
        else Icon(Icons.Rounded.MusicNote, null, Modifier.size(size * 0.4f), Look.dim)
    }
}

/** An item's cover: Liked songs' heart, a phone playlist's four covers, or its own. */
@Composable
fun ItemCover(item: Item, size: Dp, corner: Dp = 4.dp) {
    val list = Store.ofList(item.browseId)
    when {
        item.browseId == Store.LIKED -> Box(
            Modifier.size(size).clip(RoundedCornerShape(corner)).background(Brush.linearGradient(listOf(Color(0xFF4A3DC4), Color(0xFF36D3B0)))), Alignment.Center,
        ) { Icon(Icons.Rounded.Favorite, null, Modifier.size(size * 0.42f), Color.White) }
        list != null -> ListCover(list, size, corner)
        else -> Cover(item.thumbnail, size, corner, item.kind == Kind.artist)
    }
}

@Composable
fun ListCover(list: Playlist, size: Dp, corner: Dp = 4.dp) {
    val own = remember(list.cover) {
        list.cover?.let { text -> runCatching { android.util.Base64.decode(text, 0).let { android.graphics.BitmapFactory.decodeByteArray(it, 0, it.size) } }.getOrNull() }
    }
    val covers = list.items.mapNotNull { it.thumbnail }.distinct().take(4)
    when {
        own != null -> Image(remember(own) { own.asImageBitmap() }, null, Modifier.size(size).clip(RoundedCornerShape(corner)), contentScale = ContentScale.Crop)
        covers.size == 4 -> Column(Modifier.size(size).clip(RoundedCornerShape(corner))) {
            for (row in covers.chunked(2)) Row { for (cover in row) Cover(cover, size / 2, 0.dp) }
        }
        else -> Cover(covers.firstOrNull(), size, corner)
    }
}

@Composable
fun Header(title: String, action: String? = null, run: () -> Unit = {}) {
    Row(Modifier.fillMaxWidth().padding(top = 28.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Words(title, 20, FontWeight.Bold, lines = 2, modifier = Modifier.weight(1f))
        if (action != null) Words(action, 13, FontWeight.Bold, Look.dim, modifier = Modifier.tap(action = run).padding(vertical = 8.dp))
    }
}

/** A sideways shelf from edge to edge, inside pages with a 16 dp margin. */
@Composable
fun <T> Side(items: List<T>, gap: Dp = 12.dp, card: @Composable (T) -> Unit) {
    // Wider than its page by the margins, so covers slide to the screen's edges.
    LazyRow(
        Modifier.wide(), contentPadding = PaddingValues(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(gap),
    ) { items(items) { card(it) } }
}

fun Modifier.wide(): Modifier = this.then(object : androidx.compose.ui.layout.LayoutModifier {
    override fun androidx.compose.ui.layout.MeasureScope.measure(
        measurable: androidx.compose.ui.layout.Measurable, constraints: androidx.compose.ui.unit.Constraints,
    ): androidx.compose.ui.layout.MeasureResult {
        val extra = 32.dp.roundToPx()
        val placed = measurable.measure(constraints.copy(minWidth = constraints.maxWidth + extra, maxWidth = constraints.maxWidth + extra))
        return layout(constraints.maxWidth, placed.height) { placed.place(-extra / 2, 0) }
    }
})

@Composable
fun Pill(title: String, picked: Boolean, action: () -> Unit) {
    Box(
        Modifier.height(32.dp).clip(CircleShape).background(if (picked) Look.accent else Look.chip).clickable(onClick = action).padding(horizontal = 13.dp),
        Alignment.Center,
    ) { Words(title, 13, FontWeight.Medium, if (picked) Color.Black else Color.White) }
}

@Composable
fun ExplicitMark() = Box(Modifier.padding(end = 5.dp).background(Color(0x99FFFFFF), RoundedCornerShape(2.dp)).padding(horizontal = 4.dp)) {
    Words("E", 9, FontWeight.Bold, Color.Black)
}

fun isNow(item: Item) = item.videoId != null && item.isTrack && Player.now?.videoId == item.videoId || !item.isTrack && Player.fromList?.listKey == item.listKey

/** A song, list or artist as a row; the dots or a long press open its options. */
@Composable
fun ItemRow(item: Item, cover: Boolean = true, number: Int? = null, more: Boolean = true, trailing: @Composable () -> Unit = {}, action: () -> Unit) {
    val now = isNow(item)
    Row(
        Modifier.fillMaxWidth().tap(hold = { Ui.options = item }, action = action).padding(vertical = 6.dp).then(if (Downloads.offline && item.isTrack && !Downloads.contains(item.videoId)) Modifier.alpha(0.4f) else Modifier), verticalAlignment = Alignment.CenterVertically,
    ) {
        if (number != null) Words("$number", 14, color = Look.dim, modifier = Modifier.width(30.dp))
        if (cover) { ItemCover(item, 48.dp); Spacer(Modifier.width(12.dp)) }
        Column(Modifier.weight(1f)) {
            Words(item.title, 15, color = if (now) Look.accent else Color.White)
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (item.isTrack && Downloads.contains(item.videoId)) Icon(Icons.Rounded.DownloadDone, "Downloaded", Modifier.padding(end = 4.dp).size(14.dp), Look.accent)
                if (item.explicit) ExplicitMark()
                val line = if (item.isTrack) item.artist.ifEmpty { item.subtitle } else item.subtitle.ifEmpty { kindName(item) }
                Words(line, 13, color = Look.dim)
            }
        }
        trailing()
        if (more) IconTap(Icons.Rounded.MoreHoriz, "More for ${item.title}", Look.dim, 20.dp) { Ui.options = item }
    }
}

fun kindName(item: Item) = item.kind.name.replaceFirstChar { it.uppercase() }

@Composable
fun ItemCard(item: Item, size: Dp = 143.dp, line: Boolean = true, action: () -> Unit) {
    Column(Modifier.width(size).tap(hold = { Ui.options = item }, action = action)) {
        ItemCover(item, size)
        Words(item.title, 13, FontWeight.Bold, if (isNow(item)) Look.accent else Color.White, modifier = Modifier.padding(top = 8.dp))
        if (line) Words(item.subtitle.ifEmpty { item.artist }, 13, color = Look.dim, lines = 2, modifier = Modifier.padding(top = 2.dp))
    }
}

/** One of YouTube Music's shelves. */
@Composable
fun ShelfPart(shelf: Shelf) {
    if (shelf.strapline != null && shelf.picture != null) Row(Modifier.padding(top = 32.dp, bottom = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Cover(shelf.picture, 48.dp, round = true)
        Column(Modifier.padding(start = 12.dp)) {
            Words(shelf.strapline.lowercase().replaceFirstChar { it.uppercase() }, 13, color = Look.dim)
            Words(shelf.title, 20, FontWeight.Bold)
        }
    } else if (shelf.rows) Header(shelf.title, "Play all") { Player.play(shelf.items, 0, shelf.title) }
    else Header(shelf.title, if (shelf.more != null) "Show all" else null) { Ui.openAll(shelf) }
    if (shelf.rows) {
        shelf.items.take(4).forEachIndexed { index, item -> ItemRow(item) { if (item.isTrack) Player.play(shelf.items, index, shelf.title) else Ui.openOrPlay(item) } }
        if (shelf.items.size > 4) Words("Show all", 13, FontWeight.Bold, Look.dim, modifier = Modifier.tap { Ui.openAll(shelf) }.padding(vertical = 10.dp))
    } else Side(shelf.items) { item -> ItemCard(item) { Ui.openOrPlay(item) } }
}

/** A flat browse tile with a tilted cover, as in Search. */
@Composable
fun Tile(title: String, brush: Brush, height: Dp, coverSide: Dp, cover: String?, modifier: Modifier, hold: (() -> Unit)? = null, action: () -> Unit) {
    Box(modifier.height(height).clip(RoundedCornerShape(6.dp)).background(brush).tap(hold = hold, action = action)) {
        Words(title, 16, FontWeight.Bold, lines = 2, modifier = Modifier.padding(start = 12.dp, top = 10.dp, end = if (cover == null) 12.dp else coverSide * 0.8f))
        if (cover != null) Box(Modifier.align(Alignment.BottomEnd).offset(coverSide * 0.2f, coverSide * 0.06f).rotate(22f).shadow(6.dp)) { Cover(cover, coverSide) }
    }
}

@Composable
fun Loading() = Box(Modifier.fillMaxWidth().padding(vertical = 60.dp), Alignment.Center) { CircularProgressIndicator(Modifier.size(28.dp), Look.accent, 3.dp) }

@Composable
fun Problem(text: String, again: () -> Unit) = Column(Modifier.fillMaxWidth().padding(vertical = 40.dp), horizontalAlignment = Alignment.CenterHorizontally) {
    Words(text, 14, color = Look.dim, lines = 4)
    Spacer(Modifier.height(14.dp))
    Solid("Try again", again)
}

@Composable
fun Solid(title: String, action: () -> Unit) =
    Box(Modifier.clip(CircleShape).background(Look.accent).clickable(onClick = action).padding(horizontal = 20.dp, vertical = 10.dp)) { Words(title, 14, FontWeight.Bold, Color.Black) }

/** Something loaded for a page: null while it loads. */
class Loaded<T>(val value: T?, val problem: String?, val again: () -> Unit)

@Composable
fun <T> load(vararg keys: Any?, work: suspend () -> T): Loaded<T> {
    var turn by remember { mutableIntStateOf(0) }
    var value by remember(*keys) { mutableStateOf<T?>(null) }
    var problem by remember(*keys) { mutableStateOf<String?>(null) }
    LaunchedEffect(Page.recovered) { if (problem != null) turn++ }
    LaunchedEffect(*keys, turn) {
        problem = null
        try { value = work() } catch (stopped: kotlinx.coroutines.CancellationException) {
            if (stopped is kotlinx.coroutines.TimeoutCancellationException) problem = "YouTube Music did not answer." else throw stopped
        } catch (failed: Exception) { problem = failed.message ?: "This did not load." }
    }
    return Loaded(value, problem) { if (Page.problem != null) Page.reload(); turn++ }
}

fun clock(seconds: Double): String {
    val all = seconds.toInt().coerceAtLeast(0)
    return if (all >= 3600) "%d:%02d:%02d".format(all / 3600, all / 60 % 60, all % 60) else "%d:%02d".format(all / 60, all % 60)
}
