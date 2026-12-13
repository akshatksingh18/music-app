import Foundation
import MusicCore
import XCTest

/// After a call, Siri or an alarm, only music that was playing plays again.
final class InterruptionResumeTests: XCTestCase {
    func testOnlyMusicPlayingWhenTheCallCameResumes() {
        var resume = InterruptionResume()
        resume.began(wasPlaying: true, appWasSuspended: false)
        XCTAssertTrue(resume.ended(shouldResume: true))
        XCTAssertFalse(resume.ended(shouldResume: true), "answers once")

        resume.began(wasPlaying: false, appWasSuspended: false)
        XCTAssertFalse(resume.ended(shouldResume: true), "a paused song stays paused after the call")

        resume.began(wasPlaying: true, appWasSuspended: false)
        XCTAssertFalse(resume.ended(shouldResume: false), "iOS said not to resume")
    }

    func testHisOwnPressAndALateSuspendedReportChangeNothing() {
        var resume = InterruptionResume()
        resume.began(wasPlaying: true, appWasSuspended: false)
        resume.userActed()
        XCTAssertFalse(resume.ended(shouldResume: true), "he played or paused during the call")

        resume.began(wasPlaying: true, appWasSuspended: false)
        resume.began(wasPlaying: false, appWasSuspended: true)
        XCTAssertTrue(resume.ended(shouldResume: true), "a report only because the app was suspended is ignored")
    }

    func testASongStoppedByTheInterruptionItselfCountsAsPlaying() {
        let now = Date(timeIntervalSince1970: 1_000)
        XCTAssertTrue(InterruptionResume.wasPlaying(isPlaying: true, stoppedAt: nil, now: now))
        XCTAssertTrue(InterruptionResume.wasPlaying(isPlaying: false, stoppedAt: now.addingTimeInterval(-1), now: now))
        XCTAssertFalse(InterruptionResume.wasPlaying(isPlaying: false, stoppedAt: now.addingTimeInterval(-30), now: now))
        XCTAssertFalse(InterruptionResume.wasPlaying(isPlaying: false, stoppedAt: nil, now: now))
    }
}
