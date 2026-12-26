#if DEBUG && targetEnvironment(simulator)
import MusicCore
import UIKit

/// A made-up library for the simulator screen test (`UITests/`, launched with `-demo`): fictional
/// songs with drawn covers. Never compiled into a device build.
enum DemoLibrary {
    @MainActor static func writeIfAsked() {
        guard ProcessInfo.processInfo.arguments.contains("-demo") else { return }
        let defaults = UserDefaults.standard
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("sort.") { defaults.removeObject(forKey: key) }
        do {
            let library = library(now: Date())
            try JSONEncoder().encode(library).write(to: LibraryStore.fileURL, options: .atomic)
            // Left a minute into the first song of a playlist, with the rest after it.
            let songs = library.playlists[0].items
            var upNext = UpNext()
            upNext.startContext(Array(songs.dropFirst()), name: library.playlists[0].name, first: songs[0],
                                sourceID: LocalLibrary.phoneListId(library.playlists[0].id))
            upNext.nowPlaying(songs[0])
            UserDefaults.standard.set(try JSONEncoder().encode(upNext), forKey: "upNext")
            PlayingFrom(name: library.playlists[0].name, list: MediaItem(kind: .playlist, title: library.playlists[0].name,
                                                                         browseId: LocalLibrary.phoneListId(library.playlists[0].id))).save()
            ResumePoint(item: songs[0], position: 61, at: Date()).save()
            // Made-up lyrics, only where a test asks: the others look at a song without any.
            let sung = ProcessInfo.processInfo.arguments.contains("-demolyrics")
            LyricsChoices.set(sung ? MusicService.SongLyrics(plain: "Lanterns drift along the quay\nWe count the boats till morning\nGlass on the water, glass in the rain",
                                                             source: "Made up for the test") : nil, for: songs[0].videoId ?? "")
        } catch {
            fatalError("The demo library was not written: \(error)")
        }
    }

    private static let artists = ["Paper Lanterns", "Mira Vale", "The Slow Tides", "Orchid Avenue", "Juno Park", "Copper Fields"]
    private static let titles = [
        "Glass Harbour", "Northbound", "Small Hours", "Marigold", "Static Bloom", "Long Way Down", "Velvet Rain", "Second Summer",
        "Echo Street", "Halfway Home", "Firefly Season", "Blue Hour", "A Very Long Song Title That Has To Be Cut Short Somewhere",
        "Saltwater", "Paper Moon", "Kites", "Low Tide", "Afterglow", "Signal Lost", "Winter Garden", "Overpass", "Honey and Smoke",
        "Quiet Machines", "Daybreak",
    ]

    private static func library(now: Date) -> LocalLibrary {
        let covers = (0..<12).map(cover)
        let songs = titles.enumerated().map { index, title in
            MediaItem(kind: .song, title: title, artist: artists[index % 4 == 3 ? 3 + index % 3 : index % 3],
                      album: "Album \(index % 8 + 1)", thumbnail: covers[index % covers.count],
                      videoId: String(format: "demo%07d", index), duration: Double(150 + index * 23 % 240),
                      isExplicit: index % 5 == 1 ? true : nil)
        }
        var library = LocalLibrary()
        library.liked = Array(songs.prefix(18))
        library.playlists = [
            LocalPlaylist(name: "Night Drive", items: Array(songs.prefix(16)), updated: now, pinned: true),
            LocalPlaylist(name: "Sunday Kitchen", items: Array(songs.suffix(9)), updated: now.addingTimeInterval(-86_400)),
            LocalPlaylist(name: "Running", items: Array(songs[4..<14]), updated: now.addingTimeInterval(-200_000)),
        ]
        // Newest first: a few songs played often, over three weeks.
        library.history = (0..<90).map { index in
            Play(item: songs[(index * index + index / 3) % 20], at: now.addingTimeInterval(-Double(index) * 20_000 - 600), from: "Night Drive")
        }
        library.skips = (1...4).map { Play(item: songs[21], at: now.addingTimeInterval(-Double($0) * 90_000)) }
        library.followed = artists.prefix(3).enumerated().map {
            MediaItem(kind: .artist, title: $0.element, thumbnail: covers[$0.offset + 6], browseId: "demoartist\($0.offset)")
        }
        library.recentSearches = ["glass harbour", "mira vale"]
        library.recentFound = [songs[2], library.followed[0]]
        // Something on each page that hides while it is empty.
        library.playlists.append(LocalPlaylist(name: "Long Drives", items: Array(songs[2..<9]), updated: now.addingTimeInterval(-300_000)))
        library.move(playlist: library.playlists[3].id, toFolder: "Travel")
        library.playlists.append(LocalPlaylist(name: "Old Mix", items: Array(songs[6..<12]), updated: now.addingTimeInterval(-400_000)))
        library.deletePlaylist(library.playlists[4].id, at: now)
        library.later = Array(songs[18..<21])
        _ = library.addBookmark(songs[5], at: 72, now: now)
        library.snooze(songs[22], now: now)
        library.hidden = [songs[23]]
        library.hiddenArtists = [MediaItem(kind: .artist, title: artists[5])]
        library.addSmartPlaylist(SmartPlaylist(name: "Short and loved", maximumMinutes: 4, leavesOutSkipped: true))
        return library
    }

    /// A flat two-colour cover as a file.
    private static func cover(_ index: Int) -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("demo-covers")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("\(index).png")
        let size = CGSize(width: 400, height: 400)
        let hue = CGFloat(index * 5 % 12) / 12
        let image = UIGraphicsImageRenderer(size: size).image { context in
            UIColor(hue: hue, saturation: 0.75, brightness: 0.7, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor(hue: hue, saturation: 0.35, brightness: 0.95, alpha: 1).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 60 + index * 12, y: 90, width: 190, height: 190))
        }
        try? image.pngData()?.write(to: url)
        return url
    }
}
#endif
