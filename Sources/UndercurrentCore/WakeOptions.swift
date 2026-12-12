import Foundation

public struct WakeOptions: Codable, Equatable {
    public var allowsAutoLock: Bool
    public init(allowsAutoLock: Bool = false) { self.allowsAutoLock = allowsAutoLock }
}

public enum WakeAssertionKind { case systemIdleSleep, displayIdleSleep }

public protocol WakeAssertionService: AnyObject {
    func acquire(_ kind: WakeAssertionKind) throws -> UInt32
    func release(_ identifier: UInt32)
}

/// Add/remove display protection without restarting the current wake session.
public final class WakeAssertionController: WakeControlling {
    private let service: WakeAssertionService
    private var systemAssertion: UInt32?
    private var displayAssertion: UInt32?
    public private(set) var options: WakeOptions
    public var isActive: Bool { systemAssertion != nil }
    public var preventsDisplaySleep: Bool { displayAssertion != nil }

    public init(service: WakeAssertionService, options: WakeOptions = .init()) {
        self.service = service
        self.options = options
    }
    public func acquire() throws {
        guard !isActive else { return }
        let system = try service.acquire(.systemIdleSleep)
        do {
            if !options.allowsAutoLock { displayAssertion = try service.acquire(.displayIdleSleep) }
            systemAssertion = system
        } catch {
            service.release(system)
            throw error
        }
    }
    public func setOptions(_ requested: WakeOptions) throws {
        guard requested != options else { return }
        if isActive {
            if !requested.allowsAutoLock, displayAssertion == nil {
                // Acquire first; a failure leaves the existing setting/session intact.
                displayAssertion = try service.acquire(.displayIdleSleep)
            } else if requested.allowsAutoLock, let displayAssertion {
                service.release(displayAssertion)
                self.displayAssertion = nil
            }
        }
        options = requested
    }
    public func release() {
        if let displayAssertion { service.release(displayAssertion); self.displayAssertion = nil }
        if let systemAssertion { service.release(systemAssertion); self.systemAssertion = nil }
    }
    deinit { release() }
}
