import AlarmKit
import AppIntents
import MusicCore
import SwiftUI

// Experimental wake-up alarm (AlarmKit): rings with the phone's alarm sound at a clock time, once
// or on chosen weekdays; its Play button opens the app and plays a phone playlist or smart
// playlist, in order or shuffled. An alarm's sound cannot be a song, and the page needs the app
// open to play. One alarm at a time; Settings sets it.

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

/// Settings → Wake-up alarm: a time, the days it repeats on, a playlist and Shuffle; or the
/// alarm that is set and Cancel.
struct WakeAlarmSection: View {
    @Environment(LibraryStore.self) private var library
    @AppStorage(WakeAlarm.idKey) private var alarmId = ""
    @AppStorage(WakeAlarm.dateKey) private var alarmDate: Double = 0
    @AppStorage(WakeAlarm.nameKey) private var alarmName = ""
    @AppStorage(WakeAlarm.daysKey) private var alarmDays = ""
    @AppStorage(WakeAlarm.shuffleKey) private var shuffle = false
    @State private var time = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var days: Set<Int> = []
    @State private var playlist: UUID?
    @State private var message: String?

    var body: some View {
        Section {
            if let set = setAlarm {
                LabeledContent("Rings \(set.formatted(date: .omitted, time: .shortened))", value: alarmName)
                let repeats = WakeTime.label(of: WakeTime.days(from: alarmDays))
                Text([repeats, shuffle ? "Shuffled" : "", WakeTime.until(set, from: Date())]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.footnote).foregroundStyle(.secondary)
                Button("Cancel alarm", systemImage: "alarm.waves.left.and.right", role: .destructive) { cancel() }
            } else {
                DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                dayPicker
                Picker("Playlist", selection: $playlist) {
                    Text("Choose").tag(UUID?.none)
                    ForEach(library.library.playlists) { Text($0.name).tag(UUID?.some($0.id)) }
                    ForEach(library.library.smartPlaylists) { Text($0.name).tag(UUID?.some($0.id)) }
                }
                Toggle("Shuffle", isOn: $shuffle)
                Button("Set alarm", systemImage: "alarm") { Task { await set() } }
                    .disabled(playlist == nil)
            }
            if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
        } header: {
            Text("Wake-up alarm (experimental)")
        } footer: {
            Text("Rings with the phone's alarm sound, even on silent, once or on the days chosen; its Play button opens the app and plays the playlist (an alarm cannot ring with a song).")
        }
    }

    /// One toggle per weekday, in the week's order; none chosen rings once.
    private var dayPicker: some View {
        let names = Calendar.current.veryShortWeekdaySymbols
        return HStack(spacing: 6) {
            ForEach(WakeTime.order(), id: \.self) { day in
                let on = days.contains(day)
                Button(names[day - 1]) {
                    if on { days.remove(day) } else { days.insert(day) }
                }
                .font(.footnote.bold())
                .frame(maxWidth: .infinity, minHeight: 32)
                .foregroundStyle(on ? Color.black : Color.primary)
                .background(on ? Color.appAccent : Color.secondary.opacity(0.2), in: .circle)
                .buttonStyle(.plain)
                .accessibilityLabel(Calendar.current.weekdaySymbols[day - 1])
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    /// When the alarm rings next, if one is set: a repeating one until it is cancelled, a
    /// one-time one until it has rung.
    private var setAlarm: Date? {
        guard !alarmId.isEmpty else { return nil }
        let repeating = WakeTime.days(from: alarmDays)
        if repeating.isEmpty {
            return alarmDate > Date().timeIntervalSince1970 ? Date(timeIntervalSince1970: alarmDate) : nil
        }
        let first = Date(timeIntervalSince1970: alarmDate)
        let parts = Calendar.current.dateComponents([.hour, .minute], from: first)
        return WakeTime.next(hour: parts.hour ?? 7, minute: parts.minute ?? 0, days: repeating, after: Date())
    }

    private var playlistName: String? {
        guard let playlist else { return nil }
        return library.playlist(playlist)?.name ?? library.library.smartPlaylist(playlist)?.name
    }

    private func set() async {
        guard let playlist, let name = playlistName else { return }
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        let hour = parts.hour ?? 7, minute = parts.minute ?? 0
        let date = WakeTime.next(hour: hour, minute: minute, days: days, after: Date())
        let id = UUID()
        do {
            try await WakeAlarm.schedule(id: id, at: date, hour: hour, minute: minute, days: days,
                                         playlist: playlist, name: name, shuffle: shuffle)
            alarmId = id.uuidString
            alarmDate = date.timeIntervalSince1970
            alarmName = name
            alarmDays = WakeTime.text(of: days)
            message = nil
        } catch WakeAlarm.Problem.notAllowed {
            message = "Alarms are not allowed: turn them on in Settings → Apps → Music App."
        } catch {
            message = "The alarm could not be set: \(error.localizedDescription)"
        }
    }

    private func cancel() {
        if let id = UUID(uuidString: alarmId) { WakeAlarm.cancel(id: id) }
        alarmId = ""
        alarmDate = 0
        alarmDays = ""
        message = nil
    }
}
