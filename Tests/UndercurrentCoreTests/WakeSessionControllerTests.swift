import XCTest
@testable import UndercurrentCore

final class WakeSessionControllerTests: XCTestCase {
    var clock: FakeClock!
    var wake: FakeWake!
    var manager: SessionManager!
    var controller: WakeSessionController!
    var running: Set<String>!
    let choice = DurationChoice(value: 2, unit: .hours)

    override func setUp() {
        clock = FakeClock()
        wake = FakeWake()
        running = []
        manager = SessionManager(wake: wake, clock: clock,
                                 applicationIsRunning: { [weak self] in self?.running.contains($0) ?? false })
        controller = WakeSessionController(manager: manager)
    }
    private var twoHours: WakeConfiguration {
        .init(policy: .duration(seconds: choice.seconds, label: choice.label), durationChoice: choice)
    }

    func testWakePreservesIndefiniteSessionAndDoesNotReviveManualStop() throws {
        try controller.setEnabled(true)
        let start = manager.active?.startedAt
        for _ in 0..<2 {
            clock.advance(86400)
            wake.release() // Simulate a lost system assertion.
            try controller.checkConditions(afterWake: true)
            XCTAssertTrue(controller.isEnabled)
            XCTAssertTrue(wake.isActive)
            XCTAssertEqual(manager.active?.startedAt, start)
        }
        try controller.setEnabled(false)
        try controller.checkConditions(afterWake: true)
        XCTAssertFalse(wake.isActive)
        XCTAssertFalse(controller.isEnabled)
    }

    func testWakeCountsSleepAgainstOriginalDeadlineBeforeRenewing() throws {
        try controller.start(twoHours)
        let expiration = manager.active?.expiresAt
        clock.advance(7100)
        try controller.checkConditions(afterWake: true)
        XCTAssertEqual(manager.remaining, 100)
        XCTAssertEqual(manager.active?.expiresAt, expiration)
        clock.advance(101)
        wake.shouldFail = true
        try controller.checkConditions(afterWake: true)
        XCTAssertEqual(manager.lastEndReason, .expired)
        XCTAssertFalse(wake.isActive)
    }

    func testWakeDoesNotRenewWhenSelectedAppQuit() throws {
        running = ["sample"]
        try controller.start(.init(policy: .application(bundleID: "sample", name: "Sample")))
        running = []
        wake.shouldFail = true
        try controller.checkConditions(afterWake: true)
        XCTAssertEqual(manager.lastEndReason, .applicationQuit)
        XCTAssertFalse(wake.isActive)
    }

    func testGuideDefaultsTakeEffectOnlyAtNextEnable() throws {
        try controller.setDefaultConfiguration(twoHours)
        XCTAssertNil(manager.active)
        try controller.setEnabled(true)
        clock.advance(18)
        let deadline = manager.active?.deadline
        try controller.setDefaultConfiguration(.init(policy: .indefinite))
        XCTAssertEqual(manager.active?.deadline, deadline)
        XCTAssertEqual(controller.configuration, twoHours)
        XCTAssertEqual(manager.remaining, 7182)
        try controller.setEnabled(false)
        XCTAssertEqual(controller.configuration.policy, .indefinite)
        try controller.setEnabled(true)
        XCTAssertNil(manager.remaining)
    }

    func testSavingWhileOffIsRejectedAndDoesNotStartOrCountWake() throws {
        XCTAssertThrowsError(try controller.configure(twoHours))
        clock.advance(500)
        manager.checkConditions()
        XCTAssertFalse(controller.isEnabled)
        XCTAssertFalse(wake.isActive)
        XCTAssertEqual(wake.acquisitions, 0)
        XCTAssertEqual(manager.accumulatedDuration, 0)
        XCTAssertEqual(controller.configuration.policy, .indefinite)
    }

    func testSwitchStartsTheSavedMethodAndStoppingPreservesIt() throws {
        controller = WakeSessionController(manager: manager, configuration: twoHours)
        try controller.setEnabled(true)
        XCTAssertEqual(manager.remaining, 7200)
        clock.advance(60)
        try controller.setEnabled(false)
        XCTAssertFalse(wake.isActive)
        XCTAssertEqual(controller.configuration, twoHours)
        try controller.setEnabled(true)
        XCTAssertEqual(manager.remaining, 7200)
    }

    func testChangingMethodWhileOnUpdatesSessionWithoutReacquiringPower() throws {
        try controller.setEnabled(true)
        clock.advance(10)
        try controller.configure(twoHours)
        XCTAssertTrue(controller.isEnabled)
        XCTAssertEqual(manager.active?.policy, twoHours.policy)
        XCTAssertEqual(manager.remaining, 7200)
        XCTAssertEqual(wake.acquisitions, 1)
        XCTAssertEqual(wake.releases, 0)
        XCTAssertEqual(manager.accumulatedDuration, 10)
    }

    func testExpirationTurnsSwitchOffButKeepsConfigurationSelected() throws {
        controller = WakeSessionController(manager: manager, configuration: twoHours)
        try controller.setEnabled(true)
        clock.advance(7200)
        manager.checkConditions()
        XCTAssertFalse(controller.isEnabled)
        XCTAssertEqual(controller.configuration, twoHours)
        let presentation = SessionPresentation(session: manager.active, remaining: manager.remaining,
            runningCount: 0, configuration: controller.configuration)
        XCTAssertEqual(presentation.runningStatus, "已关闭")
        XCTAssertEqual(presentation.conditionTitle, "保持方式：2 小时")
        XCTAssertEqual(presentation.branch, .hours)
        XCTAssertTrue(presentation.selects(choice))
    }

    func testMissingAppsAllowWaitingAndEditingInsteadOfLockingSettings() throws {
        let apps = WakeConfiguration(policy: .applications([.init(bundleID: "test.app", name: "Test")]))
        controller = WakeSessionController(manager: manager, configuration: apps)
        try controller.setEnabled(true)
        XCTAssertTrue(controller.isEnabled)
        XCTAssertTrue(controller.isWaitingForApplication)
        XCTAssertFalse(wake.isActive)
        try controller.configure(twoHours)
        XCTAssertTrue(wake.isActive)
        XCTAssertFalse(controller.isWaitingForApplication)
        XCTAssertEqual(manager.remaining, 7200)
    }

    func testWaitingStartsWhenAnAppRunsAndStopsWhenAllTargetsQuit() throws {
        let apps = WakeConfiguration(policy: .applications([.init(bundleID: "test.app", name: "Test")]))
        controller = WakeSessionController(manager: manager, configuration: apps)
        try controller.setEnabled(true)
        running.insert("test.app")
        try controller.checkConditions()
        XCTAssertTrue(wake.isActive)
        running.remove("test.app")
        try controller.checkConditions()
        XCTAssertFalse(controller.isEnabled)
        XCTAssertFalse(wake.isActive)
        XCTAssertEqual(controller.configuration, apps)
        running.insert("test.app")
        try controller.checkConditions()
        XCTAssertFalse(wake.isActive)
    }

    func testPendingSwitchCanBeTurnedOff() throws {
        controller = WakeSessionController(manager: manager,
            configuration: .init(policy: .applications([.init(bundleID: "test.app", name: "Test")])))
        try controller.setEnabled(true)
        try controller.setEnabled(false)
        running.insert("test.app")
        try controller.checkConditions()
        XCTAssertFalse(controller.isEnabled)
        XCTAssertFalse(wake.isActive)
    }

    func testUnsatisfiedAppMethodImmediatelyEndsAnExistingSession() throws {
        try controller.setEnabled(true)
        let apps = WakeConfiguration(policy: .applications([.init(bundleID: "not.running", name: "Test")]))
        try controller.configure(apps)
        XCTAssertFalse(controller.isEnabled)
        XCTAssertFalse(wake.isActive)
        XCTAssertEqual(controller.configuration, apps)
        XCTAssertEqual(manager.lastEndReason, .applicationQuit)
    }

    func testInvalidSettingsPreserveCurrentMethodAndRunningSession() throws {
        controller = WakeSessionController(manager: manager, configuration: twoHours)
        try controller.setEnabled(true)
        XCTAssertThrowsError(try controller.configure(.init(policy: .duration(seconds: -1, label: "invalid"))))
        XCTAssertEqual(controller.configuration, twoHours)
        XCTAssertTrue(controller.isEnabled)
        XCTAssertEqual(manager.remaining, 7200)
    }

    func testSavedConfigurationRoundTripAndDuplicateAppNormalization() throws {
        let data = try JSONEncoder().encode(twoHours)
        let saved = try JSONDecoder().decode(WakeConfiguration.self, from: data)
        XCTAssertEqual(saved, twoHours)
        let target = ApplicationTarget(bundleID: "test.app", name: "Test")
        let apps = try WakeConfiguration(policy: .applications([target, target])).normalized()
        XCTAssertEqual(apps.policy.applicationTargets, [target])
        let restored = WakeSessionController(manager: manager, configuration: saved)
        XCTAssertFalse(restored.isEnabled)
        XCTAssertEqual(restored.configuration, twoHours)
    }

    func testExplicitAutomationStartStillStartsAndStoresTheRequestedMethod() throws {
        try controller.start(twoHours)
        XCTAssertTrue(controller.isEnabled)
        XCTAssertEqual(controller.configuration, twoHours)
        XCTAssertEqual(manager.remaining, 7200)
    }

    func testConfigurationChangesDoNotChangeBlackout() throws {
        let displays = FakeDisplays()
        let blackout = BlackoutController(displays: displays)
        try blackout.setEnabled(true)
        try controller.setEnabled(true)
        try controller.configure(twoHours)
        XCTAssertTrue(displays.isDark)
        try controller.setEnabled(false)
        XCTAssertTrue(displays.isDark)
        XCTAssertEqual(displays.restoreCount, 0)
    }
    func testSwitchOffLocksThePreviouslySelectedMethod() throws {
        try controller.setEnabled(true)
        try controller.configure(twoHours)
        try controller.setEnabled(false)
        XCTAssertThrowsError(try controller.configure(.init(policy: .indefinite)))
        XCTAssertEqual(controller.configuration, twoHours)
        XCTAssertFalse(wake.isActive)
    }

}
