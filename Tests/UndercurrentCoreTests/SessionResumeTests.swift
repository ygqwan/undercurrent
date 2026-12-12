import XCTest
@testable import UndercurrentCore

final class SessionResumeTests: XCTestCase {
    func testSavedStateCarriesIndependentBlackoutAcrossUpdates() throws {
        let data = Data("""
        {"dark":true,"wakeEnabled":false,"configuration":{"kind":"indefinite"},"session":{"active":false}}
        """.utf8)
        let request = try ControlRequest.fromSavedState(data)
        XCTAssertEqual(request.resumeEnabled, false)
        XCTAssertEqual(request.resumeBlackout, true)
        let decoded = try JSONDecoder().decode(ControlRequest.self, from: JSONEncoder().encode(request))
        XCTAssertEqual(decoded.resumeBlackout, true)
    }
    func testEightHourResumeKeepsOriginalExpirationAndChoice() throws {
        let clock = FakeClock()
        clock.now = Date(timeIntervalSince1970: 1180)
        let manager = SessionManager(wake: FakeWake(), clock: clock, initialAccumulatedDuration: 120,
                                     applicationIsRunning: { _ in true })
        let controller = WakeSessionController(manager: manager)
        let choice = DurationChoice(value: 8, unit: .hours)
        let originalStart = Date(timeIntervalSince1970: 1000)
        let originalEnd = originalStart.addingTimeInterval(28800)
        try controller.resume(.init(policy: .duration(seconds: 28800, label: choice.label), durationChoice: choice),
                              enabled: true, startedAt: originalStart, expiresAt: originalEnd)
        XCTAssertEqual(manager.active?.startedAt, originalStart)
        XCTAssertEqual(manager.active?.expiresAt, originalEnd)
        XCTAssertEqual(manager.remaining, 28620)
        XCTAssertEqual(controller.configuration.durationChoice, choice)
        clock.advance(10)
        XCTAssertEqual(manager.accumulatedDuration, 130)
    }
    func testExpiredResumeDoesNotRestartTheTimer() throws {
        let clock = FakeClock()
        let wake = FakeWake()
        let manager = SessionManager(wake: wake, clock: clock, applicationIsRunning: { _ in true })
        let controller = WakeSessionController(manager: manager)
        let choice = DurationChoice(value: 8, unit: .hours)
        try controller.resume(.init(policy: .duration(seconds: 28800, label: choice.label), durationChoice: choice),
                              enabled: true, startedAt: clock.now.addingTimeInterval(-28801), expiresAt: clock.now.addingTimeInterval(-1))
        XCTAssertFalse(controller.isEnabled)
        XCTAssertEqual(wake.acquisitions, 0)
        XCTAssertEqual(manager.lastEndReason, .expired)
        XCTAssertEqual(controller.configuration.durationChoice, choice)
    }
    func testSavedStateParserKeepsDeadlineAndConfiguration() throws {
        let data = Data("""
        {"wakeEnabled":true,"configuration":{"kind":"duration","title":"8 小时","durationSeconds":28800,"durationChoice":{"value":8,"unit":"hours","isCustom":false}},"session":{"active":true,"startedAt":"2026-12-11T02:52:31Z","expiresAt":"2026-12-11T10:52:31Z"}}
        """.utf8)
        let request = try ControlRequest.fromSavedState(data)
        XCTAssertEqual(request.action, .resume)
        XCTAssertEqual(request.durationChoice, .init(value: 8, unit: .hours))
        XCTAssertEqual(request.resumeExpiresAt?.timeIntervalSince(request.resumeStartedAt!), 28800)
        let decoded = try JSONDecoder().decode(ControlRequest.self, from: JSONEncoder().encode(request))
        XCTAssertEqual(decoded.resumeExpiresAt, request.resumeExpiresAt)
    }
    func testMissingActiveDeadlineIsRejected() {
        let data = Data("""
        {"wakeEnabled":true,"configuration":{"kind":"duration","title":"8 小时","durationSeconds":28800},"session":{"active":true}}
        """.utf8)
        XCTAssertThrowsError(try ControlRequest.fromSavedState(data))
    }
    func testResumeWaitingPreservesNextDefaultWithoutAcquiringWake() throws {
        let manager = SessionManager(wake: FakeWake(), clock: FakeClock(), applicationIsRunning: { _ in false })
        let controller = WakeSessionController(manager: manager)
        let app = WakeConfiguration(policy: .applications([.init(bundleID: "example.editor", name: "Editor")]))
        try controller.resume(app, enabled: true, startedAt: nil, expiresAt: nil, nextDefault: .init(), waiting: true)
        XCTAssertTrue(controller.isWaitingForApplication)
        XCTAssertNil(manager.active)
        XCTAssertEqual(controller.configuration, app)
        try controller.setEnabled(false)
        XCTAssertEqual(controller.configuration.policy, .indefinite)
    }

    func testClockTextDoesNotShortenHoursMinutesOrSeconds() {
        XCTAssertEqual(SessionPresentation.clockText(28800), "08:00:00")
        XCTAssertEqual(SessionPresentation.clockText(28799), "07:59:59")
        XCTAssertEqual(SessionPresentation.clockText(8760 * 3600), "8760:00:00")
    }
}
