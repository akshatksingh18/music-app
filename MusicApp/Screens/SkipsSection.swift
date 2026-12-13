import MusicCore
import SwiftUI

/// Stats → Songs you skip (Spotify Wrapped 2026 reads skips too): the period's skip rate and
/// the songs skipped three times or more; each song's menu can snooze, hide or stop
/// suggesting it.
struct SkipsSection: View {
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    let days: Int
    let period: String
    @State private var showAll = false

    var body: some View {
        let now = Date()
        let skipped = library.library.mostSkipped(days: days, now: now)
        if !skipped.isEmpty {
            SectionHeader("Songs you skip")
            if let rate = library.library.skipRate(days: days, now: now) {
                Text("You skipped \(rate)% of songs in the last \(period).")
                    .font(.footnote).foregroundStyle(.secondary).padding(.bottom, 4)
            }
            let shown = Array(skipped.prefix(showAll ? 25 : 5))
            ForEach(shown) { song in
                HStack(spacing: 10) {
                    ItemRow(item: song.item) { music.play(song.item) }
                    Text("\(song.plays)×").font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                        .accessibilityLabel("skipped \(song.plays) times")
                }
            }
            if skipped.count > 5, !showAll {
                ShowAllButton(count: skipped.count) { showAll = true }
            }
            Text("Long press a song to snooze it, never play it or stop it being suggested.")
                .font(.footnote).foregroundStyle(.secondary).padding(.top, 4)
        }
    }
}
