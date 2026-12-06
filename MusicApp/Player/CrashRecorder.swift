import Foundation
import MetricKit

/// Turns the crash reports iOS hands over on the next launch (MetricKit) into short lines for
/// the Tests log: what killed the app and the first frames of the thread that crashed. Nothing
/// leaves the phone. MetricKit calls in on its own queue, so this class is not main-actor bound.
final class CrashRecorder: NSObject, MXMetricManagerSubscriber {
    private let report: @Sendable ([String]) -> Void

    init(report: @escaping @Sendable ([String]) -> Void) {
        self.report = report
        super.init()
        MXMetricManager.shared.add(self)
    }

    deinit {
        MXMetricManager.shared.remove(self)
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let lines = payloads.flatMap { payload in
            (payload.crashDiagnostics ?? []).map { Self.describe($0, at: payload.timeStampEnd) }
        }
        if !lines.isEmpty { report(lines) }
    }

    static func describe(_ crash: MXCrashDiagnostic, at date: Date) -> String {
        var parts = ["Crash before this launch (\(crash.applicationVersion), ending \(date.formatted(date: .omitted, time: .standard)))"]
        if let signal = crash.signal { parts.append("signal \(signal)") }
        if let type = crash.exceptionType { parts.append("exception type \(type)") }
        if let code = crash.exceptionCode { parts.append("code \(code)") }
        if let reason = crash.terminationReason, !reason.isEmpty { parts.append("reason: \(reason)") }
        if let message = crash.exceptionReason?.composedMessage, !message.isEmpty {
            parts.append("exception: \(crash.exceptionReason?.className ?? "") \(message)")
        }
        let frames = CrashStack.crashedFrames(from: crash.callStackTree.jsonRepresentation())
        if !frames.isEmpty { parts.append("stack: " + frames.joined(separator: " < ")) }
        return parts.joined(separator: "; ")
    }
}

/// Reads MetricKit's call stack JSON: the attributed (crashed) thread's frames, innermost first,
/// as `binary+offset`. Offsets into MusicApp are symbolicated with the build's dSYM.
enum CrashStack {
    static func crashedFrames(from json: Data, limit: Int = 14) -> [String] {
        guard let object = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let stacks = ((object["callStackTree"] as? [String: Any]) ?? object)["callStacks"] as? [[String: Any]] else { return [] }
        let stack = stacks.first { ($0["threadAttributed"] as? Bool) == true } ?? stacks.first
        var frames: [String] = []
        var level = stack?["callStackRootFrames"] as? [[String: Any]] ?? []
        while let frame = level.first, frames.count < limit {
            let binary = frame["binaryName"] as? String ?? "?"
            let offset = (frame["offsetIntoBinaryTextSegment"] as? NSNumber)?.intValue ?? 0
            frames.append("\(binary)+0x\(String(offset, radix: 16))")
            level = frame["subFrames"] as? [[String: Any]] ?? []
        }
        return frames
    }
}
