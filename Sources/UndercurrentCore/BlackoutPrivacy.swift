import Foundation

/// One protected blackout. A fresh shortcut or an observed system lock/unlock cycle ends it.
public struct BlackoutPrivacy {
    public enum Phase: String { case idle, monitoring, sleeping, lockPending, locked, lockUnconfirmed, lockFailed }
    public private(set) var phase: Phase = .idle
    public private(set) var incident: String?
    public var active: Bool { phase != .idle }
    public var acceptsShortcut: Bool {
        phase == .monitoring || phase == .lockUnconfirmed || phase == .lockFailed
    }

    public init() {}

    public mutating func begin() {
        guard !active else { return }
        phase = .monitoring
    }

    public mutating func sleeping() {
        if phase == .monitoring { phase = .sleeping }
    }

    /// Returns a token only for the first request, never for a duplicate wake.
    public mutating func request(_ reason: String) -> UUID? {
        guard phase == .monitoring || phase == .sleeping else { return nil }
        phase = .lockPending
        incident = reason
        let id = UUID()
        pending = id
        return id
    }

    private var pending: UUID?
    public mutating func completed(_ id: UUID, ran: Bool) {
        guard pending == id else { return }
        pending = nil
        if phase == .lockPending { phase = ran ? .lockUnconfirmed : .lockFailed }
    }

    private var lockedSession: UInt32?
    private var returning = false

    /// A missing session snapshot is not an unlock. Require two consecutive
    /// foreground readings from the session in which we actually saw a lock.
    public mutating func observe(session: UInt32?, locked: Bool) -> Bool {
        guard incident != nil else { return false }
        guard let session else { returning = false; return false }
        if locked {
            if lockedSession == nil { lockedSession = session }
            phase = .locked
            returning = false
            return false
        }
        guard lockedSession == session else { returning = false; return false }
        guard returning, pending == nil else { returning = true; return false }
        lockedSession = nil
        returning = false
        // Allow a manual retry if restoring a display fails.
        phase = .lockUnconfirmed
        return true
    }

    public mutating func restored() { self = Self() }
}
