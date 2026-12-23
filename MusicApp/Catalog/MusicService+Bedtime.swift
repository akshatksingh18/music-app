import Foundation
import MusicCore

/// The bedtime sleep timer's settings (Settings → Playback), kept on the phone. Off at first.
enum BedtimeSettings {
    static let onKey = "bedtimeOn"
    static let startKey = "bedtimeStart"
    static let endKey = "bedtimeEnd"
    static let minutesKey = "bedtimeMinutes"
    /// When a sleep timer was last turned off by hand.
    static let turnedOffKey = "bedtimeTurnedOff"

    static let defaultStart = 22 * 60
    static let defaultEnd = 5 * 60
    static let defaultMinutes = 45
    static let minuteChoices = [15, 30, 45, 60, 90]
}

extension MusicService {
    /// A song started: in the bedtime hours, with no timer running, the sleep timer starts. One
    /// turned off by hand stays off for that night; one that ran out starts again with the next
    /// song, so music played later that night also ends.
    func startBedtimeTimer(now: Date = Date()) {
        let defaults = UserDefaults.standard
        guard sleepTimer == nil, defaults.bool(forKey: BedtimeSettings.onKey) else { return }
        func saved(_ key: String, _ fallback: Int) -> Int { defaults.object(forKey: key) as? Int ?? fallback }
        let bedtime = Bedtime(start: saved(BedtimeSettings.startKey, BedtimeSettings.defaultStart),
                              end: saved(BedtimeSettings.endKey, BedtimeSettings.defaultEnd))
        guard bedtime.starts(at: now, turnedOff: defaults.object(forKey: BedtimeSettings.turnedOffKey) as? Date) else { return }
        let ends = now.addingTimeInterval(Double(saved(BedtimeSettings.minutesKey, BedtimeSettings.defaultMinutes)) * 60)
        setSleepTimer(.at(ends))
        library.notify("Bedtime: music pauses at \(ends.formatted(date: .omitted, time: .shortened))") { [weak self] in
            self?.setSleepTimer(nil)
        }
    }
}
