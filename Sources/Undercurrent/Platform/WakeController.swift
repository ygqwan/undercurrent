import Foundation
import IOKit.pwr_mgt
import UndercurrentCore

private final class IOKitWakeAssertionService: WakeAssertionService {
    func acquire(_ kind: WakeAssertionKind) throws -> UInt32 {
        var identifier: IOPMAssertionID = 0
        let type = kind == .systemIdleSleep ? kIOPMAssertPreventUserIdleSystemSleep : kIOPMAssertPreventUserIdleDisplaySleep
        let name = kind == .systemIdleSleep ? "undercurrent: active wake session" : "undercurrent: prevent idle display sleep"
        let result = IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), name as CFString, &identifier)
        guard result == kIOReturnSuccess else { throw AppFailure.message("无法保持唤醒（\(name)）：\(result)") }
        return identifier
    }
    func release(_ identifier: UInt32) { IOPMAssertionRelease(identifier) }
}

/// One owner per protection. Ending one session releases only its own assertion.
final class WakeController: WakeControlling {
    private let service: WakeAssertionService
    private let kind: WakeAssertionKind
    private var identifier: UInt32?
    var isActive: Bool { identifier != nil }

    init(_ kind: WakeAssertionKind, service: WakeAssertionService = IOKitWakeAssertionService()) {
        self.kind = kind
        self.service = service
    }

    func acquire() throws {
        if identifier == nil { identifier = try service.acquire(kind) }
    }

    func renew() throws {
        // Keep the previous assertion if macOS refuses the replacement.
        let previous = identifier
        identifier = try service.acquire(kind)
        if let previous, previous != identifier { service.release(previous) }
    }

    func release() {
        guard let identifier else { return }
        service.release(identifier)
        self.identifier = nil
    }

    deinit { release() }
}
