package com.akshat.encore

import org.json.JSONArray
import org.json.JSONObject

/**
 * Reads YouTube Music's answers, a port of the iPhone app's `CatalogParser` checked against the same
 * fixtures. Every read is tolerant: a missing field drops that field or item, never the whole page.
 */
object Parser {
    private val shelfKeys = setOf(
        "musicCarouselShelfRenderer", "musicShelfRenderer", "gridRenderer", "musicImmersiveCarouselShelfRenderer", "musicPlaylistShelfRenderer",
    )
    private val itemKeys = setOf("musicTwoRowItemRenderer", "musicResponsiveListItemRenderer", "musicCardShelfRenderer")
    private val labels = setOf("Song", "Video", "Album", "Artist", "Playlist", "EP", "Single", "Episode", "Podcast", "Profile", "Station")

    fun shelves(root: Any?): List<Shelf> {
        val found = mutableListOf<Shelf>()
        walk(root) { key, value ->
            if (key !in shelfKeys) return@walk false
            val children = value.arr("contents").ifEmpty { value.arr("items") }
            val inside = items(children)
            if (inside.isNotEmpty()) {
                val rows = children.count { (it as? JSONObject)?.has("musicResponsiveListItemRenderer") == true }
                val basic = value.path("header", "musicCarouselShelfBasicHeaderRenderer")
                found += Shelf(
                    shelfTitle(value), inside, rows * 2 > children.size, moreLink(value),
                    text(basic?.opt("strapline")).ifEmpty { null }, basic?.let { thumbnail(it) },
                )
            }
            true
        }
        return found
    }

    fun items(root: Any?): List<Item> {
        val found = mutableListOf<Item>()
        walk(root) { key, value ->
            if (key !in itemKeys) return@walk false
            item(key, value)?.let { found += it }
            true
        }
        return found
    }

    fun home(root: Any?): HomeFeed {
        val chips = mutableListOf<Chip>()
        var token: String? = null
        walk(root) { key, value ->
            if (key != "chipCloudChipRenderer") return@walk false
            val browse = value.path("navigationEndpoint", "browseEndpoint")
            val params = browse?.str("params")
            val title = text(value.opt("text"))
            if (browse?.str("browseId") == "FEmusic_home" && !params.isNullOrEmpty() && title.isNotEmpty() && chips.none { it.params == params }) {
                chips += Chip(title, params)
            }
            true
        }
        walk(root) { key, value ->
            when (key) {
                "sectionListRenderer", "sectionListContinuation" -> { token = token ?: shelfToken(value); true }
                "appendContinuationItemsAction" -> { token = token ?: itemToken(value.arr("continuationItems")); true }
                else -> false
            }
        }
        return HomeFeed(shelves(root), chips, token)
    }

    fun search(root: Any?): Results {
        val top = first("musicCardShelfRenderer", root)?.let { item("musicCardShelfRenderer", it) }
        return Results(top, items(root).filter { it.id != top?.id && it.kind != Kind.unknown }.distinctBy { it.id }.groupBy { it.kind })
    }

    fun suggestions(root: Any?): Suggestions {
        val queries = mutableListOf<String>()
        walk(root) { key, value ->
            if (key != "searchSuggestionRenderer") return@walk false
            val query = value.path("navigationEndpoint", "searchEndpoint")?.str("query") ?: text(value.opt("suggestion"))
            if (query.isNotEmpty()) queries += query
            true
        }
        return Suggestions(queries, items(root))
    }

    fun queue(root: Any?): Queue? {
        val panel = first("playlistPanelRenderer", root) ?: return null
        val songs = panel.arr("contents").mapNotNull { element ->
            val wrapper = element as? JSONObject
            val video = wrapper?.obj("playlistPanelVideoRenderer")
                ?: wrapper?.path("playlistPanelVideoWrapperRenderer", "primaryRenderer", "playlistPanelVideoRenderer")
            video?.let { queueItem(it) }
        }
        return Queue(panel.str("playlistId"), songs, tab("MPLYt", root), tab("MPTRt", root), tunings(root))
    }

    fun lyrics(root: Any?): String? = first("musicDescriptionShelfRenderer", root)?.let { text(it.opt("description")) }?.ifEmpty { null }

    fun tunings(root: Any?): List<Tuning> {
        val found = mutableListOf<Tuning>()
        walk(root) { key, chip ->
            if (key != "chipCloudChipRenderer") return@walk false
            val watch = chip.path("navigationEndpoint", "queueUpdateCommand", "fetchContentsCommand", "watchEndpoint")
            val title = text(chip.opt("text")); val list = watch?.str("playlistId")
            if (list != null && title.isNotEmpty() && found.none { it.title == title }) found += Tuning(title, list, watch.str("params"), chip.optBoolean("isSelected"))
            true
        }
        return found
    }

    /** Who made a song: each role with its names. */
    fun credits(root: Any?): List<Pair<String, List<String>>> = first("dismissableDialogRenderer", root)?.arr("sections")?.mapNotNull { section ->
        val content = (section as? JSONObject)?.obj("dismissableDialogContentSectionRenderer")
        val names = text(content?.opt("subtitle")).lines().map { it.trim() }.filter { it.isNotEmpty() }
        text(content?.opt("title")).takeIf { it.isNotEmpty() && names.isNotEmpty() }?.to(names)
    } ?: emptyList()

    fun moods(root: Any?): List<MoodGroup> {
        val groups = mutableListOf<MoodGroup>()
        walk(root) { key, value ->
            if (key != "gridRenderer") return@walk false
            val moods = value.arr("items").mapNotNull { element ->
                val button = (element as? JSONObject)?.obj("musicNavigationButtonRenderer")
                val browse = button?.path("clickCommand", "browseEndpoint")
                val id = browse?.str("browseId") ?: return@mapNotNull null
                Mood(text(button.opt("buttonText")), id, browse.str("params"), button.obj("solid")?.optLong("leftStripeColor") ?: 0)
            }
            if (moods.isNotEmpty()) groups += MoodGroup(text(value.path("header", "gridHeaderRenderer")?.opt("title")), moods)
            true
        }
        return groups
    }

    fun collection(root: Any?): Collection? {
        val header = first("musicResponsiveHeaderRenderer", root) ?: first("musicDetailHeaderRenderer", root)
        var shelf: JSONObject? = null
        walk(root) { key, value ->
            if (key != "musicShelfRenderer" && key != "musicPlaylistShelfRenderer") return@walk false
            if (shelf == null) shelf = value
            true
        }
        val tracks = items(shelf?.opt("contents"))
        if (header == null && tracks.isEmpty()) return null
        val subtitle = text(header?.opt("subtitle"))
        val kind = if (subtitle.substringBefore(" • ") in setOf("Album", "EP", "Single")) Kind.album else Kind.playlist
        val strap = header?.opt("straplineTextOne")
        val title = text(header?.opt("title"))
        val artist = text(strap)
        val artistId = firstLink(strap)?.obj("browseEndpoint")?.str("browseId")
        val cover = header?.let { thumbnail(it) }
        var list: String? = null
        for (button in header?.arr("buttons") ?: emptyList()) {
            val play = (button as? JSONObject)?.path("musicPlayButtonRenderer", "playNavigationEndpoint") ?: continue
            list = play.obj("watchPlaylistEndpoint")?.str("playlistId") ?: play.obj("watchEndpoint")?.str("playlistId")
        }
        list = list ?: shelf?.str("playlistId")
        val filled = tracks.map { track ->
            val named = if (kind != Kind.album) track else track.copy(
                artist = track.artist.ifEmpty { artist }, subtitle = track.subtitle.ifEmpty { artist }, artistId = track.artistId ?: artistId,
                album = track.album.ifEmpty { title }, thumbnail = track.thumbnail ?: cover,
            )
            named.copy(playlistId = named.playlistId ?: list)
        }
        val firstId = tracks.firstOrNull()?.videoId
        val more = shelves(root).filter { other -> other.items.none { it.videoId != null && it.videoId == firstId } }
        return Collection(kind, title, subtitle, artist, artistId, text(header?.opt("secondSubtitle")), cover, list, filled, more, shelf?.let { shelfToken(it) })
    }

    /** More tracks of a long playlist, and the token for the next ones. */
    fun moreTracks(root: Any?): Pair<List<Item>, String?> {
        first("appendContinuationItemsAction", root)?.let { batch ->
            val entries = batch.arr("continuationItems")
            return items(entries) to itemToken(entries)
        }
        val older = first("musicPlaylistShelfContinuation", root) ?: first("musicShelfContinuation", root) ?: return emptyList<Item>() to null
        return items(older.opt("contents")) to nextToken(older.arr("continuations"))
    }

    fun artist(root: Any?): Artist? {
        val header = first("musicImmersiveHeaderRenderer", root) ?: first("musicVisualHeaderRenderer", root) ?: return null
        val name = text(header.opt("title"))
        val about = text(header.opt("description")).ifEmpty { text(first("musicDescriptionShelfRenderer", root)?.opt("description")) }
        val top = first("musicShelfRenderer", root)
        val songs = (top?.obj("bottomEndpoint") ?: firstLink(top?.opt("title")))?.obj("browseEndpoint")?.str("browseId")
        val shelves = shelves(root).map { shelf ->
            shelf.copy(items = shelf.items.map { if (it.kind == Kind.album && (it.artist.isEmpty() || isYear(it.artist))) it.copy(artist = name) else it })
        }
        return Artist(
            name, thumbnail(header), text(header.opt("monthlyListenerCount")), listButton(header.obj("playButton"), "$name: shuffle", name),
            listButton(header.obj("startRadioButton"), "$name mix", name), songs, shelves, about.trim(),
        )
    }

    // Items

    private fun item(key: String, value: JSONObject): Item? {
        val title: String
        var subtitle: Any? = null
        var endpoint: JSONObject?
        var duration: Double? = null
        var laterAlbum: String? = null
        var laterAlbumId: String? = null
        when (key) {
            "musicTwoRowItemRenderer" -> {
                title = text(value.opt("title"))
                subtitle = value.opt("subtitle")
                endpoint = value.obj("navigationEndpoint") ?: firstLink(value.opt("title"))
            }
            "musicResponsiveListItemRenderer" -> {
                val columns = value.arr("flexColumns").map { (it as? JSONObject)?.obj("musicResponsiveListItemFlexColumnRenderer")?.opt("text") }
                title = text(columns.firstOrNull())
                subtitle = columns.getOrNull(1)
                endpoint = value.obj("navigationEndpoint") ?: firstLink(columns.firstOrNull())
                    ?: value.obj("playlistItemData")?.str("videoId")?.let { JSONObject().put("watchEndpoint", JSONObject().put("videoId", it)) }
                val fixed = value.arr("fixedColumns").firstOrNull() as? JSONObject
                duration = seconds(text(fixed?.obj("musicResponsiveListItemFixedColumnRenderer")?.opt("text")))
                // Later columns hold plays, the album or the length.
                for (column in columns.drop(2)) {
                    val words = text(column)
                    val length = seconds(words)
                    if (length != null) duration = duration ?: length
                    else if (words.isNotEmpty() && !isCount(words) && laterAlbum == null) {
                        laterAlbum = words
                        laterAlbumId = firstLink(column)?.obj("browseEndpoint")?.str("browseId")
                    }
                }
            }
            else -> {
                title = text(value.opt("title"))
                subtitle = value.opt("subtitle")
                endpoint = value.obj("onTap") ?: firstLink(value.opt("title"))
            }
        }
        if (title.isEmpty()) return null
        val parts = text(subtitle).split(" • ").map { it.trim() }.filter { it.isNotEmpty() }.toMutableList()
        if (parts.firstOrNull() in labels) parts.removeAt(0)
        parts.lastOrNull()?.let { seconds(it) }?.let { duration = duration ?: it; parts.removeAt(parts.size - 1) }

        var item = classified(Item(Kind.unknown, title, parts.joinToString(" • "), thumbnail = thumbnail(value), duration = duration, explicit = isExplicit(value)), endpoint)
        val play = (value.obj("thumbnailOverlay") ?: value.obj("overlay"))
            ?.path("musicItemThumbnailOverlayRenderer", "content", "musicPlayButtonRenderer", "playNavigationEndpoint")
        play?.obj("watchPlaylistEndpoint")?.str("playlistId")?.let { item = item.copy(playlistId = it) }
        if (item.videoId == null) play?.obj("watchEndpoint")?.str("videoId")?.let { item = item.copy(videoId = it) }
        if (item.kind == Kind.unknown && item.playlistId != null) item = item.copy(kind = Kind.playlist)
        val opens = when (item.kind) {
            Kind.song, Kind.video -> item.videoId != null
            Kind.album, Kind.artist -> item.browseId != null
            Kind.playlist -> item.playlistId != null || item.browseId != null
            Kind.unknown -> false
        }
        if (!opens) return null

        val people = parts.firstOrNull()?.takeIf { !isCount(it) && !isYear(it) } ?: ""
        val links = links(subtitle)
        val album = if (!item.isTrack) "" else parts.getOrNull(1)?.takeIf { !isCount(it) && !isYear(it) } ?: laterAlbum ?: ""
        return item.copy(
            artist = if (item.kind == Kind.artist) title else people, album = album,
            artistId = if (item.kind == Kind.artist) item.browseId else links.first,
            albumId = if (item.isTrack) links.second ?: laterAlbumId else null,
        )
    }

    private fun classified(item: Item, endpoint: JSONObject?): Item {
        endpoint?.obj("watchEndpoint")?.let { watch ->
            return item.copy(kind = trackKind(watch), videoId = watch.str("videoId"), playlistId = watch.str("playlistId"))
        }
        endpoint?.obj("browseEndpoint")?.let { browse ->
            val id = browse.str("browseId")
            val page = pageType(browse)
            return when {
                "ALBUM" in page -> item.copy(kind = Kind.album, browseId = id)
                "PLAYLIST" in page -> item.copy(kind = Kind.playlist, browseId = id, playlistId = id?.takeIf { it.startsWith("VL") }?.drop(2))
                "ARTIST" in page || "USER_CHANNEL" in page -> item.copy(kind = Kind.artist, browseId = id)
                else -> item.copy(browseId = id)
            }
        }
        endpoint?.obj("watchPlaylistEndpoint")?.let { return item.copy(kind = Kind.playlist, playlistId = it.str("playlistId")) }
        return item
    }

    private fun queueItem(video: JSONObject): Item? {
        val title = text(video.opt("title"))
        val id = video.str("videoId")
        if (title.isEmpty() || id == null) return null
        val watch = video.path("navigationEndpoint", "watchEndpoint")
        val artist = text(video.opt("shortBylineText"))
        val album = text(video.opt("longBylineText")).split(" • ").getOrNull(1)?.takeIf { !isCount(it) && !isYear(it) } ?: ""
        val links = links(video.opt("longBylineText"))
        return Item(
            trackKind(watch), title, artist, artist, album, thumbnail(video), id, watch?.str("playlistId"), null,
            seconds(text(video.opt("lengthText"))), links.first, links.second, isExplicit(video),
        )
    }

    private fun trackKind(watch: JSONObject?): Kind {
        val type = watch?.path("watchEndpointMusicSupportedConfigs", "watchEndpointMusicConfig")?.str("musicVideoType")
        return if (type == null || type == "MUSIC_VIDEO_TYPE_ATV") Kind.song else Kind.video
    }

    private fun isExplicit(value: JSONObject): Boolean = (value.arr("badges") + value.arr("subtitleBadges")).any {
        (it as? JSONObject)?.path("musicInlineBadgeRenderer", "icon")?.str("iconType") == "MUSIC_EXPLICIT_BADGE"
    }

    // Reading

    private fun listButton(button: JSONObject?, title: String, artist: String): Item? {
        val to = button?.path("buttonRenderer", "navigationEndpoint")
        val watch = to?.obj("watchEndpoint") ?: to?.obj("watchPlaylistEndpoint")
        return watch?.str("playlistId")?.let { Item(Kind.playlist, title, artist = artist, videoId = watch.str("videoId"), playlistId = it) }
    }

    private fun tab(prefix: String, root: Any?): String? {
        var found: String? = null
        walk(root) { key, value ->
            if (key != "browseEndpoint") return@walk false
            if (found == null) found = value.str("browseId")?.takeIf { it.startsWith(prefix) }
            true
        }
        return found
    }

    /** Visits every object member, keys in order; the visitor answers true to stay out of it. */
    private fun walk(value: Any?, visit: (String, JSONObject) -> Boolean) {
        when (value) {
            is JSONArray -> for (index in 0 until value.length()) walk(value.opt(index), visit)
            is List<*> -> value.forEach { walk(it, visit) }
            is JSONObject -> value.keys().asSequence().sorted().toList().forEach { key ->
                val child = value.opt(key)
                if (child !is JSONObject || !visit(key, child)) walk(child, visit)
            }
        }
    }

    private fun first(key: String, root: Any?): JSONObject? {
        var found: JSONObject? = null
        walk(root) { member, value ->
            if (member != key) return@walk false
            if (found == null) found = value
            true
        }
        return found
    }

    private fun links(words: Any?): Pair<String?, String?> {
        var artist: String? = null
        var album: String? = null
        for (run in (words as? JSONObject)?.arr("runs") ?: emptyList()) {
            val browse = (run as? JSONObject)?.path("navigationEndpoint", "browseEndpoint") ?: continue
            val page = pageType(browse)
            if ("ALBUM" in page) album = album ?: browse.str("browseId")
            else if ("ARTIST" in page || "USER_CHANNEL" in page) artist = artist ?: browse.str("browseId")
        }
        return artist to album
    }

    private fun pageType(browse: JSONObject): String =
        browse.path("browseEndpointContextSupportedConfigs", "browseEndpointContextMusicConfig")?.str("pageType") ?: ""

    private fun shelfTitle(shelf: JSONObject): String {
        val header = shelf.obj("header")
        for (key in listOf("musicCarouselShelfBasicHeaderRenderer", "musicImmersiveCarouselShelfBasicHeaderRenderer", "gridHeaderRenderer")) {
            text(header?.obj(key)?.opt("title")).ifEmpty { null }?.let { return it }
        }
        return text(shelf.opt("title"))
    }

    private fun moreLink(shelf: JSONObject): Link? {
        val header = shelf.obj("header")
        val basic = header?.obj("musicCarouselShelfBasicHeaderRenderer") ?: header?.obj("musicImmersiveCarouselShelfBasicHeaderRenderer")
        val button = basic?.path("moreContentButton", "buttonRenderer", "navigationEndpoint")
        for (endpoint in listOf(button, firstLink(basic?.opt("title")), shelf.obj("bottomEndpoint"))) {
            val browse = endpoint?.obj("browseEndpoint") ?: continue
            return Link(browse.str("browseId") ?: continue, browse.str("params"), pageType(browse).ifEmpty { null })
        }
        return null
    }

    private fun firstLink(words: Any?): JSONObject? = ((words as? JSONObject)?.arr("runs")?.firstOrNull() as? JSONObject)?.obj("navigationEndpoint")

    private fun shelfToken(shelf: JSONObject): String? = itemToken(shelf.arr("contents")) ?: nextToken(shelf.arr("continuations"))

    private fun itemToken(entries: List<Any?>): String? = entries.reversed().firstNotNullOfOrNull {
        (it as? JSONObject)?.path("continuationItemRenderer", "continuationEndpoint", "continuationCommand")?.str("token")
    }

    /** The token of a song list's next part, wherever the answer holds it. */
    fun anyToken(value: Any?): String? = when (value) {
        is JSONArray -> value.list().firstNotNullOfOrNull { anyToken(it) }
        is JSONObject -> (value.obj("musicPlaylistShelfRenderer") ?: value.path("continuationContents", "musicPlaylistShelfContinuation"))?.let { shelfToken(it) }
            ?: value.path("appendContinuationItemsAction")?.let { itemToken(it.arr("continuationItems")) }
            ?: value.keys().asSequence().filter { it != "responseContext" }.toList().firstNotNullOfOrNull { anyToken(value.opt(it)) }
        else -> null
    }

    private fun nextToken(entries: List<Any?>): String? = entries.firstNotNullOfOrNull { (it as? JSONObject)?.obj("nextContinuationData")?.str("continuation") }

    private fun thumbnail(value: JSONObject): String? {
        val lists = listOf(
            value.path("thumbnailRenderer", "musicThumbnailRenderer", "thumbnail"),
            value.path("thumbnail", "musicThumbnailRenderer", "thumbnail"), value.obj("thumbnail"),
        )
        val url = lists.firstNotNullOfOrNull { (it?.arr("thumbnails")?.lastOrNull() as? JSONObject)?.str("url") } ?: return null
        return if (url.startsWith("//")) "https:$url" else url
    }

    fun seconds(words: String): Double? {
        val pieces = words.split(":")
        if (pieces.size !in 2..3 || pieces.drop(1).any { it.length != 2 }) return null
        return pieces.fold(0) { total, piece -> total * 60 + (piece.toIntOrNull() ?: return null) }.toDouble()
    }

    private fun isYear(words: String) = words.length == 4 && words.all { it.isDigit() }
    private fun isCount(words: String) =
        listOf("views", "plays", "audience", "subscribers", "likes", "songs", "tracks").any { words.lowercase().endsWith(it) }

    private fun text(value: Any?): String {
        val words = value as? JSONObject ?: return ""
        return words.str("simpleText") ?: words.arr("runs").joinToString("") { (it as? JSONObject)?.str("text") ?: "" }
    }
}
