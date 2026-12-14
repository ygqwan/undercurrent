import AppKit
import UndercurrentCore

@MainActor final class PrivacyCoordinator {
    private let displays: DisplayManager
    private let runLock: (@escaping (Bool) -> Void) -> Void
    private var timer: DispatchSourceTimer?
    private let preference = "blackoutPrivacy"
    private let defaults: UserDefaults
    private(set) var enabled: Bool
    private(set) var state = BlackoutPrivacy()
    var onUnlock: (() -> Void)?
    var changed: (() -> Void)?
    var invalidatePress: (() -> Void)?

    init(_ displays: DisplayManager, defaults: UserDefaults = .standard, runLock: ((@escaping (Bool) -> Void) -> Void)? = nil) {
        self.displays = displays
        self.defaults = defaults
        enabled = defaults.bool(forKey: preference)
        self.runLock = runLock ?? ScreenLockRequest().run
    }

    func configure(_ value: Bool) {
        guard !displays.isDark, enabled != value else { return }
        enabled = value
        defaults.set(value, forKey: preference)
        changed?()
    }

    func prepareBlackout(_ dark: Bool) throws {
        if dark && enabled && NativeScreenLock.function == nil {
            throw AppFailure.message("当前系统的锁屏接口不可用，已取消黑屏。请使用 ⌃⌘Q 手动锁屏。")
        }
        displays.protectNextBlackout = enabled
    }

    func synchronize() {
        invalidatePress?()
        guard displays.protectedBackup else {
            timer?.cancel()
            timer = nil
            state.restored()
            return
        }
        guard !state.active else { return }
        state.begin()
        let monitor = DispatchSource.makeTimerSource(queue: .main)
        monitor.schedule(deadline: .now() + 0.75, repeating: 0.75)
        monitor.setEventHandler { [weak self] in self?.inspect() }
        timer = monitor
        monitor.resume()
    }

    func sleeping() {
        invalidatePress?()
        state.sleeping()
        changed?()
    }

    func inspect() {
        guard state.phase == .monitoring else { return }
        do {
            if try !displays.blackoutIntact() { requestLock("显示器变化或 Gamma 失效") }
        } catch { requestLock("无法读取显示器状态") }
    }

    func requestLock(_ reason: String) {
        guard let token = state.request(reason) else { return }
        invalidatePress?()
        timer?.cancel()
        let observer = DispatchSource.makeTimerSource(queue: .main)
        observer.schedule(deadline: .now(), repeating: .milliseconds(250))
        observer.setEventHandler { [weak self] in self?.inspectSession() }
        timer = observer
        observer.resume()
        appLog("Privacy: \(reason)，请求锁屏")
        runLock { [weak self] ran in
            guard let self else { return }
            self.state.completed(token, ran: ran)
            self.invalidatePress?()
            self.inspectSession()
            appLog(ran ? "Privacy: 系统锁屏调用已返回" : "Privacy: 系统锁屏请求失败或超时")
            self.changed?()
        }
        changed?()
    }

    private func inspectSession() {
        guard state.incident != nil else { return }
        // This undocumented flag normally disappears on unlock. Never infer
        // a transition from absence alone, a background session or a failed read.
        guard let info = CGSessionCopyCurrentDictionary() as? [String: Any],
              let auditID = info["kCGSSessionAuditIDKey"] as? UInt32,
              info["kCGSSessionOnConsoleKey"] as? Bool == true,
              info["kCGSessionLoginDoneKey"] as? Bool == true else {
            _ = state.observe(session: nil, locked: false)
            return
        }
        let flag = info["CGSSessionScreenIsLocked"]
        let locked = flag as? Bool ?? (flag != nil)
        let previous = state.phase
        if state.observe(session: auditID, locked: locked) {
            timer?.cancel()
            timer = nil
            invalidatePress?()
            appLog("Privacy: 检测到系统解锁，结束本轮黑屏")
            onUnlock?()
        } else if previous != state.phase {
            invalidatePress?()
            appLog("Privacy: 检测到系统锁屏")
            changed?()
        }
    }

    deinit { timer?.cancel() }
}
