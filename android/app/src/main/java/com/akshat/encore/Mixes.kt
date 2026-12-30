package com.akshat.encore

import java.time.Instant
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import kotlin.math.abs
import kotlin.math.min

/** Lists made on the phone from what was played, with the iPhone app's rules. */
object Mixes {
    data class Mix(val title: String, val subtitle: String, val hue: Double, val items: List<Item>, val radio: Item? = null, val shuffled: Boolean = false)

    private fun ago(days: Long) = Instant.now().minus(days, ChronoUnit.DAYS)

    fun counted(plays: List<Play>): List<Pair<Item, Int>> =
        plays.groupBy { it.item.id }.map { (_, same) -> same.first().item to same.size }.sortedByDescending { it.second }

    fun topArtists(plays: List<Play>): List<Pair<String, List<Play>>> =
        plays.filter { it.item.artist.isNotEmpty() }.groupBy { it.item.artist }.toList().sortedByDescending { it.second.size }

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
        if (liked.size > 25) mixes += Mix("Recently liked", "Your 25 newest likes", 322.0, liked.take(25))
        val hues = listOf(192.0, 262.0, 8.0, 168.0)
        topArtists(month).take(4).forEachIndexed { index, (artist, plays) ->
            val seed = counted(plays).first().first
            val radio = Item(Kind.playlist, "$artist mix", thumbnail = seed.thumbnail, videoId = seed.videoId, playlistId = "RDAMVM${seed.videoId}")
            mixes += Mix("$artist mix", "Starts with ${seed.title}", hues[index], listOf(seed), radio)
        }
        val lately = history.filter { it.at >= ago(14) }.map { it.item.id }.toSet()
        val again = counted(history.filter { it.at < ago(14) && it.item.id !in lately }).map { it.first }.take(30)
        if (again.size >= 3) mixes += Mix("Rediscover", "Played before, not lately", 214.0, again, shuffled = true)
        return mixes
    }

    fun speedDial(history: List<Play>): List<Item> =
        counted(history.filter { it.at >= ago(30) }).filter { it.second >= 2 }.map { it.first }.take(9).let { it.take(it.size / 3 * 3) }

    fun recent(history: List<Play>, count: Int): List<Item> = history.asSequence().map { it.item }.distinctBy { it.id }.take(count).toList()

    fun minutes(plays: List<Play>): Int = (plays.sumOf { it.item.duration ?: 200.0 } / 60).toInt()
}
