import XCTest
@testable import UndercurrentCore

final class AdvancedSessionTests: XCTestCase {
    let a = ApplicationTarget(bundleID: "app.a", name: "TRAE")
    let b = ApplicationTarget(bundleID: "app.b", name: "Chrome")
    let c = ApplicationTarget(bundleID: "app.c", name: "iTerm")

    func testMultipleAppsContinueUntilTheLastTargetExits() throws {
        let wake = FakeWake()
        var running: Set<String> = [a.bundleID, b.bundleID]
        let manager = SessionManager(wake: wake, applicationIsRunning: { running.contains($0) })
        try manager.start(.applications([a, b, c]))
        XCTAssertEqual(manager.runningApplications.count, 2)
        running.remove(a.bundleID)
        manager.checkConditions()
        XCTAssertTrue(wake.isActive)
        XCTAssertEqual(manager.runningApplications.count, 1)
        running.remove(b.bundleID)
        manager.checkConditions()
        XCTAssertFalse(wake.isActive)
        XCTAssertEqual(manager.lastEndReason, .applicationQuit)
    }

    func testDuplicateTargetsAreCountedOnceAndEmptySelectionIsRejected() throws {
        let manager = SessionManager(wake: FakeWake(), applicationIsRunning: { _ in true })
        try manager.start(.applications([a, a, b]))
        XCTAssertEqual(manager.active?.policy.applicationTargets.count, 2)
        XCTAssertThrowsError(try manager.start(.applications([])))
        XCTAssertEqual(manager.active?.policy.applicationTargets.count, 2)
    }

    func testNoRunningTargetPreservesExistingSession() throws {
        let manager = SessionManager(wake: FakeWake(), applicationIsRunning: { _ in false })
        try manager.start(.indefinite)
        XCTAssertThrowsError(try manager.start(.applications([a, b])))
        XCTAssertEqual(manager.active?.policy, .indefinite)
    }

    func testUsageDoesNotCountIdleTimeOrDoubleCountReplacementsAndCheckpoints() throws {
        let clock = FakeClock()
        let manager = SessionManager(wake: FakeWake(), clock: clock, initialAccumulatedDuration: 100,
                                     applicationIsRunning: { _ in true })
        var persisted: Double = 0
        manager.onUsageCheckpoint = { persisted = $0 }
        clock.advance(50)
        XCTAssertEqual(manager.accumulatedDuration, 100)
        try manager.start(.indefinite)
        clock.advance(10)
        manager.checkpointUsage()
        XCTAssertEqual(persisted, 110)
        try manager.start(.applications([a]))
        clock.advance(5)
        XCTAssertEqual(manager.accumulatedDuration, 115)
        manager.end()
        clock.advance(50)
        XCTAssertEqual(manager.accumulatedDuration, 115)
        XCTAssertEqual(persisted, 115)
        let restarted = SessionManager(wake: FakeWake(), initialAccumulatedDuration: persisted, applicationIsRunning: { _ in true })
        XCTAssertEqual(restarted.accumulatedDuration, 115)
    }

    func testBlackoutAndFailedWakeDoNotCountUsage() throws {
        let clock = FakeClock()
        let wake = FakeWake()
        let manager = SessionManager(wake: wake, clock: clock, applicationIsRunning: { _ in true })
        let blackout = BlackoutController(displays: FakeDisplays())
        try blackout.toggle()
        clock.advance(100)
        wake.shouldFail = true
        XCTAssertThrowsError(try manager.start(.indefinite))
        clock.advance(100)
        XCTAssertEqual(manager.accumulatedDuration, 0)
    }

    func testThreeLevelSelectionStaysOnOriginalDurationAsCountdownChanges() throws {
        let clock = FakeClock()
        let choice = DurationChoice(value: 2, unit: .hours)
        let manager = SessionManager(wake: FakeWake(), clock: clock, applicationIsRunning: { _ in true })
        try manager.start(.duration(seconds: choice.seconds, label: choice.label), durationChoice: choice)
        clock.advance(3600)
        let presentation = SessionPresentation(session: manager.active, remaining: manager.remaining, runningCount: 0)
        XCTAssertEqual(presentation.header, "休眠 · 剩余 01:00:00")
        XCTAssertEqual(presentation.conditionTitle, "保持方式：2 小时")
        XCTAssertEqual(presentation.branch, .hours)
        XCTAssertTrue(presentation.selects(choice))
        XCTAssertFalse(presentation.selects(.init(value: 1, unit: .hours)))
        manager.end()
        let off = SessionPresentation(session: manager.active, remaining: manager.remaining, runningCount: 0)
        XCTAssertNil(off.branch)
        XCTAssertFalse(off.selects(choice))
    }

    func testCustomChoiceDoesNotSelectAnEqualPreset() throws {
        let choice = DurationChoice(value: 2, unit: .hours, isCustom: true)
        let manager = SessionManager(wake: FakeWake(), applicationIsRunning: { _ in true })
        try manager.start(.duration(seconds: choice.seconds, label: choice.label), durationChoice: choice)
        let presentation = SessionPresentation(session: manager.active, remaining: manager.remaining, runningCount: 0)
        XCTAssertTrue(presentation.selects(choice))
        XCTAssertFalse(presentation.selects(.init(value: 2, unit: .hours)))
        XCTAssertThrowsError(try manager.start(.duration(seconds: 60, label: "invalid"), durationChoice: choice))
    }

    func testAppSummaryCountsSelectedAndCurrentlyRunningTargets() throws {
        let manager = SessionManager(wake: FakeWake(), applicationIsRunning: { $0 != self.c.bundleID })
        try manager.start(.applications([a, b, c]))
        let presentation = SessionPresentation(session: manager.active, remaining: nil, runningCount: manager.runningApplications.count)
        XCTAssertEqual(presentation.header, "休眠 · 3 个 App，2 个运行中")
        XCTAssertEqual(presentation.branch, .applications)
        XCTAssertEqual(presentation.applicationTitle, "当 App 正在运行时（3 个）…")
    }

    func testSearchAndFiltersPreserveSelections() {
        var selection = ApplicationSelection(targets: [a, b])
        let candidates = [ApplicationCandidate(target: a, isRunning: true),
                          ApplicationCandidate(target: b, isRunning: false),
                          ApplicationCandidate(target: c, isRunning: true)]
        XCTAssertEqual(selection.filtered(candidates, query: "tra", filter: .all).map(\.target), [a])
        XCTAssertEqual(selection.filtered(candidates, query: "", filter: .running).count, 2)
        XCTAssertEqual(selection.filtered(candidates, query: "", filter: .selected).count, 2)
        XCTAssertTrue(selection.filtered(candidates, query: "no-match", filter: .selected).isEmpty)
        XCTAssertEqual(selection.targets.count, 2)
        selection.toggle(c)
        XCTAssertEqual(selection.targets.count, 3)
        selection.toggle(b)
        XCTAssertFalse(selection.contains(b.bundleID))
    }

    func testMultipleAppCLIAndDurationChoiceRoundTrip() throws {
        let request = try ControlRequest.parse(["--start", "apps", "app.a", "app.b"])
        XCTAssertEqual(request.policy?.applicationTargets.count, 2)
        let hours = try ControlRequest.parse(["--start", "hours", "2"])
        let decoded = try JSONDecoder().decode(ControlRequest.self, from: JSONEncoder().encode(hours))
        XCTAssertEqual(decoded.durationChoice, DurationChoice(value: 2, unit: .hours))
    }
}
