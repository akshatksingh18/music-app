package com.akshat.encore

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.PlaylistAdd
import androidx.compose.material.icons.automirrored.rounded.PlaylistPlay
import androidx.compose.material.icons.automirrored.rounded.QueueMusic
import androidx.compose.material.icons.rounded.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch

fun play(mix: Mixes.Mix) = if (mix.radio != null) Player.play(mix.radio, mix.title) else if (mix.shuffled) Player.shuffle(mix.items, mix.title) else Player.play(mix.items, 0, mix.title)

/** Keeps a list made on the phone as a playlist. */
@Composable
fun SaveAsPlaylist(name: String, items: List<Item>, title: String = "Save as playlist") = OptionRow(title, Icons.AutoMirrored.Rounded.PlaylistAdd, enabled = items.isNotEmpty()) {
    Store.create(name, items); Notice.show("Saved ${songs(items.size)} as $name")
}

@Composable
fun rememberMixes() = remember(Store.history, Store.liked, Suggest.discover, Store.hidden, Store.hiddenArtists, Store.snoozed) { Mixes.all(Store.history, Store.liked) }

/** A list made on the phone, as a poster: its own colour, its name and a tilted cover. */
@Composable
fun MixCard(mix: Mixes.Mix, size: Dp = 143.dp) {
    fun options() {
        Ui.sheet = {
            OptionHead(Item(Kind.playlist, mix.title, subtitle = mix.note ?: mix.subtitle, thumbnail = mix.items.firstOrNull()?.thumbnail))
            if (mix.title == "Discover") OptionRow("New picks", Icons.Rounded.Refresh) { Suggest.renew() }
            if (mix.radio != null) OptionRow("Play", Icons.Rounded.PlayArrow) { play(mix) }
            else {
                OptionRow("Play", Icons.Rounded.PlayArrow) { play(mix) }
                OptionRow("Shuffle", Icons.Rounded.Shuffle) { Player.shuffle(mix.items, mix.title) }
                OptionRow("Play next", Icons.AutoMirrored.Rounded.PlaylistPlay) { Player.playNext(mix.items) }
                OptionRow("Add to queue", Icons.AutoMirrored.Rounded.QueueMusic) { Player.addToQueue(mix.items) }
                SaveAsPlaylist(mix.title, mix.items)
            }
        }
    }
    Column(Modifier.width(size).tap(hold = { options() }) { play(mix) }) {
        Box(Modifier.size(size).clip(RoundedCornerShape(6.dp)).background(Hues.tile(mix.hue))) {
            Box(Modifier.align(Alignment.BottomEnd).offset(16.dp, 14.dp).rotate(18f).shadow(7.dp)) { Cover(mix.items.firstOrNull()?.thumbnail, 84.dp, 5.dp) }
            Words(mix.title, 20, FontWeight.Bold, lines = 2, modifier = Modifier.padding(12.dp))
        }
        Words(mix.subtitle, 13, color = Look.dim, lines = 2, modifier = Modifier.padding(top = 8.dp))
    }
}

@Composable
fun MadeForYouPage() = Titled("Made for you") {
    val mixes = rememberMixes()
    if (mixes.isEmpty()) Nothing(Icons.Rounded.AutoAwesome, "Made for you", "Play and like some songs, and mixes made from them appear here.")
    else Scrolled {
        item { Spacer(Modifier.height(12.dp)) }
        items(mixes.chunked(2)) { row ->
            Row(Modifier.fillMaxWidth().padding(bottom = 24.dp)) { for (mix in row) Box(Modifier.weight(1f)) { MixCard(mix) }; if (row.size == 1) Spacer(Modifier.weight(1f)) }
        }
    }
}
