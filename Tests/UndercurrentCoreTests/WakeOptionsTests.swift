import XCTest
@testable import UndercurrentCore

private final class FakeAssertionService: WakeAssertionService {
    var next: UInt32 = 1
    var active: [UInt32: WakeAssertionKind] = [:]
    var released: [UInt32] = []
    var failDisplay = false
    func acquire(_ kind: WakeAssertionKind) throws -> UInt32 {
        if kind == .displayIdleSleep, failDisplay { throw TestFailure() }
        let id = next
        next += 1
        active[id] = kind
        return id
    }
    func release(_ identifier: UInt32) { active.removeValue(forKey: identifier); released.append(identifier) }
}

final class WakeOptionsTests: XCTestCase {
    func testDefaultPreventsDisplayIdleAndReleasesBothAssertions() throws {
        let service = FakeAssertionService()
        let wake = WakeAssertionController(service: service)
        XCTAssertFalse(wake.options.allowsAutoLock)
        try wake.acquire()
        XCTAssertTrue(wake.isActive && wake.preventsDisplaySleep)
        XCTAssertEqual(service.active.count, 2)
        try wake.acquire()
        XCTAssertEqual(service.active.count, 2)
        wake.release()
        wake.release()
        XCTAssertTrue(service.active.isEmpty)
        XCTAssertEqual(service.released.count, 2)
    }
    func testChangingAutoLockPreservesSessionDeadlineAndSystemAssertion() throws {
        let service = FakeAssertionService()
        let wake = WakeAssertionController(service: service)
        let clock = FakeClock()
        let manager = SessionManager(wake: wake, clock: clock, applicationIsRunning: { _ in true })
        try manager.start(.duration(seconds: 300, label: "5 分钟"))
        let session = manager.active!
        let system = service.active.first(where: { $0.value == .systemIdleSleep })!.key
        clock.advance(40)
        try wake.setOptions(.init(allowsAutoLock: true))
        XCTAssertTrue(wake.isActive)
        XCTAssertFalse(wake.preventsDisplaySleep)
        XCTAssertEqual(service.active[system], .systemIdleSleep)
        XCTAssertEqual(manager.active?.startedAt, session.startedAt)
        XCTAssertEqual(manager.active?.expiresAt, session.expiresAt)
        XCTAssertEqual(manager.active?.policy, session.policy)
        XCTAssertEqual(manager.remaining, 260)
        try wake.setOptions(.init(allowsAutoLock: false))
        XCTAssertTrue(wake.preventsDisplaySleep)
        XCTAssertEqual(service.active[system], .systemIdleSleep)
        XCTAssertEqual(manager.active?.startedAt, session.startedAt)
        XCTAssertEqual(manager.active?.expiresAt, session.expiresAt)
        manager.end()
        XCTAssertTrue(service.active.isEmpty)
    }
    func testFailedDisplayProtectionDoesNotLeavePartialWakeOrChangeSetting() throws {
        let service = FakeAssertionService()
        service.failDisplay = true
        let wake = WakeAssertionController(service: service)
        XCTAssertThrowsError(try wake.acquire())
        XCTAssertFalse(wake.isActive)
        XCTAssertTrue(service.active.isEmpty)
        let existing = WakeAssertionController(service: service, options: .init(allowsAutoLock: true))
        try existing.acquire()
        XCTAssertThrowsError(try existing.setOptions(.init(allowsAutoLock: false)))
        XCTAssertTrue(existing.isActive && existing.options.allowsAutoLock)
        XCTAssertFalse(existing.preventsDisplaySleep)
        XCTAssertEqual(service.active.count, 1)
    }
    func testSavedOptionDoesNotAcquirePowerUntilSessionStarts() throws {
        let service = FakeAssertionService()
        let saved = WakeOptions(allowsAutoLock: true)
        let decoded = try JSONDecoder().decode(WakeOptions.self, from: JSONEncoder().encode(saved))
        let wake = WakeAssertionController(service: service, options: decoded)
        try wake.setOptions(.init(allowsAutoLock: false))
        XCTAssertTrue(service.active.isEmpty)
        try wake.acquire()
        XCTAssertEqual(service.active.count, 2)
        wake.release()
        try wake.setOptions(saved)
        try wake.acquire()
        XCTAssertFalse(wake.preventsDisplaySleep)
        XCTAssertEqual(service.active.count, 1)
    }
}
