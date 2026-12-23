import MusicCore
import SwiftUI

/// A phone playlist's Insights (its More menu): plays and minutes from the 90 days of history,
/// its songs played most, its artists and the songs never played.
struct PlaylistInsightsView: View {
    let id: UUID
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @State private var showAllTop = false
    @State private var showAllNever = false

    var body: some View {
        if let playlist = library.playlist(id) {
            let insights = PlaylistInsights(of: playlist.items, in: library.library)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(playlist.name).font(.title2.bold())
                    Text("Last 90 days, wherever its songs were played from.")
                        .font(.footnote).foregroundStyle(.secondary).padding(.top, 2).padding(.bottom, 14)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        StatTile(value: "\(insights.plays)", label: insights.plays == 1 ? "play" : "plays")
                        StatTile(value: "\(insights.minutes)", label: insights.minutes == 1 ? "minute" : "minutes")
                        StatTile(value: "\(insights.artists.count)", label: insights.artists.count == 1 ? "artist" : "artists")
                        StatTile(value: "\(insights.neverPlayed.count)", label: "never played")
                    }
                    if let last = insights.lastPlayed {
                        Text("Last played \(last.formatted(.relative(presentation: .named))).")
                            .font(.footnote).foregroundStyle(.secondary).padding(.top, 10)
                    }
                    top(insights, of: playlist)
                    artists(insights)
                    never(insights, of: playlist)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .navigationTitle("Insights")
            .navigationBarTitleDisplayMode(.inline)
        } else {
            Text("This playlist was deleted.").foregroundStyle(.secondary)
        }
    }

    /// Plays as from the playlist itself, so one that keeps its plays private does here too.
    private func play(_ songs: [MediaItem], from index: Int, named part: String, of playlist: LocalPlaylist) {
        music.play(list: songs, startingAt: index, name: "\(part) in \(playlist.name)", source: .phoneList(playlist), inOrder: false)
    }

    @ViewBuilder
    private func top(_ insights: PlaylistInsights, of playlist: LocalPlaylist) -> some View {
        let songs = insights.topSongs.map(\.item)
        if !songs.isEmpty {
            SectionHeader(title: "Most played") {
                Button("Play") { play(songs, from: 0, named: "Most played", of: playlist) }
            }
            ForEach(Array(insights.topSongs.prefix(showAllTop ? songs.count : 5).enumerated()), id: \.element.id) { index, song in
                HStack(spacing: 10) {
                    ItemRow(item: song.item) { play(songs, from: index, named: "Most played", of: playlist) }
                    Text("\(song.plays)×").font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            if songs.count > 5, !showAllTop {
                ShowAllButton(count: songs.count) { showAllTop = true }
            }
        }
    }

    @ViewBuilder
    private func artists(_ insights: PlaylistInsights) -> some View {
        if !insights.artists.isEmpty {
            SectionHeader("Artists")
            VStack(spacing: 14) {
                ForEach(insights.artists.prefix(6)) { artist in
                    VStack(spacing: 6) {
                        HStack {
                            Text(artist.name).lineLimit(1)
                            Spacer()
                            Text(MusicService.songs(artist.songs)).font(.footnote).foregroundStyle(.secondary)
                        }
                        ProgressView(value: artist.share).tint(Color.appAccent).accessibilityHidden(true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    @ViewBuilder
    private func never(_ insights: PlaylistInsights, of playlist: LocalPlaylist) -> some View {
        let songs = insights.neverPlayed
        if !songs.isEmpty {
            SectionHeader(title: "Never played") {
                Button("Play") { play(songs, from: 0, named: "Never played", of: playlist) }
            }
            ForEach(Array(songs.prefix(showAllNever ? songs.count : 5).enumerated()), id: \.element.id) { index, song in
                ItemRow(item: song) { play(songs, from: index, named: "Never played", of: playlist) }
            }
            if songs.count > 5, !showAllNever {
                ShowAllButton(count: songs.count) { showAllNever = true }
            }
        }
    }
}
