import AppKit
import UndercurrentCore
import Darwin

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private let displays = DisplayManager()
    private let wake = WakeController(.systemIdleSleep)
    private lazy var lockSession = WakeSessionController(manager: SessionManager(
        wake: WakeController(.displayIdleSleep), applicationIsRunning: ApplicationMonitor.isRunning),
        configuration: WakeConfigurationStore.loadLock())
    private let onboarding = BlackoutOnboardingState(isCompleted: BlackoutConsentStore.isCompleted(at: AppPaths.blackoutConsent))
    private lazy var manager = SessionManager(wake: wake,
                                              initialAccumulatedDuration: UsageStore.load(),
                                              applicationIsRunning: ApplicationMonitor.isRunning)
    private lazy var blackout = BlackoutController(displays: displays, initialBlackoutCount: BlackoutUsageStore.load(),
                                                  canEnterBlackout: { [weak self] in self?.onboarding.canEnterBlackout ?? false })
    private lazy var wakeSession = WakeSessionController(manager: manager, configuration: WakeConfigurationStore.load())
    private lazy var menu = StatusMenuController(wakeSession: wakeSession, lockSession: lockSession, blackout: blackout, displays: displays, wake: wake, onboarding: onboarding)
    private lazy var blackoutHotkey = BlackoutHotkey(onToggle: { [weak self] in self?.menu.shortcutReleased() })
    private var signals: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let legacy = NSRunningApplication.runningApplications(withBundleIdentifier: "local.bytd.DisplayToggle")
                .filter { !$0.isTerminated }
            for application in legacy { application.terminate() }
            let deadline = Date().addingTimeInterval(3)
            while legacy.contains(where: { Darwin.kill($0.processIdentifier, 0) == 0 }), Date() < deadline { usleep(100_000) }
            guard !legacy.contains(where: { Darwin.kill($0.processIdentifier, 0) == 0 }) else {
                throw AppFailure.message("旧版应用尚未退出，请退出旧版后再启动 undercurrent。")
            }
            try FileManager.default.createDirectory(at: AppPaths.support, withIntermediateDirectories: true)
            let migration = try LegacyDataMigration.prepare(home: FileManager.default.homeDirectoryForCurrentUser,
                defaults: .standard, legacyDomain: "local.bytd.DisplayToggle", newDomain: AppPaths.bundleID)
            if !migration.alreadyComplete { appLog("Migrated \(migration.files) files and \(migration.preferences) preferences") }
            try displays.recoverIfNeeded()
            try displays.retryDeferred()
        } catch { menu.reportStartupError(error) }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(receiveCommand),
            name: .init(AppPaths.bundleID + ".command"), object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(systemWoke), name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(sessionChanged), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        workspace.addObserver(self, selector: #selector(displaysWoke), name: NSWorkspace.screensDidWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(applicationsChanged), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        workspace.addObserver(self, selector: #selector(applicationsChanged), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        for number in [SIGTERM, SIGINT, SIGHUP] {
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { NSApplication.shared.terminate(nil) }
            source.resume()
            signals.append(source)
        }
        menu.blackoutHotkey = blackoutHotkey
        manager.onUsageCheckpoint = UsageStore.save
        blackout.onCountChanged = BlackoutUsageStore.save
        menu.startMonitoring()
        DispatchQueue.main.async { [weak self] in self?.menu.showFirstUseIfNeeded() }
        appLog("Ready: independent blackout and wake controls")
    }

    @objc private func applicationsChanged() {
        DispatchQueue.main.async { [weak self] in self?.menu.applicationsChanged() }
    }

    @objc private func screensChanged() {
        if menu.privacy.state.active {
            blackoutHotkey.invalidatePress()
            menu.privacy.inspect()
            menu.refreshDisplays()
            return
        }
        do {
            try displays.retryDeferred()
            if try displays.topologyChanged() { menu.restoreForLifecycle() }
            menu.refreshDisplays()
        } catch { menu.reportStartupError(error); menu.restoreForLifecycle() }
    }

    @objc private func willSleep() {
        if menu.privacy.state.active { menu.privacy.sleeping() }
        else { menu.cleanup(.systemSleep) }
    }

    @objc private func systemWoke() {
        menu.privacy.requestLock("系统唤醒")
        menu.checkConditions()
    }

    @objc private func sessionChanged() { menu.privacy.requestLock("会话切换") }

    @objc private func displaysWoke() {
        if menu.privacy.state.active { menu.privacy.requestLock("显示器唤醒"); return }
        do { try displays.reapplyBlackout(); menu.refreshDisplays() }
        catch { menu.reportStartupError(error) }
    }

    @objc private func receiveCommand(_ notification: Notification) {
        guard let data = notification.userInfo?["request"] as? Data,
              let request = try? JSONDecoder().decode(ControlRequest.self, from: data) else { return }
        switch request.action {
        case .start, .configure:
            guard var policy = request.policy else { return }
            if case .application(let bundleID, _) = policy {
                let name = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.localizedName ?? bundleID
                policy = .application(bundleID: bundleID, name: name)
            }
            if case .applications(let apps) = policy {
                policy = .applications(apps.map { target in
                    let name = NSRunningApplication.runningApplications(withBundleIdentifier: target.bundleID).first?.localizedName ?? target.name
                    return .init(bundleID: target.bundleID, name: name)
                })
            }
            if request.action == .start { menu.start(policy, durationChoice: request.durationChoice) }
            else { menu.configure(policy, durationChoice: request.durationChoice, showAlert: false) }
        case .end: menu.endSession()
        case .toggle: menu.toggleDisplays()
        case .restore: menu.restoreDisplays()
        case .status: menu.writeStatus()
        case .blackout:
            if let enabled = request.blackout { menu.setBlackout(enabled) }
        case .about: menu.showAbout()
        case .chooseApps: menu.chooseApplications()
        case .enable: menu.setWakeEnabled(true, showAlert: false)
        case .disable: menu.setWakeEnabled(false, showAlert: false)
        case .resume: menu.resume(request)
        case .showMenu: menu.showMenu()
        case .autoLock: if let allowed = request.autoLockAllowed { menu.setAutoLockAllowed(allowed) }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        menu.cleanup(.applicationExit)
        UsageStore.flush()
        menu.writeStatus()
        menu.flushWrites()
    }
}
