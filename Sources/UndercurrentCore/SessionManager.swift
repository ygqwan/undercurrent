import Foundation

public protocol WakeControlling: AnyObject {
    var isActive: Bool { get }
    func acquire() throws
    func release()
    func renew() throws
}

public extension WakeControlling {
    func renew() throws { try acquire() }
}

/// Owns one wake session. It has no display dependency and never changes blackout state.
/// Call from the main thread; the injected services allow tests without changing hardware.
public final class SessionManager {
    public static let maximumDuration: TimeInterval = 365 * 24 * 3600
    public private(set) var active: ActiveSession?
    public private(set) var lastEndReason: SessionEndReason?
    public var onChange: (() -> Void)?
    public var onUsageCheckpoint: ((TimeInterval) -> Void)?
    public var onSessionEnded: ((SessionEndReason) -> Void)?
    private let wake: WakeControlling
    private let clock: SessionClock
    private let applicationIsRunning: (String) -> Bool
    private var accumulated: TimeInterval
    private var wakeStartedAt: TimeInterval?

    public init(wake: WakeControlling,
                clock: SessionClock = ContinuousSessionClock(),
                initialAccumulatedDuration: TimeInterval = 0,
                applicationIsRunning: @escaping (String) -> Bool) {
        self.wake = wake
        self.clock = clock
        self.applicationIsRunning = applicationIsRunning
        accumulated = initialAccumulatedDuration.isFinite ? max(0, initialAccumulatedDuration) : 0
    }

    public var remaining: TimeInterval? { active?.remaining(at: clock.elapsedTime) }
    public var currentDate: Date { clock.now }
    public var accumulatedDuration: TimeInterval {
        accumulated + (wakeStartedAt.map { max(0, clock.elapsedTime - $0) } ?? 0)
    }
    public var runningApplications: [ApplicationTarget] {
        active.map { runningApplications(for: $0.policy) } ?? []
    }
    public func runningApplications(for policy: SessionPolicy) -> [ApplicationTarget] {
        policy.applicationTargets.filter { applicationIsRunning($0.bundleID) }
    }

    public func start(_ requestedPolicy: SessionPolicy, durationChoice: DurationChoice? = nil,
                      resumedStart: Date? = nil, resumedExpiration: Date? = nil) throws {
        var policy = requestedPolicy
        var duration: TimeInterval?
        switch policy {
        case .indefinite: break
        case .duration(let seconds, _):
            guard seconds.isFinite, seconds > 0, seconds <= Self.maximumDuration else { throw SessionError.invalidDuration }
            duration = seconds
        case .application(let bundleID, let name):
            guard !bundleID.isEmpty, applicationIsRunning(bundleID) else {
                throw SessionError.applicationNotRunning(name)
            }
        case .applications(let apps):
            guard !apps.isEmpty, apps.allSatisfy({ !$0.bundleID.isEmpty }) else { throw SessionError.invalidApplications }
            var seen = Set<String>()
            let unique = apps.filter { seen.insert($0.bundleID).inserted }
            guard unique.contains(where: { applicationIsRunning($0.bundleID) }) else {
                throw SessionError.applicationNotRunning("所选 App")
            }
            policy = .applications(unique)
        }
        if let choice = durationChoice {
            guard let duration, choice.seconds.isFinite, abs(choice.seconds - duration) < 0.001 else {
                throw SessionError.invalidDuration
            }
        }
        var timeToRun = duration
        if let expiration = resumedExpiration {
            let remaining = expiration.timeIntervalSince(clock.now)
            guard let duration, remaining.isFinite, remaining > 0, remaining <= duration + 1 else {
                throw SessionError.invalidDuration
            }
            timeToRun = remaining
        }

        try wake.acquire()
        if wakeStartedAt == nil { wakeStartedAt = clock.elapsedTime }
        active = ActiveSession(policy: policy, startedAt: resumedStart ?? clock.now,
                               expiresAt: resumedExpiration ?? duration.map { clock.now.addingTimeInterval($0) },
                               deadline: timeToRun.map { clock.elapsedTime + $0 }, durationChoice: durationChoice)
        lastEndReason = nil
        onChange?()
    }

    public func end(_ reason: SessionEndReason = .manual) {
        checkpointUsage()
        wakeStartedAt = nil
        wake.release()
        active = nil
        lastEndReason = reason
        onSessionEnded?(reason)
        onChange?()
    }

    public func checkConditions() {
        guard let session = active else { return }
        if let deadline = session.deadline, clock.elapsedTime >= deadline {
            end(.expired)
        } else if session.policy.kind == "application", runningApplications.isEmpty {
            end(.applicationQuit)
        }
    }

    func renewIfActive() throws {
        if active != nil { try wake.renew() }
    }

    public func checkpointUsage() {
        accumulated = accumulatedDuration
        if wakeStartedAt != nil { wakeStartedAt = clock.elapsedTime }
        onUsageCheckpoint?(accumulated)
    }

}
