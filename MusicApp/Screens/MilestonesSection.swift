import MusicCore
import SwiftUI

/// Stats → Milestones (Apple Music Replay's): round numbers of minutes, an artist's plays or a
/// song's plays, newest first with the month each was passed; a song's milestone plays it.
struct MilestonesSection: View {
    @Environment(MusicService.self) private var music
    @State private var showingAll = false
    /// `LocalLibrary.listeningMonths()`, from Stats.
    let months: [MonthSummary]

    static let shown = 6

    var body: some View {
        let milestones = Milestone.all(in: months)
        if !milestones.isEmpty {
            SectionHeader("Milestones")
            VStack(alignment: .leading, spacing: 10) {
                ForEach(showingAll ? milestones : Array(milestones.prefix(Self.shown))) { milestone in
                    row(milestone)
                }
                if milestones.count > Self.shown {
                    Button(showingAll ? "Show fewer" : "Show all \(milestones.count)") { showingAll.toggle() }
                        .font(.subheadline)
                        .foregroundStyle(Color.appAccent)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func row(_ milestone: Milestone) -> some View {
        let label = HStack(spacing: 12) {
            Image(systemName: icon(milestone.subject))
                .foregroundStyle(Color.appAccent)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(milestone.title).font(.subheadline).lineLimit(1)
                Text(MonthSummary(month: milestone.month).title).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
        if case .song(let item) = milestone.subject, item.videoId != nil {
            Button { music.play(item, from: "Milestones") } label: { label }
                .buttonStyle(.plain)
                .accessibilityHint("Plays it")
        } else {
            label.accessibilityElement(children: .combine)
        }
    }

    private func icon(_ subject: Milestone.Subject) -> String {
        switch subject {
        case .minutes: "clock"
        case .artist: "music.mic"
        case .song: "music.note"
        }
    }
}
