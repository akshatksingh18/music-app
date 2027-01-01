package com.akshat.encore

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import kotlin.math.abs
import kotlin.math.min
import kotlin.math.pow

/** Lists made on the phone from what was played, with the iPhone app's rules. */
object Mixes {
    data class Mix(val title: String, val subtitle: String, val hue: Double, val items: List<Item>, val radio: Item? = null, val shuffled: Boolean = false, val note: String? = null)

    fun ago(days: Long) = Instant.now().minus(days, ChronoUnit.DAYS)

    fun counted(plays: List<Play>): List<Pair<Item, Int>> =
        plays.groupBy { it.item.id }.map { (_, same) -> same.first().item to same.size }.sortedByDescending { it.second }

    fun topArtists(plays: List<Play>): List<Pair<String, List<Play>>> =
        plays.filter { it.item.artist.isNotEmpty() }.groupBy { it.item.artist }.toList().sortedByDescending { it.second.size }

    /** In the iPhone app's order; the artist mixes' colours take turns, so no two neighbours match. */
    fun all(history: List<Play>, liked: List<Item>): List<Mix> {
        val month = history.filter { it.at >= ago(30) }
        val mixes = mutableListOf<Mix>()
        val hour = Instant.now().atZone(ZoneId.systemDefault()).hour
        val nearby = counted(month.filter { play ->
            val apart = abs(play.at.atZone(ZoneId.systemDefault()).hour - hour)
            min(apart, 24 - apart) <= 2
        }).map { it.first }.take(40)
        if (nearby.size >= 5) {
            val name = when (hour) { in 5..11 -> "Morning mix"; in 12..16 -> "Afternoon mix"; in 17..21 -> "Evening mix"; else -> "Late night mix" }
            mixes += Mix(name, "What you play around this time", 205.0, nearby, shuffled = true)
        }
        val repeat = counted(month).filter { it.second >= 2 }.map { it.first }.take(30)
        if (repeat.size >= 3) mixes += Mix("On repeat", "${repeat.size} songs you play most", 345.0, repeat)
        val discover = Store.playable(Suggest.discover)
        if (discover.size >= 5) mixes += Mix("Discover", "${discover.size} songs new to you, this week", 150.0, discover, note = Suggest.basis)
        val finds = Store.playable(Listening.newSongs(history, 30).map { it.first })
        if (finds.size >= 5) mixes += Mix("New finds", "${songs(finds.size)} first heard in 30 days", 28.0, finds)
        val newest = if (liked.size > 25) Store.playable(liked.take(25)) else emptyList()
        if (newest.size >= 5) mixes += Mix("Recently liked", "Your ${newest.size} newest likes", 322.0, newest)
        val hues = listOf(192.0, 262.0, 8.0, 168.0, 285.0)
        topArtists(month).take(4).forEachIndexed { index, (artist, plays) ->
            val seed = counted(plays).first().first
            val radio = Item(Kind.playlist, "$artist mix", thumbnail = seed.thumbnail, videoId = seed.videoId, playlistId = "RDAMVM${seed.videoId}")
            mixes += Mix("$artist mix", "Starts with ${seed.title}", hues[index % hues.size], listOf(seed), radio)
        }
        val lately = history.filter { it.at >= ago(14) }.map { it.item.id }.toSet()
        val again = counted(history.filter { it.at < ago(14) && it.item.id !in lately }).map { it.first }.take(30)
        if (again.size >= 3) mixes += Mix("Rediscover", "Played before, not lately", 214.0, again, shuffled = true)
        val months = Listening.months()
        for (years in 1L..5L) {
            val then = months.firstOrNull { it.month == Month.key(Instant.now().atZone(ZoneId.systemDefault()).minusYears(years).toInstant()) } ?: continue
            val top = Store.playable(then.songs.map { it.first }.filter { it.videoId != null })
            if (top.size >= 5) mixes += Mix(if (years == 1L) "A year ago" else "$years years ago", "Your top songs, ${named(then.month)}", 45.0, top)
        }
        val recent = month.map { it.item.videoId }.toSet()
        val forgotten = Store.playable(liked.drop(20).filter { it.videoId !in recent }.shuffled(kotlin.random.Random(LocalDate.now().toEpochDay())).take(50))
        if (forgotten.size >= 5) mixes += Mix("Forgotten favourites", "Liked, not played lately", 300.0, forgotten)
        return mixes
    }

    /** Songs gone back to lately, recent plays weighing more; the ones kept there come first. */
    fun speedDial(history: List<Play>, kept: List<Item> = emptyList(), now: Instant = Instant.now()): List<Item> {
        val stays = kept.map { it.videoId }.toSet()
        val played = history.filter { it.at >= now.minus(30, ChronoUnit.DAYS) && it.item.videoId !in stays }.groupBy { it.item.id }.values.filter { it.size >= 2 }
            .sortedByDescending { plays -> plays.sumOf { 0.5.pow(ChronoUnit.SECONDS.between(it.at, now) / (7 * 86_400.0)) } }.map { it.first().item }
        return (kept + played).take(9)
    }

    /** A liked song a day, ones not played for two weeks first. */
    fun pickOfDay(liked: List<Item>, history: List<Play>, day: LocalDate = LocalDate.now()): Item? {
        val songs = liked.filter { it.videoId != null }.distinctBy { it.videoId }.sortedBy { it.videoId }
        if (songs.size < 5) return null
        val today = day.atStartOfDay(ZoneId.systemDefault()).toInstant()
        val recent = history.filter { it.at < today && it.at >= today.minus(14, ChronoUnit.DAYS) }.map { it.item.videoId }.toSet()
        val pool = songs.filter { it.videoId !in recent }.takeIf { it.size >= 2 } ?: songs
        var z = day.toEpochDay().toULong() + 0x9E3779B97F4A7C15uL
        z = (z xor (z shr 30)) * 0xBF58476D1CE4E5B9uL; z = (z xor (z shr 27)) * 0x94D049BB133111EBuL; z = z xor (z shr 31)
        return pool[(z % pool.size.toULong()).toInt()]
    }

    fun recent(history: List<Play>, count: Int): List<Item> = history.asSequence().map { it.item }.distinctBy { it.id }.take(count).toList()

    fun minutes(plays: List<Play>): Int = (plays.sumOf { it.item.duration ?: 210.0 } / 60).toInt()
}
