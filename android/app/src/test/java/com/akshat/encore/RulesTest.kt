package com.akshat.encore

import java.time.Instant
import org.junit.Assert.*
import org.junit.Test

/** The library's rules: what the iPhone app's own tests expect of the same ones. */
class RulesTest {
    private fun song(id: String, title: String = id, artist: String = "Mira", seconds: Double? = 200.0) = Item(Kind.song, title, artist, artist, videoId = id, duration = seconds)
    private val now = Instant.parse("2026-06-15T12:00:00Z")
    private fun play(id: String, daysAgo: Long) = Play(song(id), now.minusSeconds(daysAgo * 86_400))

    @Test fun csvKeepsCommasQuotesAndLines() {
        val rows = Rules.rows("title,artist\n\"One, two\",\"The \"\"Band\"\"\"\n\"Two\nlines\",X\n")
        assertEquals(listOf("One, two", "The \"Band\""), rows[1])
        assertEquals("Two\nlines", rows[2][0])
        val back = Rules.csv(Rules.toCsv(listOf(song("abcdefghijk", "One, two", "A \"B\""))))
        assertEquals(listOf("One, two", "A \"B\""), listOf(back[0].title, back[0].artist))
    }

    @Test fun smartPlaylistFollowsItsRules() {
        val liked = listOf(song("a"), song("b", artist = "Noor"), song("c", seconds = 900.0))
        val history = listOf(play("a", 1), play("a", 2), play("b", 40))
        assertEquals(listOf("a"), Rules.songs(Smart(minimumPlays = 2), liked, emptyList(), history, emptyList(), now).map { it.videoId })
        assertEquals(listOf("b"), Rules.songs(Smart(artist = "Noor"), liked, emptyList(), history, emptyList(), now).map { it.videoId })
        assertFalse(Rules.songs(Smart(maximumMinutes = 10), liked, emptyList(), history, emptyList(), now).any { it.videoId == "c" })
        assertFalse(Rules.songs(Smart(notPlayedForDays = 30), liked, emptyList(), history, emptyList(), now).any { it.videoId == "a" })
    }

    @Test fun shuffleKeepsEverySong() {
        val songs = (1..40).map { song("s$it", artist = "Artist ${it % 4}") }
        assertEquals(songs.map { it.videoId }.toSet(), Rules.spread(songs).map { it.videoId }.toSet())
    }

    @Test fun linksGiveTheirVideo() {
        assertEquals("j8Xniwz3pmY", Rules.videoId("https://music.youtube.com/watch?v=j8Xniwz3pmY&list=RD"))
        assertEquals("j8Xniwz3pmY", Rules.videoId("https://youtu.be/j8Xniwz3pmY?t=10"))
        assertNull(Rules.videoId("https://example.com/watch?v=j8Xniwz3pmY"))
    }

    @Test fun syncWritesOnlyTheDifference() {
        val liked = listOf(song("a"), song("b"))
        assertEquals(listOf(Change.Like("c", false), Change.Like("b", true)), SyncRules.changes(liked, emptyList(), emptyList(), Mirror(likes = setOf("a", "c"))))
        assertTrue(SyncRules.changes(liked, emptyList(), emptyList(), Mirror(likes = setOf("a", "b"))).isEmpty())
    }

    /** The code is read back by its own rules: finder squares in three corners and a fixed size. */
    @Test fun codesAreSquareWithTheirCorners() {
        val code = Code.of("https://music.youtube.com/watch?v=j8Xniwz3pmY")
        assertTrue(code.all { it.size == code.size })
        val last = code.size - 7
        for ((y, x) in listOf(0 to 0, 0 to last, last to 0)) for (at in 0..6) assertTrue(code[y][x + at] && code[y + 6][x + at] && code[y + at][x] && code[y + at][x + 6] && code[y + 3][x + 3])
    }
}
