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

    /** The same squares as another QR maker's (segno, version 5-L, mask 0) for this link. */
    @Test fun codesMatchTheStandard() {
        val code = Code.of("https://music.youtube.com/watch?v=j8Xniwz3pmY").joinToString("") { row -> row.joinToString("") { if (it) "1" else "0" } }
        val hash = java.security.MessageDigest.getInstance("SHA-256").digest(code.toByteArray()).joinToString("") { "%02x".format(it) }
        assertEquals("a853b85ccca37ca48b3dd544bd5dc504832124eb7e32a323c665fb0754e0d8e6", hash)
    }

    @Test fun spotifyFilesAreRead() {
        val found = Import.parse("Playlist1.json", """{"playlists":[{"name":"Road","items":[{"track":{"trackName":"One","artistName":"Mira","albumName":"A"}}]}]}""")
        assertEquals(listOf("Road"), found.lists.map { it.name })
        assertEquals("Mira", found.lists[0].tracks[0].artist)
        val heard = Import.parse("StreamingHistory0.json", """[{"endTime":"2025-03-01 10:15","artistName":"Mira","trackName":"One","msPlayed":180000}]""").heard.single()
        assertEquals(listOf("One", "Mira"), listOf(heard.title, heard.artist))
    }
}
