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

final class WakeController: WakeControlling {
    private let controller: WakeAssertionController
    init(options: WakeOptions = .init()) { controller = WakeAssertionController(service: IOKitWakeAssertionService(), options: options) }
    var isActive: Bool { controller.isActive }
    var options: WakeOptions { controller.options }
    var preventsDisplaySleep: Bool { controller.preventsDisplaySleep }
    func acquire() throws { try controller.acquire() }
    func release() { controller.release() }
    func setOptions(_ options: WakeOptions) throws { try controller.setOptions(options) }
}
