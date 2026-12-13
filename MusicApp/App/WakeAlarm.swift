import AlarmKit
import AppIntents
import MusicCore
import SwiftUI

// Experimental wake-up alarm (AlarmKit): rings with the phone's alarm sound at a clock time, once
// or on chosen weekdays; its Play button opens the app and plays a phone playlist or smart
// playlist, in order or shuffled. An alarm's sound cannot be a song, and the page needs the app
// open to play. One alarm at a time; Settings sets it (WakeAlarmSection.swift).

struct WakeAlarmMetadata: AlarmMetadata {}

enum WakeAlarm {
    static let idKey = "wakeAlarmId"
    static let dateKey = "wakeAlarmDate"
    static let nameKey = "wakeAlarmPlaylist"
    static let daysKey = "wakeAlarmDays"
    static let shuffleKey = "wakeAlarmShuffle"

    enum Problem: Error {
        case notAllowed
    }

    /// Calendar weekday numbers (1 is Sunday) as AlarmKit's weekdays.
    private static let weekdays: [Int: Locale.Weekday] = [
        1: .sunday, 2: .monday, 3: .tuesday, 4: .wednesday, 5: .thursday, 6: .friday, 7: .saturday,
    ]

    /// Asks once for permission, then schedules the alarm: once at `date`, or at the hour and
    /// minute on each of `days`. Throws when alarms are not allowed.
    static func schedule(id: UUID, at date: Date, hour: Int, minute: Int, days: Set<Int>,
                         playlist: UUID, name: String, shuffle: Bool) async throws {
        let manager = AlarmManager.shared
        switch manager.authorizationState {
        case .authorized: break
        case .notDetermined:
            guard try await manager.requestAuthorization() == .authorized else { throw Problem.notAllowed }
        default: throw Problem.notAllowed
        }
        let alert = AlarmPresentation.Alert(
            title: "Wake up: \(name)",
            stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.circle"),
            secondaryButton: AlarmButton(text: "Play", textColor: .white, systemImageName: "play.fill"),
            secondaryButtonBehavior: .custom)
        let attributes = AlarmAttributes<WakeAlarmMetadata>(
            presentation: AlarmPresentation(alert: alert), metadata: WakeAlarmMetadata(), tintColor: .appAccent)
        let schedule: Alarm.Schedule = days.isEmpty
            ? .fixed(date)
            : .relative(.init(time: .init(hour: hour, minute: minute),
                              repeats: .weekly(days.sorted().compactMap { weekdays[$0] })))
        let configuration = AlarmManager.AlarmConfiguration<WakeAlarmMetadata>(
            schedule: schedule, attributes: attributes,
            secondaryIntent: PlayWakeAlarmIntent(playlistId: playlist.uuidString, shuffle: shuffle))
        _ = try await manager.schedule(id: id, configuration: configuration)
    }

    static func cancel(id: UUID) {
        try? AlarmManager.shared.cancel(id: id)
    }

    /// A date's hour and minute on the phone's clock (7:00 when unknown).
    static func clock(of date: Date) -> (hour: Int, minute: Int) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 7, parts.minute ?? 0)
    }
}

/// The alarm's Play button: opens the app and plays the chosen playlist, in order or shuffled.
struct PlayWakeAlarmIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Play Wake-up Playlist"
    static let openAppWhenRun = true
    static let isDiscoverable = false

    @Parameter(title: "Playlist ID")
    var playlistId: String

    @Parameter(title: "Shuffle", default: false)
    var shuffle: Bool

    init() {}

    init(playlistId: String, shuffle: Bool) {
        self.playlistId = playlistId
        self.shuffle = shuffle
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let model = try await readyModel()
        guard let id = UUID(uuidString: playlistId), model.music.playLocalPlaylist(id, shuffled: shuffle) != nil else {
            throw MusicIntentError.empty("The wake-up playlist is empty or was deleted.")
        }
        return .result()
    }
}
