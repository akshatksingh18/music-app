package com.akshat.encore

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

/** The Kotlin parser against the iPhone app's fixtures, with what its own tests expect of them. */
class ParserTest {
    private fun fixture(name: String) = JSONObject(javaClass.getResource("/$name.json")!!.readText())

    @Test fun homeShelvesKeepTheirOrder() {
        val shelves = Parser.shelves(fixture("home"))
        assertEquals(listOf("Today's biggest hits", "Trending community playlists"), shelves.map { it.title })
        assertEquals(10, shelves[0].items.size)
        assertFalse(shelves[0].rows)
        assertEquals("RDCLAK5uy_lh9j06SFv0SNONsFwBtUqWDyqFZLIfMAE", shelves[0].items[0].playlistId)
        assertEquals("SHUBH9899", shelves[1].items[0].artist)
    }

    @Test fun songRowsHaveArtistAlbumAndLength() {
        val shelf = Parser.shelves(fixture("search-songs")).single()
        assertTrue(shelf.rows)
        assertEquals(20, shelf.items.size)
        assertEquals(5, shelf.items.count { it.explicit })
        val song = shelf.items[0]
        assertEquals(listOf("Night Drive", "24herbs", "Night Drive", "j8Xniwz3pmY"), listOf(song.title, song.artist, song.album, song.videoId))
        assertEquals(234.0, song.duration!!, 0.0)
    }

    @Test fun searchHasATopResultAndGroups() {
        val results = Parser.search(fixture("search"))
        assertEquals("4elrJ_jp0AI", results.top?.videoId)
        assertTrue(results.rest.getValue(Kind.song).none { it.id == results.top?.id })
        for (kind in listOf(Kind.album, Kind.playlist, Kind.artist, Kind.video)) assertFalse("$kind", results.rest[kind].isNullOrEmpty())
        assertTrue(results.rest.getValue(Kind.album)[0].browseId!!.startsWith("MPRE"))
    }

    @Test fun pagesRead() {
        val album = Parser.collection(fixture("album"))!!
        assertEquals(Kind.album, album.kind)
        assertTrue(album.tracks.isNotEmpty() && album.tracks.all { it.artist.isNotEmpty() && it.thumbnail != null && it.playlistId != null })
        assertEquals(Kind.playlist, Parser.collection(fixture("playlist"))!!.kind)
        assertTrue(Parser.artist(fixture("artist"))!!.shelves.size > 2)
        assertTrue(Parser.queue(fixture("next"))!!.items.size > 5)
        assertTrue(Parser.moods(fixture("moods")).isNotEmpty())
        assertFalse(Parser.lyrics(fixture("lyrics")).isNullOrEmpty())
        val suggestions = Parser.suggestions(fixture("suggestions"))
        assertTrue(suggestions.queries.isNotEmpty())
    }

    @Test fun damagedPagesGiveNothingRatherThanFail() {
        for (text in listOf("{}", """{"contents":[null,1,"x"]}""", """{"musicShelfRenderer":{"contents":{"a":1}}}""")) {
            val page = JSONObject(text)
            assertTrue(Parser.shelves(page).isEmpty())
            assertNull(Parser.collection(page))
            assertNull(Parser.artist(page))
        }
    }

    @Test fun anItemKeepsTheIPhoneAppsFields() {
        val song = Parser.items(fixture("search-songs")).first()
        assertEquals(song, Item.from(JSONObject(song.toJson().toString())))
    }

    @Test fun timedLyricsRead() {
        val lines = Music.lines("[ar:x]\n[00:12.50]Hello\n[01:02.00][00:30.00]Again")
        assertEquals(listOf(12.5, 30.0, 62.0), lines.map { it.time })
        assertEquals("Hello", lines[0].text)
    }
}
