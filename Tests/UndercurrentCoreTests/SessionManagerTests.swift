import XCTest
@testable import UndercurrentCore

final class FakeClock: SessionClock {
    var now = Date(timeIntervalSince1970: 1000)
    var elapsedTime: TimeInterval = 0
    func advance(_ seconds: TimeInterval) { elapsedTime += seconds; now += seconds }
}

final class FakeWake: WakeControlling {
    var isActive = false
    var acquisitions = 0
    var releases = 0
    var shouldFail = false
    func acquire() throws {
        if shouldFail { throw TestFailure() }
        if !isActive { acquisitions += 1; isActive = true }
    }
    func release() { if isActive { releases += 1; isActive = false } }
}

final class FakeDisplays: DisplayControlling {
    var isDark = false
    var darkenCount = 0
    var restoreCount = 0
    var failDarken = false
    var failRestore = false
    func darken() throws {
        if failDarken { throw TestFailure() }
        darkenCount += 1
        isDark = true
    }
    func restore() throws {
        if failRestore { throw TestFailure() }
        if isDark { restoreCount += 1; isDark = false }
    }
}

struct TestFailure: Error {}

final class SessionManagerTests: XCTestCase {
    var clock: FakeClock!
    var wake: FakeWake!
    var displays: FakeDisplays!
    var running: Set<String>!
    var manager: SessionManager!
    var blackout: BlackoutController!

    override func setUp() {
        clock = FakeClock()
        wake = FakeWake()
        displays = FakeDisplays()
        running = ["test.app"]
        manager = SessionManager(wake: wake, clock: clock,
                                 applicationIsRunning: { [weak self] in self?.running.contains($0) ?? false })
        blackout = BlackoutController(displays: displays)
    }

    func testAllFourCombinationsAreIndependent() throws {
        for dark in [false, true] {
            for awake in [false, true] {
                try blackout.setEnabled(dark)
                if awake { try manager.start(.indefinite) } else { manager.end() }
                XCTAssertEqual(blackout.isDark, dark)
                XCTAssertEqual(wake.isActive, awake)
                XCTAssertEqual(manager.active != nil, awake)
            }
        }
    }

    func testBlackoutAloneDoesNotCreateWakeAssertion() throws {
        try blackout.toggle()
        XCTAssertTrue(displays.isDark)
        XCTAssertFalse(wake.isActive)
        XCTAssertNil(manager.active)
        XCTAssertEqual(wake.acquisitions, 0)
        try blackout.toggle()
        XCTAssertFalse(displays.isDark)
        XCTAssertEqual(wake.acquisitions, 0)
    }

    func testIndefiniteDoesNotExpireAndManualEndPreservesBlackout() throws {
        try blackout.setEnabled(true)
        try manager.start(.indefinite)
        clock.advance(1_000_000)
        manager.checkConditions()
        XCTAssertNotNil(manager.active)
        XCTAssertNil(manager.remaining)
        XCTAssertTrue(wake.isActive)
        manager.end()
        XCTAssertNil(manager.active)
        XCTAssertFalse(wake.isActive)
        XCTAssertTrue(displays.isDark)
        XCTAssertEqual(manager.lastEndReason, .manual)
        XCTAssertEqual(displays.restoreCount, 0)
    }

    func testMinutesExpireAtExactDeadlineWithoutRestoringBlackout() throws {
        try blackout.setEnabled(true)
        try manager.start(.duration(seconds: 300, label: "5 分钟"))
        clock.advance(299)
        manager.checkConditions()
        XCTAssertEqual(manager.remaining, 1)
        clock.advance(1)
        manager.checkConditions()
        XCTAssertNil(manager.active)
        XCTAssertFalse(wake.isActive)
        XCTAssertTrue(displays.isDark)
        XCTAssertEqual(manager.lastEndReason, .expired)
        XCTAssertEqual(displays.restoreCount, 0)
    }

    func testHoursUseFullDuration() throws {
        try manager.start(.duration(seconds: 7200, label: "2 小时"))
        clock.advance(3600)
        manager.checkConditions()
        XCTAssertEqual(manager.remaining, 3600)
        clock.advance(3600)
        manager.checkConditions()
        XCTAssertEqual(manager.lastEndReason, .expired)
    }

    func testWallClockChangesDoNotChangeTimer() throws {
        try manager.start(.duration(seconds: 60, label: "1 分钟"))
        clock.now += 86_400
        manager.checkConditions()
        XCTAssertEqual(manager.remaining, 60)
        clock.now -= 172_800
        clock.elapsedTime = 60
        manager.checkConditions()
        XCTAssertNil(manager.active)
    }

    func testApplicationExitEndsWakeAndPreservesBlackout() throws {
        try blackout.setEnabled(true)
        try manager.start(.application(bundleID: "test.app", name: "Test App"))
        clock.advance(86_400)
        manager.checkConditions()
        XCTAssertNotNil(manager.active)
        running.remove("test.app")
        manager.checkConditions()
        XCTAssertEqual(manager.lastEndReason, .applicationQuit)
        XCTAssertTrue(displays.isDark)
        XCTAssertFalse(wake.isActive)
    }

    func testOtherApplicationsDoNotEndTargetSession() throws {
        running.insert("other.app")
        try manager.start(.application(bundleID: "test.app", name: "Test App"))
        running.remove("other.app")
        manager.checkConditions()
        XCTAssertNotNil(manager.active)
    }

    func testMissingApplicationDoesNotReplaceExistingSession() throws {
        try manager.start(.indefinite)
        XCTAssertThrowsError(try manager.start(.application(bundleID: "missing.app", name: "Missing")))
        XCTAssertEqual(manager.active?.policy, .indefinite)
        XCTAssertTrue(wake.isActive)
    }

    func testInvalidDurationsHaveNoSideEffects() {
        for seconds in [0, -1, .infinity, .nan, SessionManager.maximumDuration + 1] {
            XCTAssertThrowsError(try manager.start(.duration(seconds: seconds, label: "invalid")))
        }
        XCTAssertNil(manager.active)
        XCTAssertEqual(wake.acquisitions, 0)
        XCTAssertEqual(displays.darkenCount, 0)
    }

    func testBlackoutChangesPreserveWakeDeadlineAndAssertion() throws {
        try manager.start(.duration(seconds: 120, label: "2 分钟"))
        let originalStart = manager.active!.startedAt
        clock.advance(30)
        try blackout.setEnabled(true)
        XCTAssertTrue(displays.isDark)
        XCTAssertEqual(manager.remaining, 90)
        XCTAssertEqual(manager.active?.startedAt, originalStart)
        try blackout.restore()
        XCTAssertFalse(displays.isDark)
        XCTAssertTrue(wake.isActive)
        XCTAssertEqual(wake.acquisitions, 1)
        XCTAssertEqual(wake.releases, 0)
    }

    func testReplacingWakeSessionDoesNotTouchDisplaysOrAccumulateAssertions() throws {
        try blackout.setEnabled(true)
        try manager.start(.indefinite)
        try manager.start(.duration(seconds: 600, label: "10 分钟"))
        try manager.start(.application(bundleID: "test.app", name: "Test"))
        XCTAssertEqual(wake.acquisitions, 1)
        XCTAssertEqual(wake.releases, 0)
        XCTAssertTrue(displays.isDark)
        XCTAssertEqual(displays.darkenCount, 1)
        XCTAssertEqual(displays.restoreCount, 0)
    }

    func testBlackoutFailureDoesNotChangeWakeSession() throws {
        try manager.start(.duration(seconds: 60, label: "1 分钟"))
        clock.advance(10)
        displays.failDarken = true
        XCTAssertThrowsError(try blackout.toggle())
        XCTAssertEqual(manager.remaining, 50)
        XCTAssertTrue(wake.isActive)
        XCTAssertFalse(displays.isDark)
    }

    func testRestoreFailureDoesNotPreventEndingWakeSession() throws {
        try blackout.setEnabled(true)
        try manager.start(.indefinite)
        displays.failRestore = true
        XCTAssertThrowsError(try blackout.restore())
        XCTAssertTrue(wake.isActive)
        manager.end()
        XCTAssertNil(manager.active)
        XCTAssertFalse(wake.isActive)
        XCTAssertTrue(displays.isDark)
    }

    func testPowerFailureDoesNotRestoreBlackout() throws {
        try blackout.setEnabled(true)
        wake.shouldFail = true
        XCTAssertThrowsError(try manager.start(.indefinite))
        XCTAssertNil(manager.active)
        XCTAssertTrue(displays.isDark)
    }

    func testRepeatedEndIsSafeAndDoesNotRestoreBlackout() throws {
        try blackout.setEnabled(true)
        try manager.start(.indefinite)
        manager.end()
        manager.end()
        XCTAssertEqual(wake.releases, 1)
        XCTAssertEqual(displays.restoreCount, 0)
    }

    func testIndependentChangeCallbacks() throws {
        var wakeChanges = 0
        var blackChanges = 0
        manager.onChange = { wakeChanges += 1 }
        blackout.onChange = { blackChanges += 1 }
        try manager.start(.indefinite)
        try blackout.toggle()
        manager.end()
        XCTAssertEqual(wakeChanges, 2)
        XCTAssertEqual(blackChanges, 1)
    }
}
