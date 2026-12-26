import XCTest
@testable import MusicCore

final class ArtistRadioTests: XCTestCase {
    private func song(_ id: String, _ artist: String) -> MediaItem {
        MediaItem(kind: .song, title: id, artist: artist, thumbnail: URL(string: "https://example.com/\(id).jpg"), videoId: id)
    }

    private var library: LocalLibrary {
        var library = LocalLibrary()
        library.liked = [song("a1", "Mira Vale"), song("b1", "Juno Park"), song("b2", "Juno Park & Mira Vale")]
        library.playlists = [LocalPlaylist(name: "Mix", items: [song("b1", "Juno Park"), song("b3", "Juno Park"), song("c1", "Hidden Band")],
                                           updated: Date())]
        library.followed = [MediaItem(kind: .artist, title: "Mira Vale", thumbnail: URL(string: "https://example.com/mira.jpg"), browseId: "UCmira")]
        library.hiddenArtists = [MediaItem(kind: .artist, title: "Hidden Band")]
        return library
    }

    func testArtistsWithSongsOnThePhoneMostSongsFirst() {
        let artists = library.radioArtists()
        XCTAssertEqual(artists.map(\.title), ["Juno Park", "Mira Vale"], "a hidden artist is left out")
        XCTAssertEqual(artists.map { $0.thumbnail?.lastPathComponent }, ["b1.jpg", "mira.jpg"], "a cover, or a followed artist's picture")
    }

    func testSeedsTakeTheArtistsInTurn() {
        let seeds = library.radioSeeds(artists: ["Mira Vale", "Juno Park"])
        XCTAssertEqual(seeds.count, 4)
        XCTAssertEqual(seeds.first?.videoId, "a1")
        XCTAssertEqual(Set(seeds.compactMap(\.videoId)), ["a1", "b1", "b2", "b3"])
        XCTAssertTrue(library.radioSeeds(artists: ["Nobody"]).isEmpty)
    }
}
