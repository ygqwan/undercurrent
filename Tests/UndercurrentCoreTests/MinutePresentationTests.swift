import XCTest
@testable import UndercurrentCore

final class MinutePresentationTests: XCTestCase {
    func testMinuteDisplayRoundsUpWithoutChangingDeadline() throws {
        XCTAssertEqual(SessionPresentation.minuteClockText(0), "0分钟")
        XCTAssertEqual(SessionPresentation.minuteClockText(1), "1分钟")
        XCTAssertEqual(SessionPresentation.minuteClockText(61), "2分钟")
        XCTAssertEqual(SessionPresentation.minuteClockText(3599), "1小时")
        XCTAssertEqual(SessionPresentation.minuteClockText(3601), "1小时1分钟")
        XCTAssertEqual(SessionPresentation.minuteClockText(8760 * 3600), "8760小时")
        let clock = FakeClock()
        let manager = SessionManager(wake: FakeWake(), clock: clock, applicationIsRunning: { _ in true })
        try manager.start(.duration(seconds: 2, label: "2 秒"))
        XCTAssertEqual(SessionPresentation.minuteClockText(manager.remaining!), "1分钟")
        clock.advance(2)
        manager.checkConditions()
        XCTAssertNil(manager.active)
        XCTAssertEqual(manager.lastEndReason, .expired)
    }
    func testMinuteBoundaryScheduling() throws {
        XCTAssertNil(SessionPresentation.nextMinuteChange(after: 0))
        XCTAssertNil(SessionPresentation.nextMinuteChange(after: .infinity))
        XCTAssertEqual(try XCTUnwrap(SessionPresentation.nextMinuteChange(after: 130)), 10.01, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(SessionPresentation.nextMinuteChange(after: 120)), 60.01, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(SessionPresentation.nextMinuteChange(after: 12)), 12.01, accuracy: 0.001)
    }
}
