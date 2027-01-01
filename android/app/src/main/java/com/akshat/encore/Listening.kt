package com.akshat.encore

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import java.time.temporal.WeekFields
import java.util.Locale
import kotlin.math.roundToInt
import kotlin.random.Random

fun named(month: String): String = LocalDate.parse("$month-01").format(java.time.format.DateTimeFormatter.ofPattern("MMMM yyyy"))

/** What listening adds up to, with the iPhone app's own rules (`ListeningStats` and beside it in MusicCore). */
object Listening {
    private val zone: ZoneId get() = ZoneId.systemDefault()
    fun day(at: Instant): LocalDate = at.atZone(zone).toLocalDate()
    private fun start(day: LocalDate) = day.atStartOfDay(zone).toInstant()
    fun minutes(plays: List<Play>) = (plays.sumOf { it.item.duration ?: 210.0 } / 60).roundToInt()
    fun plays(count: Int) = if (count == 1) "1 play" else "$count plays"
    fun grouped(number: Int): String = String.format(Locale.US, "%,d", number)

    fun byArtist(plays: List<Play>): List<Pair<String, List<Play>>> =
        plays.filter { Rules.mainArtist(it.item).isNotEmpty() }.groupBy { Item.plain(Rules.mainArtist(it.item)) }.values.map { Rules.mainArtist(it.first().item) to it }.sortedByDescending { it.second.size }

    data class Stats(val days: Int, val plays: List<Play>, val streak: Int) {
        val songs = Mixes.counted(plays).take(50)
        val artists = byArtist(plays).take(25)
        val albums = plays.filter { it.item.album.isNotEmpty() }.groupBy { it.item.albumId ?: Item.plain("${it.item.album}|${Rules.mainArtist(it.item)}") }.values.map { it.first().item to it.size }.sortedByDescending { it.second }.take(10)
        val sources = plays.mapNotNull { it.from?.trim()?.ifEmpty { null } }.groupingBy { it }.eachCount().toList().sortedByDescending { it.second }.take(5)
        val minutes = minutes(plays)
        val hours = IntArray(24).also { for (play in plays) it[play.at.atZone(zone).hour]++ }
        val weekdays = IntArray(7).also { for (play in plays) it[day(play.at).dayOfWeek.value - 1]++ }
        val share: Int? = artists.firstOrNull()?.takeIf { plays.size >= 10 }?.let { it.second.size * 100 / plays.size }
        val bars: List<Pair<LocalDate, Int>> = plays.groupBy { day(it.at) }.let { each -> (days - 1 downTo 0).map { back -> LocalDate.now().minusDays(back.toLong()).let { it to minutes(each[it] ?: emptyList()) } } }
    }

    fun stats(history: List<Play>, days: Int): Stats = start(LocalDate.now().minusDays(days - 1L)).let { from -> Stats(days, history.filter { it.at >= from }, streak(history)) }

    fun streak(history: List<Play>, today: LocalDate = LocalDate.now()): Int {
        val played = history.map { day(it.at) }.toSet()
        val from = if (today in played) today else today.minusDays(1)
        return generateSequence(from) { it.minusDays(1) }.takeWhile { it in played }.count()
    }

    /** Every month kept: the ones past, the plays still in the history, and Spotify's where this app has none. */
    fun months(): List<Month> {
        val live = Store.history.groupBy { Month.key(it.at) }.map { (month, plays) -> Month.of(month, plays) }
        val own = (Store.months + live).groupBy { it.month }.map { (_, same) -> same.reduce { one, other -> one.merge(other) } }
        return (own + Store.spotifyMonths).groupBy { it.month }.map { (_, same) -> same.reduce { one, other -> one.merge(other) } }.sortedByDescending { it.month }
    }

    fun sum(months: List<Month>): Month = months.fold(Month("0000-00")) { all, one -> all.merge(one.copy(days = null)) }

    /** Seconds listened a day, for the weeks of the calendar. */
    fun calendar(history: List<Play>, today: LocalDate = LocalDate.now()): List<List<Pair<LocalDate, Int>>> {
        val first = WeekFields.of(Locale.getDefault()).firstDayOfWeek
        val from = today.minusDays((today.dayOfWeek.value - first.value + 7) % 7 + 12 * 7L)
        val each = history.groupBy { day(it.at) }
        return (0L until 13).map { week -> (0L until 7).map { from.plusDays(week * 7 + it) }.filter { it <= today }.map { it to minutes(each[it] ?: emptyList()) } }
    }

    private fun earlier(history: List<Play>, days: Int): Pair<List<Play>, List<Play>> = start(LocalDate.now().minusDays(days - 1L)).let { from -> history.partition { it.at >= from } }

    /** Songs first heard in these days; none until there is something from before them. */
    fun newSongs(history: List<Play>, days: Int): List<Pair<Item, Int>> {
        val (now, before) = earlier(history, days)
        val known = (before.map { it.item.videoId } + (Store.months + Store.spotifyMonths).flatMap { month -> month.songs.map { it.first.videoId } }).toSet()
        return if (known.isEmpty()) emptyList() else Mixes.counted(now.filter { it.item.videoId !in known })
    }

    fun newArtists(history: List<Play>, days: Int): List<Pair<String, List<Play>>> {
        val (now, before) = earlier(history, days)
        val known = (before.map { Rules.mainArtist(it.item) } + (Store.months + Store.spotifyMonths).flatMap { month -> month.artists.map { it.first } + month.songs.map { Rules.mainArtist(it.first) } }).map { Item.plain(it) }.toSet()
        return if (known.isEmpty()) emptyList() else byArtist(now).filter { Item.plain(it.first) !in known }
    }

    /** The last seven days against the seven before. */
    data class Week(val minutes: Int, val before: Int, val song: Pair<Item, Int>?, val artist: String?, val newArtists: List<String>, val newSongs: Int, val streak: Int) { val change: Int? get() = change(minutes.toDouble(), before.toDouble()) }
    fun week(history: List<Play>): Week? {
        val (plays, earlier) = earlier(history, 7)
        if (plays.isEmpty()) return null
        val last = start(LocalDate.now().minusDays(13)); val known = earlier.mapNotNull { it.item.videoId }.toSet(); val names = earlier.map { it.item.artist.trim() }.toSet()
        return Week(minutes(plays), minutes(earlier.filter { it.at >= last }), Mixes.counted(plays).firstOrNull(), byArtist(plays).firstOrNull()?.first,
            plays.reversed().map { it.item.artist.trim() }.filter { it.isNotEmpty() && it !in names }.distinct(), if (known.isEmpty()) 0 else plays.mapNotNull { it.item.videoId }.toSet().count { it !in known }, streak(history))
    }

    /** In percent; none when there was nothing before. */
    fun change(now: Double, before: Double): Int? = if (before <= 0) null else ((now - before) / before * 100).roundToInt()
    fun arrow(change: Int) = if (change >= 0) "▲ $change%" else "▼ ${-change}%"
    /** A month's listening against the month before it. */
    fun change(month: Month, months: List<Month>): Int? { val before = month.date.minusMonths(1).toString().take(7); return months.firstOrNull { it.month == before }?.let { change(month.seconds, it.seconds) } }

    fun skipRate(skips: List<Play>, history: List<Play>, days: Int): Int? {
        val from = Mixes.ago(days.toLong()); val skipped = skips.count { it.at >= from }; val all = skipped + history.count { it.at >= from }
        return if (all < 20) null else (skipped * 100.0 / all).roundToInt()
    }

    /** [song] when it is about one. */
    data class Milestone(val title: String, val month: String, val kind: String = "minutes", val song: Item? = null)
    fun milestones(months: List<Month>): List<Milestone> {
        var seconds = 0.0; val artists = HashMap<String, Pair<String, Int>>(); val songs = HashMap<String, Int>()
        val found = mutableListOf<List<Milestone>>()
        for (month in months.filter { it.plays > 0 }.sortedBy { it.month }) {
            val before = (seconds / 60).toInt(); seconds += month.seconds
            val passed = listOf(1000, 5000, 10_000, 25_000, 50_000, 100_000, 250_000).reversed().filter { before < it && (seconds / 60).toInt() >= it }.map { Milestone("${grouped(it)} minutes", month.month) }.toMutableList()
            val some = mutableListOf<Pair<Int, String>>()
            for ((name, plays) in month.artists) {
                val key = Item.plain(name); val (first, old) = artists[key] ?: (name to 0)
                artists[key] = first to old + plays
                for (step in listOf(50, 100, 250, 500, 1000, 2500)) if (old < step && old + plays >= step) some += step to first
            }
            passed += some.sortedByDescending { it.first }.map { Milestone("${grouped(it.first)} plays of ${it.second}", month.month, "artist") }
            val sung = mutableListOf<Pair<Int, Item>>()
            for ((song, plays) in month.songs) {
                val old = songs[song.id] ?: 0
                songs[song.id] = old + plays
                for (step in listOf(25, 50, 100, 250, 500)) if (old < step && old + plays >= step) sung += step to song
            }
            passed += sung.sortedByDescending { it.first }.map { Milestone("${grouped(it.first)} plays of ${it.second.title}", month.month, "song", it.second) }
            found += passed
        }
        return found.asReversed().flatten()
    }

    fun receipt(period: String, songs: List<Pair<Item, Int>>, plays: Int, minutes: Int): String {
        val rule = "-".repeat(28)
        return (listOf("LISTENING RECEIPT", period.uppercase(), rule) + songs.take(10).flatMapIndexed { at, (song, count) -> listOf("%02d %s".format(at + 1, listOf(song.title, song.artist).filter { it.isNotEmpty() }.joinToString(" - ")), "   x$count") } +
            listOf(rule, "PLAYS $plays", "MINUTES $minutes", "THANK YOU FOR LISTENING")).joinToString("\n")
    }

    data class Question(val prompt: String, val choices: List<String>, val answer: String, val fact: String)
    fun quiz(stats: Stats, random: Random = Random): List<Question> {
        val period = "${stats.days} days"; val found = mutableListOf<Question>()
        fun top(prompt: String, entries: List<Pair<String, Int>>) {
            if (entries.size < 4 || entries[0].second <= entries[1].second || entries.take(4).map { it.first }.distinct().size < 4) return
            found += Question(prompt, entries.take(4).map { it.first }.shuffled(random), entries[0].first, "${entries[0].first}: ${plays(entries[0].second)}.")
        }
        fun label(title: String, artist: String) = if (artist.isEmpty()) title else "$title · $artist"
        val songs = stats.songs.map { label(it.first.title, it.first.artist) to it.second }
        top("Which song did you play most in the last $period?", songs)
        top("Who was your top artist in the last $period?", stats.artists.map { it.first to it.second.size })
        val pool = songs.drop(1).take(12)
        pool.flatMapIndexed { at, one -> pool.drop(at + 1).filter { one.second > it.second && one.first != it.first }.map { one to it } }.randomOrNull(random)?.let { (more, less) ->
            found += Question("Which did you play more?", listOf(more.first, less.first).shuffled(random), more.first, "${more.first}: ${plays(more.second)}; ${less.first}: ${plays(less.second)}.")
        }
        top("Which album did you play most in the last $period?", stats.albums.map { label(it.first.album, it.first.artist) to it.second })
        if (stats.minutes >= 30) {
            fun tens(value: Double) = maxOf(10, (value / 10).roundToInt() * 10)
            val right = tens(stats.minutes.toDouble()); val numbers = listOf(right, tens(right * 0.5), tens(right * 1.5), tens(right * 2.0))
            if (numbers.distinct().size == 4) found += Question("About how many minutes did you listen in the last $period?", numbers.shuffled(random).map { "$it minutes" }, "$right minutes", "${stats.minutes} minutes over ${plays(stats.plays.size)}.")
        }
        return if (found.size < 3) emptyList() else found
    }

    /** Your own listening to an artist: all plays kept, the songs played most, since when. */
    data class Own(val plays: Int, val songs: List<Pair<Item, Int>>, val since: String?, val rank: Int?)
    fun own(name: String, id: String?): Own {
        val months = months(); val key = Item.plain(name)
        val each = months.map { month -> month.songs.filter { Rules.isBy(it.first, name, id) }.let { songs -> Triple(month, songs, maxOf(songs.sumOf { it.second }, month.artists.firstOrNull { Item.plain(it.first) == key }?.second ?: 0)) } }.filter { it.third > 0 }
        val songs = each.flatMap { it.second }.groupBy { it.first.id }.values.map { same -> same.first().first to same.sumOf { it.second } }.sortedByDescending { it.second }.take(10)
        val rank = byArtist(Store.history.filter { it.at >= Mixes.ago(30) }).indexOfFirst { Item.plain(it.first) == key }
        return Own(each.sumOf { it.third }, songs, each.lastOrNull()?.first?.month, (rank + 1).takeIf { it in 1..25 })
    }
}

/** Where a phone list was left, to carry on from. */
object Progress {
    private val prefs get() = Encore.app.getSharedPreferences("progress", 0)
    fun note(list: Item?, id: String?) {
        val key = list?.browseId?.takeIf { it.startsWith("phone:") } ?: return
        val songs = Mine.songs(key) ?: return
        val at = songs.indexOfFirst { it.videoId == id }
        if (at < 0) return
        prefs.edit().apply { if (at == 0 || at == songs.lastIndex) remove(key) else putString(key, id) }.apply()
    }
    fun of(list: Item?): String? = list?.browseId?.let { prefs.getString(it, null) }
}
