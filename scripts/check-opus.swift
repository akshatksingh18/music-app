// Proves on the macOS runner that Apple's own decoder plays what OpusRepackager writes: repackages
// a WebM/Opus file as CAF, asks AVFoundation whether it plays and how long it is, and decodes all
// of it. Built in CI together with the repackager's source:
//   xcrun --sdk macosx swiftc -parse-as-library MusicCore/Sources/MusicCore/OpusRepackager.swift \
//     scripts/check-opus.swift -o check-opus && ./check-opus <in.webm> <out.caf>
import AVFoundation
import Foundation

@main
struct CheckOpus {
    static func main() async throws {
        let arguments = CommandLine.arguments
        guard arguments.count == 3 else {
            print("usage: check-opus <in.webm> <out.caf>")
            exit(2)
        }
        let output = URL(fileURLWithPath: arguments[2])
        let audio = try OpusRepackager.extract(webM: Data(contentsOf: URL(fileURLWithPath: arguments[1])))
        try OpusRepackager.caf(audio).write(to: output)

        let asset = AVURLAsset(url: output)
        let playable = try await asset.load(.isPlayable)
        let duration = try await asset.load(.duration).seconds

        let file = try AVAudioFile(forReading: output)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length) + 4096) else {
            print("could not make a buffer")
            exit(1)
        }
        try file.read(into: buffer)

        let expected = audio.totalFrames - audio.preSkip
        print("packets=\(audio.packets.count) playable=\(playable) duration=\(duration) s decoded=\(buffer.frameLength) expected=\(expected) format=\(file.processingFormat)")
        guard playable, abs(duration - audio.seconds) < 0.05, abs(Int(buffer.frameLength) - expected) <= 960 else {
            print("Apple's decoder did not play the repackaged file as expected")
            exit(1)
        }
        print("OK: Apple's decoder plays the repackaged Opus")
    }
}
