import XCTest
@testable import UndercurrentCore

final class BlackoutUsageTests: XCTestCase {
    func testUpdateResumePreservesBlackoutCountAndAccessGate() throws {
        let displays = FakeDisplays()
        var allowed = true
        var persisted: [Int] = []
        let controller = BlackoutController(displays: displays, initialBlackoutCount: 8, canEnterBlackout: { allowed })
        controller.onCountChanged = { persisted.append($0) }
        try controller.resume(true)
        XCTAssertTrue(displays.isDark)
        XCTAssertEqual(controller.accumulatedBlackoutCount, 8)
        XCTAssertTrue(persisted.isEmpty)
        try controller.restore()
        allowed = false
        XCTAssertThrowsError(try controller.resume(true))
        allowed = true
        try controller.toggle()
        XCTAssertEqual(controller.accumulatedBlackoutCount, 9)
        XCTAssertEqual(persisted, [9])
    }
    func testOnlySuccessfulNewBlackoutsCountAcrossRestoreAndRestart() throws {
        let displays = FakeDisplays()
        var persisted = 7
        let controller = BlackoutController(displays: displays, initialBlackoutCount: persisted)
        controller.onCountChanged = { persisted = $0 }
        try controller.toggle()
        XCTAssertEqual(persisted, 8)
        try controller.setEnabled(true)
        XCTAssertEqual(persisted, 8, "Repeated blackout requests must not count again")
        try controller.restore()
        try controller.restore()
        XCTAssertEqual(persisted, 8, "Restoring or lifecycle cleanup must not count")
        let restarted = BlackoutController(displays: displays, initialBlackoutCount: persisted)
        restarted.onCountChanged = { persisted = $0 }
        try restarted.toggle()
        XCTAssertEqual(restarted.accumulatedBlackoutCount, 9)
        XCTAssertEqual(persisted, 9)
    }

    func testFailedBlackoutAndRestoreDoNotCount() throws {
        let displays = FakeDisplays()
        let controller = BlackoutController(displays: displays)
        var checkpoints: [Int] = []
        controller.onCountChanged = { checkpoints.append($0) }
        displays.failDarken = true
        XCTAssertThrowsError(try controller.toggle())
        XCTAssertEqual(controller.accumulatedBlackoutCount, 0)
        XCTAssertTrue(checkpoints.isEmpty)
        displays.failDarken = false
        try controller.toggle()
        displays.failRestore = true
        XCTAssertThrowsError(try controller.restore())
        XCTAssertEqual(controller.accumulatedBlackoutCount, 1)
        XCTAssertEqual(checkpoints, [1])
    }
}
