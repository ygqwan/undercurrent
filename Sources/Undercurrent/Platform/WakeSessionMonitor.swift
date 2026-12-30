import Foundation
import UndercurrentCore

/// Tracks the business deadline even when every menu and window is closed.
final class WakeSessionMonitor {
    private let session: WakeSessionController
    private let lock: WakeSessionController
    private var manager: SessionManager { session.manager }
    private let check: () -> Void
    private let checkpoint: () -> Void
    private var monitoringKey: [MonitoringKey] = []
    private struct MonitoringKey: Equatable {
        let enabled: Bool
        let startedAt: Date?
        let deadline: TimeInterval?
        let kind: String
    }
    private var deadlineTimer: DispatchSourceTimer?
    private var applicationTimer: DispatchSourceTimer?
    private var usageTimer: DispatchSourceTimer?

    init(session: WakeSessionController, lock: WakeSessionController, check: @escaping () -> Void, checkpoint: @escaping () -> Void) {
        self.session = session
        self.lock = lock
        self.check = check
        self.checkpoint = checkpoint
    }

    func rescheduleIfNeeded() -> Bool {
        let key = [session, lock].map {
            MonitoringKey(enabled: $0.isEnabled, startedAt: $0.manager.active?.startedAt,
                          deadline: $0.manager.active?.deadline, kind: $0.configuration.policy.kind)
        }
        guard monitoringKey != key else { return false }
        monitoringKey = key
        deadlineTimer?.cancel(); deadlineTimer = nil
        applicationTimer?.cancel(); applicationTimer = nil
        scheduleDeadline(for: key)
        if key.contains(where: { $0.enabled && $0.kind == "application" }) {
            let timer = DispatchSource.makeTimerSource(queue: .main)
            timer.schedule(deadline: .now() + 15, repeating: 15, leeway: .seconds(1))
            timer.setEventHandler { [weak self] in self?.check() }
            timer.resume(); applicationTimer = timer
        }
        if manager.active != nil, usageTimer == nil {
            let timer = DispatchSource.makeTimerSource(queue: .main)
            timer.schedule(deadline: .now() + 30, repeating: 30, leeway: .seconds(2))
            timer.setEventHandler { [weak self] in
                guard let self, self.manager.active != nil else { return }
                self.manager.checkpointUsage()
                self.checkpoint()
            }
            timer.resume(); usageTimer = timer
        } else if manager.active == nil { usageTimer?.cancel(); usageTimer = nil }
        return true
    }

    // DispatchTime pauses in sleep, while the session's ContinuousClock keeps advancing.
    func rescheduleDeadlineAfterWake() {
        scheduleDeadline(for: monitoringKey)
    }

    private func scheduleDeadline(for key: [MonitoringKey]) {
        deadlineTimer?.cancel()
        guard let remaining = [manager.remaining, lock.manager.remaining].compactMap({ $0 }).min() else { deadlineTimer = nil; return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + max(0.02, remaining))
        timer.setEventHandler { [weak self] in
            guard let self, self.monitoringKey == key else { return }
            self.check()
            if self.monitoringKey == key { self.scheduleDeadline(for: key) }
        }
        timer.resume(); deadlineTimer = timer
    }

    deinit {
        deadlineTimer?.cancel()
        applicationTimer?.cancel()
        usageTimer?.cancel()
    }
}
