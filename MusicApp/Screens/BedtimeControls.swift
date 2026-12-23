import MusicCore
import SwiftUI

/// Settings → Playback → Bedtime sleep timer: the switch and, when on, the night's hours and how
/// long music plays.
struct BedtimeControls: View {
    @AppStorage(BedtimeSettings.onKey) private var on = false
    @AppStorage(BedtimeSettings.startKey) private var start = BedtimeSettings.defaultStart
    @AppStorage(BedtimeSettings.endKey) private var end = BedtimeSettings.defaultEnd
    @AppStorage(BedtimeSettings.minutesKey) private var minutes = BedtimeSettings.defaultMinutes

    var body: some View {
        Toggle(isOn: $on) {
            Text("Bedtime sleep timer")
            Text("Starts by itself when music plays at night. Turned off, it stays off until the next night.")
        }
        if on {
            DatePicker("From", selection: clock($start), displayedComponents: .hourAndMinute)
            DatePicker("Until", selection: clock($end), displayedComponents: .hourAndMinute)
            Picker("Pause after", selection: $minutes) {
                ForEach(BedtimeSettings.minuteChoices, id: \.self) { Text("\($0) minutes").tag($0) }
            }
        }
    }

    /// Minutes after midnight as a time today, for the picker.
    private func clock(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: minutes.wrappedValue / 60, minute: minutes.wrappedValue % 60, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                minutes.wrappedValue = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            })
    }
}
