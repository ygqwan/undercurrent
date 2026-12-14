import XCTest
import AppKit
import UndercurrentCore
@testable import Undercurrent

final class PrivacyTests: XCTestCase {
    @MainActor
    func testTogglingPrivacyPersistsWithoutLocking() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let privacy = PrivacyCoordinator(DisplayManager(), defaults: defaults) { _ in
            XCTFail("Changing the preference must never request a lock")
        }
        for enabled in [true, false, true] {
            privacy.configure(enabled)
            XCTAssertEqual(privacy.enabled, enabled)
            XCTAssertEqual(defaults.bool(forKey: "blackoutPrivacy"), enabled)
            XCTAssertEqual(privacy.state.phase, .idle)
        }
    }

    func testMissingLockSymbolFailsWithoutInvokingAnything() {
        XCTAssertFalse(NativeScreenLock.invoke(nil))
    }

    func testLockFunctionReturnsNormally() {
        XCTAssertTrue(NativeScreenLock.invoke({ }))
    }

    @MainActor
    func testInterruptedBlackoutDoesNotRestoreAndSendsOneLockRequest() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let gamma = Gamma(id: 123, uuid: "test", red: [1], green: [1], blue: [1])
        let backup = DisplayManager.ProtectedBackup(displays: [gamma])
        let data = try JSONEncoder().encode(backup)
        try data.write(to: url)
        let displays = DisplayManager(backupURL: url)
        try displays.recoverIfNeeded()
        XCTAssertTrue(displays.protectedBackup)
        var requests = 0
        var finish: ((Bool) -> Void)?
        let privacy = PrivacyCoordinator(displays) { completion in
            requests += 1
            finish = completion
        }
        privacy.synchronize()
        privacy.requestLock("restart")
        privacy.requestLock("wake")
        XCTAssertEqual(privacy.state.phase, .lockPending)
        finish?(false)
        XCTAssertEqual(privacy.state.phase, .lockFailed)
        XCTAssertEqual(requests, 1)
        XCTAssertTrue(displays.isDark)
        XCTAssertEqual(try Data(contentsOf: url), data)
    }
}
