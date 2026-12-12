import XCTest
@testable import UndercurrentCore

final class BlackoutOnboardingTests: XCTestCase {
    func testPracticeConsentAndSuccessfulPersistenceAreAllRequired() throws {
        let state = BlackoutOnboardingState()
        let displays = FakeDisplays()
        let controller = BlackoutController(displays: displays, canEnterBlackout: { state.canEnterBlackout })
        XCTAssertThrowsError(try controller.toggle())
        state.recordShortcutRelease()
        state.recordShortcutRelease()
        state.acknowledge(true)
        XCTAssertFalse(state.canComplete, "An unavailable shortcut cannot pass practice")
        state.updateShortcutAvailability(true)
        state.acknowledge(true)
        XCTAssertFalse(state.acknowledged)
        state.recordShortcutRelease()
        XCTAssertEqual(state.phase, .awaitingRestore)
        XCTAssertFalse(state.canAcknowledge)
        XCTAssertFalse(controller.isDark)
        state.recordShortcutRelease()
        XCTAssertFalse(try state.complete(persist: { XCTFail("Incomplete consent must not persist") }))
        state.acknowledge(true)
        XCTAssertThrowsError(try state.complete(persist: { throw TestFailure() }))
        XCTAssertFalse(state.isCompleted, "A failed save must leave blackout locked")
        XCTAssertThrowsError(try controller.setEnabled(true))
        XCTAssertEqual(displays.darkenCount, 0)
        XCTAssertEqual(controller.accumulatedBlackoutCount, 0)
        XCTAssertTrue(try state.complete(persist: {}))
        XCTAssertFalse(controller.isDark, "Confirming only unlocks; it never blacks out screens")
        try controller.toggle()
        XCTAssertEqual(displays.darkenCount, 1)
        XCTAssertEqual(controller.accumulatedBlackoutCount, 1)
    }

    func testCancelAndShortcutChangesInvalidatePartialPractice() {
        let state = BlackoutOnboardingState()
        state.updateShortcutAvailability(true)
        state.recordShortcutRelease()
        state.recordShortcutRelease()
        state.acknowledge(true)
        state.resetPractice()
        XCTAssertFalse(state.practiceCompleted)
        XCTAssertFalse(state.acknowledged)
        XCTAssertFalse(state.canEnterBlackout)
        state.recordShortcutRelease()
        state.recordShortcutRelease()
        state.acknowledge(true)
        state.updateShortcutAvailability(false)
        state.updateShortcutAvailability(true)
        XCTAssertFalse(state.canComplete, "Registration changes require another practice")
        state.recordShortcutRelease()
        state.recordShortcutRelease()
        XCTAssertTrue(state.canAcknowledge)
    }

    func testRestorationAlwaysWorksEvenWhenShortcutBecomesUnavailable() throws {
        let state = BlackoutOnboardingState(isCompleted: true)
        let displays = FakeDisplays()
        let controller = BlackoutController(displays: displays, canEnterBlackout: { state.canEnterBlackout })
        XCTAssertThrowsError(try controller.setEnabled(true))
        state.updateShortcutAvailability(true)
        try controller.setEnabled(true)
        state.updateShortcutAvailability(false)
        try controller.setEnabled(true) // idempotent request while already dark
        try controller.restore()
        XCTAssertFalse(displays.isDark)
        XCTAssertThrowsError(try controller.toggle())
        XCTAssertEqual(controller.accumulatedBlackoutCount, 1)
        XCTAssertTrue(state.isCompleted, "A lost registration must not erase saved consent")
    }

    func testCompletedConsentSurvivesRestartAndCorruptRecordsStayLocked() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("support/blackout-consent.json")
        XCTAssertFalse(BlackoutConsentStore.isCompleted(at: file))
        try BlackoutConsentStore.save(at: file, shortcut: "⌃⌥Q")
        let restarted = BlackoutOnboardingState(isCompleted: BlackoutConsentStore.isCompleted(at: file))
        XCTAssertTrue(restarted.isCompleted)
        XCTAssertFalse(restarted.canEnterBlackout)
        restarted.updateShortcutAvailability(true)
        XCTAssertTrue(restarted.canEnterBlackout, "Saved consent skips practice after restart")
        try Data("corrupt".utf8).write(to: file)
        XCTAssertFalse(BlackoutConsentStore.isCompleted(at: file))
        try JSONSerialization.data(withJSONObject: ["version": 2, "completedAt": 0, "shortcut": "⌃⌥Q"]).write(to: file)
        XCTAssertFalse(BlackoutConsentStore.isCompleted(at: file))
    }
}
