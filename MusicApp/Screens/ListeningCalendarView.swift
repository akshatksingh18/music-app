import MusicCore
import SwiftUI

/// Stats' calendar: 13 weeks of squares shaded by minutes; a tap on a day names it and offers
/// its songs.
struct ListeningCalendarView: View {
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @State private var picked: Date?

    var body: some View {
        let history = library.library.history
        let calendar = ListeningCalendar(history: history, now: Date())
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Listening calendar")
            HStack(alignment: .top, spacing: 4) {
                ForEach(Array(calendar.weeks.enumerated()), id: \.offset) { _, week in
                    VStack(spacing: 4) {
                        monthLabel(week)
                        ForEach(week) { day in square(day, level: calendar.level(of: day)) }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            if let day = calendar.weeks.joined().first(where: { $0.day == picked }) {
                detail(day, songs: library.library.playable(ListeningCalendar.songs(on: day.day, history: history)))
            } else {
                Text("Music on \(calendar.daysPlayed) \(calendar.daysPlayed == 1 ? "day" : "days") of the last 13 weeks. Tap a day for its songs.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    /// The month's name over the week its first day is in.
    private func monthLabel(_ week: [DayPlays]) -> some View {
        let first = week.first { Calendar.current.component(.day, from: $0.day) == 1 }
        return Color.clear.frame(height: 14).overlay(alignment: .leading) {
            if let first {
                Text(first.day.formatted(.dateTime.month(.abbreviated)))
                    .font(.caption2).foregroundStyle(.secondary).fixedSize()
            }
        }
        .accessibilityHidden(true)
    }

    private func square(_ day: DayPlays, level: Int) -> some View {
        let shades = [0, 0.3, 0.5, 0.75, 1]
        return Button { picked = picked == day.day ? nil : day.day } label: {
            RoundedRectangle(cornerRadius: 4)
                .fill(level == 0 ? Color.surfaceRaised : Color.appAccent.opacity(shades[level]))
                .overlay {
                    if picked == day.day { RoundedRectangle(cornerRadius: 4).strokeBorder(Color.white, lineWidth: 2) }
                }
                .aspectRatio(1, contentMode: .fit)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(day.plays == 0)
        .accessibilityLabel(summary(day))
        .accessibilityHidden(day.plays == 0)
        .accessibilityAddTraits(picked == day.day ? .isSelected : [])
    }

    private func summary(_ day: DayPlays) -> String {
        let date = day.day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        return "\(date) · \(day.minutes) min · \(day.plays) \(day.plays == 1 ? "play" : "plays")"
    }

    private func detail(_ day: DayPlays, songs: [MediaItem]) -> some View {
        let name = "Played on " + day.day.formatted(.dateTime.day().month(.abbreviated))
        return HStack {
            Text(summary(day)).font(.subheadline.bold())
            Spacer()
            OptionsButton(name) {
                Button("Play \(MusicService.songs(songs.count))", systemImage: "play.fill") { music.play(list: songs, startingAt: 0, name: name) }
                Button("Shuffle them", systemImage: "shuffle") { music.shuffle(list: songs, name: name) }
                SaveAsPlaylistButton(name: name, items: songs)
            } label: { Text("Play").font(.subheadline.bold()).foregroundStyle(Color.appAccent) }
            .disabled(songs.isEmpty)
        }
        .frame(minHeight: 44)
    }
}
