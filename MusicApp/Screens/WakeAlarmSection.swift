import MusicCore
import SwiftUI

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
        let clock = WakeAlarm.clock(of: Date(timeIntervalSince1970: alarmDate))
        return WakeTime.next(hour: clock.hour, minute: clock.minute, days: repeating, after: Date())
    }

    private var playlistName: String? {
        guard let playlist else { return nil }
        return library.playlist(playlist)?.name ?? library.library.smartPlaylist(playlist)?.name
    }

    private func set() async {
        guard let playlist, let name = playlistName else { return }
        let (hour, minute) = WakeAlarm.clock(of: time)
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
