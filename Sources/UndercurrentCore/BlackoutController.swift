import Foundation

public protocol DisplayControlling: AnyObject {
    var isDark: Bool { get }
    func darken() throws
    func restore() throws
}

/// Controls display output only; it does not create or end wake sessions.
public final class BlackoutController {
    private let displays: DisplayControlling
    private let canEnterBlackout: () -> Bool
    public var onChange: (() -> Void)?
    public var onCountChanged: ((Int) -> Void)?
    public private(set) var accumulatedBlackoutCount: Int
    public var isDark: Bool { displays.isDark }

    public init(displays: DisplayControlling, initialBlackoutCount: Int = 0, canEnterBlackout: @escaping () -> Bool = { true }) {
        self.displays = displays
        self.canEnterBlackout = canEnterBlackout
        accumulatedBlackoutCount = max(0, initialBlackoutCount)
    }

    public func setEnabled(_ enabled: Bool) throws {
        try setEnabled(enabled, countUsage: true)
    }

    /// Reapply an existing blackout across an app update without counting a new use.
    public func resume(_ enabled: Bool) throws {
        try setEnabled(enabled, countUsage: false)
    }

    private func setEnabled(_ enabled: Bool, countUsage: Bool) throws {
        defer { onChange?() }
        let wasDark = isDark
        if enabled, !wasDark, !canEnterBlackout() { throw BlackoutAccessError.notReady }
        if enabled { try displays.darken() } else { try displays.restore() }
        if countUsage, enabled, !wasDark, isDark, accumulatedBlackoutCount < Int.max {
            accumulatedBlackoutCount += 1
            onCountChanged?(accumulatedBlackoutCount)
        }
    }

    public func toggle() throws { try setEnabled(!isDark) }
    public func restore() throws { try setEnabled(false) }
}

public enum BlackoutAccessError: LocalizedError {
    case notReady
    public var errorDescription: String? { "请先完成首次使用说明，并确认黑屏快捷键可用。" }
}
