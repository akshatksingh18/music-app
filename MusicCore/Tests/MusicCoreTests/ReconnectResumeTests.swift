import Foundation
import XCTest
@testable import MusicCore

/// Resume on reconnect after headphones, Bluetooth or the car went away.
final class ReconnectResumeTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_799_604_000)

    func testHeadphonesBackSoonResumeOnce() {
        var resume = ReconnectResume()
        resume.disconnected(wasPlaying: true, now: now)
        XCTAssertTrue(resume.connected(portType: "BluetoothA2DPOutput", enabled: true, now: now.addingTimeInterval(60)))
        XCTAssertFalse(resume.connected(portType: "BluetoothA2DPOutput", enabled: true, now: now.addingTimeInterval(70)), "once")
    }

    func testTheSpeakerOrAirPlayNeverResumesAndKeepsItWaiting() {
        var resume = ReconnectResume()
        resume.disconnected(wasPlaying: true, now: now)
        XCTAssertFalse(resume.connected(portType: "Speaker", enabled: true, now: now.addingTimeInterval(5)))
        XCTAssertFalse(resume.connected(portType: "AirPlay", enabled: true, now: now.addingTimeInterval(6)))
        XCTAssertTrue(resume.connected(portType: "CarAudio", enabled: true, now: now.addingTimeInterval(30)), "still waiting for headphones or the car")
    }

    func testNoResumeWhenPausedBeforeAfterAPlayOrPauseTooLateOrSwitchedOff() {
        var resume = ReconnectResume()
        resume.disconnected(wasPlaying: false, now: now)
        XCTAssertFalse(resume.connected(portType: "Headphones", enabled: true, now: now.addingTimeInterval(5)), "was not playing")
        resume.disconnected(wasPlaying: true, now: now)
        resume.userActed()
        XCTAssertFalse(resume.connected(portType: "Headphones", enabled: true, now: now.addingTimeInterval(5)), "his own press stands")
        resume.disconnected(wasPlaying: true, now: now)
        XCTAssertFalse(resume.connected(portType: "Headphones", enabled: true, now: now.addingTimeInterval(ReconnectResume.window + 1)), "too late")
        resume.disconnected(wasPlaying: true, now: now)
        XCTAssertFalse(resume.connected(portType: "Headphones", enabled: false, now: now.addingTimeInterval(5)), "switched off")
        XCTAssertNil(resume.pausedAt)
    }

    func testPersonalOutputs() {
        for port in ["Headphones", "BluetoothA2DPOutput", "BluetoothHFP", "BluetoothLE", "CarAudio", "USBAudio"] {
            XCTAssertTrue(ReconnectResume.isPersonal(port), port)
        }
        for port in ["Speaker", "Receiver", "AirPlay", "HDMI", ""] {
            XCTAssertFalse(ReconnectResume.isPersonal(port), port)
        }
    }
}
