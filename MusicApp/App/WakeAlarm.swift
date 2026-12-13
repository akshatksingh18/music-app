import AlarmKit
import AppIntents
import MusicCore
import SwiftUI

// Experimental wake-up alarm (AlarmKit): rings with the phone's alarm sound at a clock time; its
// Play button opens the app and plays a phone playlist or smart playlist. An alarm's sound cannot
// be a song, and the page needs the app open to play. One alarm at a time; Settings sets it.

struct WakeAlarmMetadata: AlarmMetadata {}

enum WakeAlarm {
    static let idKey = "wakeAlarmId"
    static let dateKey = "wakeAlarmDate"
    static let nameKey = "wakeAlarmPlaylist"

    enum Problem: Error {
        case notAllowed
    }

    /// Asks once for permission, then schedules the alarm; throws when it is not allowed.
    static func schedule(id: UUID, at date: Date, playlist: UUID, name: String) async throws {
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
        let configuration = AlarmManager.AlarmConfiguration<WakeAlarmMetadata>(
            schedule: .fixed(date), attributes: attributes,
            secondaryIntent: PlayWakeAlarmIntent(playlistId: playlist.uuidString))
        _ = try await manager.schedule(id: id, configuration: configuration)
    }

    static func cancel(id: UUID) {
        try? AlarmManager.shared.cancel(id: id)
    }
}

/// The alarm's Play button: opens the app and plays the chosen playlist from the top.
struct PlayWakeAlarmIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Play Wake-up Playlist"
    static let openAppWhenRun = true
    static let isDiscoverable = false

    @Parameter(title: "Playlist ID")
    var playlistId: String

    init() {}

    init(playlistId: String) {
        self.playlistId = playlistId
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let model = try await readyModel()
        guard let id = UUID(uuidString: playlistId), model.music.playLocalPlaylist(id, shuffled: false) != nil else {
            throw MusicIntentError.empty("The wake-up playlist is empty or was deleted.")
        }
        return .result()
    }
}

/// Settings → Wake-up alarm: a time and a playlist, or the alarm that is set and Cancel.
struct WakeAlarmSection: View {
    @Environment(LibraryStore.self) private var library
    @AppStorage(WakeAlarm.idKey) private var alarmId = ""
    @AppStorage(WakeAlarm.dateKey) private var alarmDate: Double = 0
    @AppStorage(WakeAlarm.nameKey) private var alarmName = ""
    @State private var time = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var playlist: UUID?
    @State private var message: String?

    var body: some View {
        Section {
            if let set = setAlarm {
                LabeledContent("Rings \(set.formatted(date: .omitted, time: .shortened))", value: alarmName)
                Text(WakeTime.until(set, from: Date())).font(.footnote).foregroundStyle(.secondary)
                Button("Cancel alarm", systemImage: "alarm.waves.left.and.right", role: .destructive) { cancel() }
            } else {
                DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                Picker("Playlist", selection: $playlist) {
                    Text("Choose").tag(UUID?.none)
                    ForEach(library.library.playlists) { Text($0.name).tag(UUID?.some($0.id)) }
                    ForEach(library.library.smartPlaylists) { Text($0.name).tag(UUID?.some($0.id)) }
                }
                Button("Set alarm", systemImage: "alarm") { Task { await set() } }
                    .disabled(playlist == nil)
            }
            if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
        } header: {
            Text("Wake-up alarm (experimental)")
        } footer: {
            Text("Rings with the phone's alarm sound, even on silent; its Play button opens the app and plays the playlist (an alarm cannot ring with a song).")
        }
    }

    /// The alarm still to ring, if any.
    private var setAlarm: Date? {
        guard !alarmId.isEmpty, alarmDate > Date().timeIntervalSince1970 else { return nil }
        return Date(timeIntervalSince1970: alarmDate)
    }

    private var playlistName: String? {
        guard let playlist else { return nil }
        return library.playlist(playlist)?.name ?? library.library.smartPlaylist(playlist)?.name
    }

    private func set() async {
        guard let playlist, let name = playlistName else { return }
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        let date = WakeTime.next(hour: parts.hour ?? 7, minute: parts.minute ?? 0, after: Date())
        let id = UUID()
        do {
            try await WakeAlarm.schedule(id: id, at: date, playlist: playlist, name: name)
            alarmId = id.uuidString
            alarmDate = date.timeIntervalSince1970
            alarmName = name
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
        message = nil
    }
}
