import Foundation

/// Separates the selected keeping method from the currently running wake session.
public final class WakeSessionController {
    public let manager: SessionManager
    public private(set) var configuration: WakeConfiguration
    private var nextConfiguration: WakeConfiguration?
    public var defaultConfiguration: WakeConfiguration { nextConfiguration ?? configuration }

    /// Set the rule for the next enable without replacing a running or waiting session.
    public func setDefaultConfiguration(_ value: WakeConfiguration) throws {
        let normalized = try value.normalized()
        if isEnabled {
            nextConfiguration = normalized == configuration ? nil : normalized
        } else {
            configuration = normalized
            nextConfiguration = nil
        }
        onStateChanged?()
    }

    public var onConfigurationChanged: ((WakeConfiguration) -> Void)?
    public var onStateChanged: (() -> Void)?
    private var enabled = false

    public init(manager: SessionManager, configuration: WakeConfiguration = .init()) {
        self.manager = manager
        self.configuration = (try? configuration.normalized()) ?? .init()
        manager.onSessionEnded = { [weak self] _ in
            guard let self else { return }
            self.enabled = false
            if let nextConfiguration = self.nextConfiguration {
                self.configuration = nextConfiguration
                self.nextConfiguration = nil
            }
            self.onStateChanged?()
        }
    }
    public var isEnabled: Bool { enabled || manager.active != nil }
    public var isWaitingForApplication: Bool { isEnabled && manager.active == nil && configuration.policy.kind == "application" }

    /// Menu edits can prepare a rule without starting a session.
    public func selectRule(_ requested: WakeConfiguration) throws {
        if isEnabled {
            try configure(requested)
        } else {
            try setDefaultConfiguration(requested)
            onConfigurationChanged?(configuration)
        }
    }

    public func configure(_ requested: WakeConfiguration) throws {
        guard isEnabled else { throw SessionError.configurationDisabled }
        let normalized = try requested.normalized()
        if normalized.policy.kind == "application", manager.runningApplications(for: normalized.policy).isEmpty {
            if manager.active != nil {
                manager.end(.applicationQuit)
            }
        } else {
            try manager.start(normalized.policy, durationChoice: normalized.durationChoice)
            enabled = true
        }
        configuration = normalized
        nextConfiguration = nil
        onConfigurationChanged?(configuration)
        onStateChanged?()
    }

    public func setEnabled(_ enabled: Bool) throws {
        if enabled {
            guard !isEnabled else { return }
            if configuration.policy.kind != "application" || !manager.runningApplications(for: configuration.policy).isEmpty {
                try manager.start(configuration.policy, durationChoice: configuration.durationChoice)
            }
            self.enabled = true
            onStateChanged?()
        } else if isEnabled {
            manager.end()
        }
    }

    /// Explicit automation requests retain their start semantics.
    public func start(_ requested: WakeConfiguration) throws {
        let normalized = try requested.normalized()
        try manager.start(normalized.policy, durationChoice: normalized.durationChoice)
        enabled = true
        configuration = normalized
        nextConfiguration = nil
        onConfigurationChanged?(configuration)
        onStateChanged?()
    }

    public func checkConditions(afterWake: Bool = false) throws {
        if manager.active != nil {
            manager.checkConditions()
            if afterWake { try manager.renewIfActive() }
        } else if isWaitingForApplication, !manager.runningApplications(for: configuration.policy).isEmpty {
            do { try manager.start(configuration.policy, durationChoice: configuration.durationChoice) }
            catch { enabled = false; onStateChanged?(); throw error }
        }
    }

    /// Restore a pre-update session without resetting its original expiration.
    public func resume(_ requested: WakeConfiguration, enabled: Bool, startedAt: Date?, expiresAt: Date?, nextDefault: WakeConfiguration? = nil, waiting: Bool = false) throws {
        let next = try nextDefault?.normalized()
        let normalized = try requested.normalized()
        if !enabled {
            manager.end()
        } else if normalized.policy.kind == "duration" {
            guard let expiresAt else { throw SessionError.invalidDuration }
            if expiresAt <= manager.currentDate {
                manager.end(.expired)
            } else {
                try manager.start(normalized.policy, durationChoice: normalized.durationChoice,
                                  resumedStart: startedAt, resumedExpiration: expiresAt)
                self.enabled = true
            }
        } else if normalized.policy.kind == "application", manager.runningApplications(for: normalized.policy).isEmpty {
            manager.end(.applicationQuit)
            self.enabled = waiting
        } else {
            try manager.start(normalized.policy, durationChoice: normalized.durationChoice, resumedStart: startedAt)
            self.enabled = true
        }
        configuration = isEnabled ? normalized : (next ?? normalized)
        nextConfiguration = isEnabled ? next : nil
        onConfigurationChanged?(defaultConfiguration)
        onStateChanged?()
    }
}
