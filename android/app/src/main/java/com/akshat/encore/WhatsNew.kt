@file:OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)

package com.akshat.encore

import androidx.activity.compose.BackHandler
import androidx.compose.animation.*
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
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.*
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.*
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import kotlinx.coroutines.*

import org.json.JSONArray
import org.json.JSONObject

/** Which parts of Home, the side menu and so on show, and in which order. */
object ShownParts {
    private var turn by mutableIntStateOf(0)
    private fun list(key: String): List<String> { turn; return Encore.prefs.getString(key, null)?.split("|")?.filter { it.isNotEmpty() } ?: emptyList() }
    private fun put(key: String, all: Iterable<String>) { Encore.prefs.edit().putString(key, all.joinToString("|")).apply(); turn++ }
    fun hidden(place: String): Set<String> = list("hidden:$place").toSet()
    fun toggle(place: String, part: String) = put("hidden:$place", hidden(place).let { if (part in it) it - part else it + part })
    fun ordered(place: String, all: List<String>): List<String> = list("order:$place").filter { it in all }.let { kept -> kept + all.filter { it !in kept } }
    fun shown(place: String, all: List<String>) = hidden(place).let { off -> ordered(place, all).filter { it !in off } }
    fun move(place: String, all: List<String>, part: String, by: Int) {
        val now = ordered(place, all).toMutableList(); val at = now.indexOf(part)
        if (at + by !in now.indices) return
        now.add(at + by, now.removeAt(at)); put("order:$place", now)
    }
    fun showAll(place: String) = put("hidden:$place", emptyList())
    fun isOrdered(place: String) = list("order:$place").isNotEmpty()
    fun resetOrder(place: String) = put("order:$place", emptyList())
}

/** New albums and singles by followed artists, looked for once a day. */
object WhatsNew {
    var releases by mutableStateOf(emptyList<Item>()); private set
    private var seen by mutableStateOf(emptySet<String>())
    val unseen: Int get() = releases.count { it.id !in seen }
    fun isNew(item: Item) = item.id !in seen
    private val prefs get() = Encore.app.getSharedPreferences("releases", 0)

    init {
        releases = runCatching { JSONObject(prefs.getString("all", "{}")!!).items("items") }.getOrDefault(emptyList())
        seen = prefs.getStringSet("seen", emptySet())!!
    }

    suspend fun refresh(now: Boolean = false) {
        val key = LocalDate.now().toString() + Store.followed.map { it.browseId }.hashCode()
        if (Store.followed.isEmpty()) { releases = emptyList(); return }
        if (!now && prefs.getString("day", null) == key) return
        val year = LocalDate.now().year
        val found = mutableListOf<Pair<Int, Item>>()
        for (artist in Store.followed.filter { it.browseId != null }.take(60)) {
            val page = runCatching { Music.artist(artist.browseId!!) }.getOrNull() ?: continue
            for (item in page.shelves.filter { !it.rows }.flatMap { it.items }.filter { it.kind == Kind.album }) {
                val out = Regex("\\b(20\\d\\d)\\b").findAll(item.subtitle).lastOrNull()?.value?.toInt() ?: continue
                if (out >= year - 1) found += out to item.copy(artist = item.artist.ifEmpty { artist.title }, subtitle = "${artist.title} • ${item.subtitle}")
            }
        }
        if (found.isEmpty()) return
        // Newest years first; ones not seen before at the front of their year.
        val old = releases.map { it.id }.toSet(); val first = prefs.getString("all", null) == null
        releases = found.distinctBy { it.second.id }.sortedWith(compareBy({ -it.first }, { it.second.id in old })).map { it.second }.take(100)
        prefs.edit().putString("all", JSONObject().put("items", releases.json()).toString()).putString("day", key).apply()
        if (first) markSeen()
    }

    fun markSeen() { seen = releases.map { it.id }.toSet(); prefs.edit().putStringSet("seen", seen).apply() }
}

@Composable
fun NewPage() = Titled("What's new") {
    var fresh by remember { mutableStateOf(emptySet<String>()) }
    val looked = load(Store.followed.size, Downloads.offline) { if (!Downloads.offline) WhatsNew.refresh(); true }
    LaunchedEffect(WhatsNew.releases) { WhatsNew.releases.filter { WhatsNew.isNew(it) }.map { it.id }.toSet().let { if (it.isNotEmpty()) fresh = it }; WhatsNew.markSeen() }
    val (new, earlier) = WhatsNew.releases.partition { it.id in fresh }
    Scrolled {
        item { Words("Albums and singles by the artists you follow.", 15, color = Look.dim, lines = 2, modifier = Modifier.padding(top = 4.dp, bottom = 8.dp)) }
        if (WhatsNew.releases.isEmpty()) item {
            when {
                Store.followed.isEmpty() -> Words("Follow an artist from their page, and their new music shows here.", 16, color = Look.dim, lines = 3, modifier = Modifier.padding(vertical = 30.dp))
                Downloads.offline -> Problem("New music needs a connection.", looked.again)
                looked.problem != null -> Problem("New music did not load.", looked.again)
                looked.value == null -> Loading()
                else -> Words("Nothing new from them lately.", 16, color = Look.dim, modifier = Modifier.padding(vertical = 30.dp))
            }
        }
        if (new.isNotEmpty()) { item { Header("New") }; items(new) { ItemRow(it) { Ui.openOrPlay(it) } }; if (earlier.isNotEmpty()) item { Header("Earlier") } }
        items(earlier) { ItemRow(it) { Ui.openOrPlay(it) } }
    }
}
