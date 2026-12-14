import XCTest
import UndercurrentCore

final class BlackoutPrivacyTests: XCTestCase {
    func testSleepInvalidatesShortcutAndWakeLocksOnce() throws {
        var privacy = BlackoutPrivacy()
        XCTAssertNil(privacy.request("wake"))
        privacy.begin()
        XCTAssertTrue(privacy.acceptsShortcut)
        privacy.sleeping()
        XCTAssertFalse(privacy.acceptsShortcut)
        let token = try XCTUnwrap(privacy.request("wake"))
        XCTAssertNil(privacy.request("display"))
        XCTAssertFalse(privacy.acceptsShortcut)
        XCTAssertEqual(privacy.incident, "wake")
        privacy.completed(token, ran: true)
        XCTAssertEqual(privacy.phase, .lockUnconfirmed)
        XCTAssertTrue(privacy.acceptsShortcut)
        XCTAssertNil(privacy.request("another wake"))
        XCTAssertTrue(privacy.active)
    }

    func testFailureNeverRestoresAndStaleCompletionCannotAuthorizeAnotherSession() throws {
        var privacy = BlackoutPrivacy()
        privacy.begin()
        let first = try XCTUnwrap(privacy.request("gamma"))
        privacy.completed(first, ran: false)
        XCTAssertEqual(privacy.phase, .lockFailed)
        XCTAssertTrue(privacy.active)
        privacy.restored()
        XCTAssertNil(privacy.incident)
        privacy.begin()
        _ = try XCTUnwrap(privacy.request("topology"))
        privacy.completed(first, ran: true)
        XCTAssertEqual(privacy.phase, .lockPending)
        XCTAssertFalse(privacy.acceptsShortcut)
    }

    func testOnlySameSessionLockThenStableUnlockEndsBlackout() throws {
        var state = BlackoutPrivacy()
        state.begin()
        let id = try XCTUnwrap(state.request("lid"))
        state.completed(id, ran: true)
        for _ in 0..<3 { XCTAssertFalse(state.observe(session: 1, locked: false)) }
        XCTAssertFalse(state.observe(session: 1, locked: true))
        XCTAssertEqual(state.phase, .locked)
        XCTAssertFalse(state.acceptsShortcut)
        XCTAssertFalse(state.observe(session: 2, locked: false))
        XCTAssertFalse(state.observe(session: 2, locked: false))
        XCTAssertFalse(state.observe(session: 1, locked: false))
        XCTAssertFalse(state.observe(session: nil, locked: false))
        XCTAssertFalse(state.observe(session: 1, locked: false))
        XCTAssertTrue(state.observe(session: 1, locked: false))
        state.restored()
        XCTAssertFalse(state.active)
        XCTAssertFalse(state.observe(session: 1, locked: false))
    }

    func testLockBeforeHelperReturnsAndRelock() throws {
        var state = BlackoutPrivacy()
        state.begin()
        let id = try XCTUnwrap(state.request("wake"))
        XCTAssertFalse(state.observe(session: 1, locked: true))
        state.completed(id, ran: true)
        XCTAssertEqual(state.phase, .locked)
        XCTAssertFalse(state.observe(session: 1, locked: false))
        XCTAssertFalse(state.observe(session: 1, locked: true))
        XCTAssertFalse(state.observe(session: 1, locked: false))
        XCTAssertTrue(state.observe(session: 1, locked: false))
    }
}
