import Foundation
import UndercurrentCore

/// Tracks the business deadline even when every menu and window is closed.
final class WakeSessionMonitor {
    private let session: WakeSessionController
    private var manager: SessionManager { session.manager }
    private let check: () -> Void
    private let checkpoint: () -> Void
    private var monitoringKey: MonitoringKey?
    private struct MonitoringKey: Equatable {
        let enabled: Bool
        let startedAt: Date?
        let deadline: TimeInterval?
        let kind: String
    }
    private var deadlineTimer: DispatchSourceTimer?
    private var applicationTimer: DispatchSourceTimer?
    private var usageTimer: DispatchSourceTimer?

    init(session: WakeSessionController, check: @escaping () -> Void, checkpoint: @escaping () -> Void) {
        self.session = session
        self.check = check
        self.checkpoint = checkpoint
    }

    func rescheduleIfNeeded() -> Bool {
        let key = MonitoringKey(enabled: session.isEnabled, startedAt: manager.active?.startedAt,
                                deadline: manager.active?.deadline, kind: session.configuration.policy.kind)
        guard monitoringKey != key else { return false }
        monitoringKey = key
        deadlineTimer?.cancel(); deadlineTimer = nil
        applicationTimer?.cancel(); applicationTimer = nil
        if manager.remaining != nil { scheduleDeadline(for: key) }
        if key.enabled && key.kind == "application" {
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

    private func scheduleDeadline(for key: MonitoringKey) {
        deadlineTimer?.cancel()
        guard let remaining = manager.remaining else { deadlineTimer = nil; return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + max(0.02, remaining))
        timer.setEventHandler { [weak self] in
            guard let self, self.monitoringKey == key else { return }
            self.check()
            if self.manager.remaining != nil { self.scheduleDeadline(for: key) }
        }
        timer.resume(); deadlineTimer = timer
    }

    deinit {
        deadlineTimer?.cancel()
        applicationTimer?.cancel()
        usageTimer?.cancel()
    }
}
