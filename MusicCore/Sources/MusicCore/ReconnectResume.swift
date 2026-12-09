import Foundation

/// Resume on reconnect: music that paused because headphones, a Bluetooth speaker or the car
/// went away plays again when headphones, Bluetooth or the car come back within `window`,
/// unless Akshat played or paused it himself in between. The phone speaker or AirPlay coming
/// on never resumes it.
public struct ReconnectResume: Equatable, Sendable {
    /// As long as the keep-alive grace (the app may be suspended after that while paused).
    public static let window: TimeInterval = KeepAlivePolicy.grace

    /// When playing music paused because its output went away; nil otherwise.
    public private(set) var pausedAt: Date?

    public init() {}

    /// The output went away (the app pauses): remember it only if music was playing.
    public mutating func disconnected(wasPlaying: Bool, now: Date) {
        pausedAt = wasPlaying ? now : nil
    }

    /// Akshat played or paused himself: his choice stands.
    public mutating func userActed() {
        pausedAt = nil
    }

    /// An output came on: whether to play again. A personal output answers once either way.
    public mutating func connected(portType: String, enabled: Bool, now: Date) -> Bool {
        guard Self.isPersonal(portType) else { return false }
        defer { pausedAt = nil }
        guard enabled, let pausedAt else { return false }
        return now.timeIntervalSince(pausedAt) <= Self.window
    }

    /// Headphones, Bluetooth (A2DP, hands-free, LE), CarPlay or USB audio: `AVAudioSession.Port`
    /// raw values.
    public static func isPersonal(_ portType: String) -> Bool {
        ["Headphones", "BluetoothA2DPOutput", "BluetoothHFP", "BluetoothLE", "CarAudio", "USBAudio"].contains(portType)
    }
}
