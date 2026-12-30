import AppKit
import UndercurrentCore

@MainActor final class StatusMenuController: NSObject {
    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let manager: SessionManager
    private let lockSession: WakeSessionController
    private let wakeSession: WakeSessionController
    private let popovers = MenuPopoverStack()
    private lazy var menu = StatusMenuContent(stack: popovers)
    private let blackout: BlackoutController
    private let displays: DisplayManager
    let privacy: PrivacyCoordinator
    private let wake: WakeController
    private let startup = LoginStartup()
    private lazy var preferences = SetupPreferencesController(session: wakeSession, login: startup)
    private let onboarding: BlackoutOnboardingState
    private var setupAssistant: SetupAssistantController?
    private lazy var updateChecker = UpdateChecker()
    var blackoutHotkey: BlackoutHotkey? {
        didSet {
            blackoutHotkey?.onChange = { [weak self] in
                self?.setupAssistant?.shortcutDidChange()
                self?.refresh()
            }
            refresh()
        }
    }
    private lazy var about = AboutWindowController(accumulatedDuration: { [weak self] in
        self?.manager.accumulatedDuration ?? 0
    }, blackoutCount: { [weak self] in self?.blackout.accumulatedBlackoutCount ?? 0 },
       updater: updateChecker,
       showSetup: { [weak self] in self?.showSetupAssistant() })
    private var headerTimer: DispatchSourceTimer?
    private var refreshScheduled = false
    private let statusWriter = StatusWriter()
    private let dateFormatter = ISO8601DateFormatter()
    private var displayReadings: [[String: Any]] = []
    private var displaySampleCount = 0
    private var statusWriteCount = 0
    private var uiRenderCount = 0
    private var headerUpdateCount = 0
    private var needsStatusWrite = false
    private var lastWrittenError: String?
    private struct RenderKey: Equatable {
        let sleep: ProtectionState
        let lock: ProtectionState
        let privacyEnabled: Bool
        let privacyPhase: BlackoutPrivacy.Phase
        let dark: Bool
        let startup: Bool
        let canManageStartup: Bool
        let shortcut: Shortcut?
        let recording: Bool
        let registered: Bool
        let blackoutReady: Bool
        let introComplete: Bool
    }
    private var lastModelKey: RenderKey?
    private var lastRenderedKey: RenderKey?
    private lazy var monitor = WakeSessionMonitor(session: wakeSession, lock: lockSession, check: { [weak self] in self?.checkConditions() },
                                               checkpoint: { [weak self] in self?.writeStatus() })
    private var lastToggle = Date.distantPast
    private(set) var errorMessage = ""
    private(set) var ready = false

    init(wakeSession: WakeSessionController, lockSession: WakeSessionController, blackout: BlackoutController, displays: DisplayManager, wake: WakeController, onboarding: BlackoutOnboardingState) {
        self.wakeSession = wakeSession
        self.lockSession = lockSession
        self.manager = wakeSession.manager
        self.blackout = blackout
        self.displays = displays
        privacy = PrivacyCoordinator(displays)
        self.wake = wake
        self.onboarding = onboarding
        super.init()
        connectMenu()
        manager.onChange = { [weak self] in self?.refresh() }
        wakeSession.onConfigurationChanged = { [weak self] configuration in
            WakeConfigurationStore.save(configuration)
            self?.refresh()
        }
        wakeSession.onStateChanged = { [weak self] in self?.refresh() }
        lockSession.manager.onChange = { [weak self] in self?.refresh() }
        lockSession.onStateChanged = { [weak self] in self?.refresh() }
        lockSession.onConfigurationChanged = { [weak self] configuration in
            WakeConfigurationStore.saveLock(configuration)
            self?.refresh()
        }
        privacy.invalidatePress = { [weak self] in self?.blackoutHotkey?.invalidatePress() }
        privacy.onUnlock = { [weak self] in
            guard let self else { return }
            self.perform(showAlert: false) { try self.blackout.restore() }
        }
        privacy.changed = { [weak self] in self?.refreshDisplays() }
        blackout.onChange = { [weak self] in
            self?.privacy.synchronize()
            self?.refreshDisplays()
        }
        onboarding.onChange = { [weak self] in
            self?.needsStatusWrite = true
            self?.refresh()
        }
        updateChecker.onChange = { [weak self] in
            guard let self else { return }
            self.about.refreshUpdate()
            self.menu.updateDownloadTitle(self.updateChecker.state.menuTitle)
        }
    }

    func startMonitoring() {
        ready = true
        if displays.protectedBackup {
            privacy.synchronize()
            privacy.requestLock("上次受保护黑屏被中断")
        }
        refreshDisplays()
    }

    func refreshDisplays() {
        displayReadings = displays.readings()
        displaySampleCount += 1
        refresh()
    }

    func applicationsChanged() {
        guard [lockSession, wakeSession].contains(where: { $0.isEnabled && $0.configuration.policy.kind == "application" }) else { return }
        checkConditions()
        refresh()
    }

    private func scheduleHeaderUpdate() {
        headerTimer?.cancel(); headerTimer = nil
        guard popovers.isShown else { return }
        let delays = [manager.remaining, lockSession.manager.remaining].compactMap { $0 }.compactMap(SessionPresentation.nextMinuteChange)
        guard let delay = delays.min() else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + delay)
        timer.setEventHandler { [weak self] in
            guard let self, self.popovers.isShown else { return }
            self.updateHeader()
            self.writeStatus()
            self.scheduleHeaderUpdate()
        }
        timer.resume(); headerTimer = timer
    }

    @objc private func statusEnvironmentChanged() {
        // Let AppKit finish moving the status item before redrawing it.
        DispatchQueue.main.async { [weak self] in self?.refreshStatusIcon() }
    }

    private func refreshStatusIcon() {
        guard let button = statusItem.button else { return }
        button.image = AppMetadata.menuBarIcon(wakeEnabled: wakeSession.isEnabled || lockSession.isEnabled)
        button.needsDisplay = true
    }

    private func connectMenu() {
        let workspace = NSWorkspace.shared.notificationCenter
        for event in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.screensDidWakeNotification,
                      NSWorkspace.sessionDidBecomeActiveNotification] {
            workspace.addObserver(self, selector: #selector(statusEnvironmentChanged), name: event, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(statusEnvironmentChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        statusItem.button?.setAccessibilityLabel(AppMetadata.name)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggleMenu)
        menu.onAction = { [weak self] action in self?.handleMenuAction(action) }
        popovers.onRootClosed = { [weak self] in
            guard let self else { return }
            self.headerTimer?.cancel()
            self.headerTimer = nil
            self.menu.hideHelp()
            self.statusItem.button?.needsDisplay = true
            self.writeStatus()
        }
    }

    private func handleMenuAction(_ action: StatusMenuAction) {
        switch action {
        case .toggleDisplays: toggleDisplays()
        case .changeShortcut: configureBlackoutShortcut()
        case .privacy(let enabled):
            guard !blackout.isDark, onboarding.canEnterBlackout || !enabled else { return }
            privacy.configure(enabled)
            refreshNow(forceRender: true)
        case .openGuide: showSetupAssistant()
        case .toggleStartup: toggleStartup()
        case .checkUpdates: checkForUpdates()
        case .about: showAbout()
        case .quit: if !privacy.state.active { NSApp.terminate(nil) }
        case .setEnabled(let kind, let enabled):
            perform { try session(for: kind).setEnabled(enabled) }
            refreshNow(forceRender: true)
        case .configure(let kind, let config): applyRule(config, to: kind)
        case .customDuration(let kind, let unit): customDuration(unit, for: kind)
        case .chooseApps(let kind, let row): showApplicationPicker(from: row, for: kind)
        }
    }

    private func session(for kind: Protection) -> WakeSessionController {
        kind == .lock ? lockSession : wakeSession
    }

    @discardableResult
    private func applyRule(_ rule: WakeConfiguration, to kind: Protection) -> Bool {
        perform { try session(for: kind).selectRule(rule) }
    }

    func chooseApplications() {
        showMenu()
        menu.sleep.rules.conditionRow.onSelect?()
        menu.sleep.rules.appsRow.onSelect?()
        writeStatus()
    }

    private func showApplicationPicker(from anchor: MenuChoiceRow, for kind: Protection) {
        let selectionKey = kind == .lock ? "selectedLockApplications" : AppPickerView.selectionKey
        menu.hideHelp()
        let width: CGFloat = 366
        popovers.showPicker(from: anchor, width: width) {
            let picker = AppPickerView(targets: session(for: kind).configuration.policy.applicationTargets, selectionKey: selectionKey,
                apply: { [weak self] targets in
                    guard let self, self.applyRule(.init(policy: .applications(targets)), to: kind) else { return }
                    if let data = try? JSONEncoder().encode(targets) {
                        UserDefaults.standard.set(data, forKey: selectionKey)
                    }
                    self.popovers.close(from: 1)
                }, cancel: { [weak self] in self?.popovers.close(from: 1) })
            return MenuPopoverController(rows: [(nil, picker, picker.frame.height)], width: width)
        }
    }

    @objc func showAbout() { hideMenu(); about.show() }
    @objc private func checkForUpdates() { showAbout(); updateChecker.check() }
    func showMenu() { if !popovers.isShown { toggleMenu() } }

    @objc private func toggleMenu() {
        if popovers.isShown { hideMenu(); return }
        guard let button = statusItem.button else { return }
        checkConditions()
        refreshNow(forceRender: true, opening: true)
        popovers.showRoot(menu.column, from: button)
        scheduleHeaderUpdate()
        writeStatus()
    }

    private func hideMenu() { popovers.close() }

    func showFirstUseIfNeeded() {
        if !onboarding.isCompleted && !UserDefaults.standard.bool(forKey: "setupDeferred") {
            showSetupAssistant()
        }
    }

    @objc private func showSetupAssistant() {
        guard let hotkey = blackoutHotkey, !blackout.isDark else { return }
        hideMenu()
        if setupAssistant == nil {
            setupAssistant = SetupAssistantController(consent: onboarding, hotkey: hotkey, preferences: preferences) { [weak self] completed in
                guard let self else { return }
                UserDefaults.standard.set(!completed && !self.onboarding.isCompleted, forKey: "setupDeferred")
                self.setupAssistant = nil
                self.refresh()
                if completed { DispatchQueue.main.async { [weak self] in self?.showMenu() } }
            }
        }
        setupAssistant?.show()
        refresh()
    }

    private func customDuration(_ unit: DurationUnit, for kind: Protection) {
        let reopen = popovers.isShown
        hideMenu()
        defer { if reopen { DispatchQueue.main.async { [weak self] in self?.showMenu() } } }
        let alert = NSAlert()
        alert.messageText = "自定义\(unit.title)"
        alert.informativeText = "输入大于零的整数。运行中的计时将从保存时重新开始。"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")
        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 26))
        input.placeholderString = "例如：30"
        alert.accessoryView = input
        alert.window.initialFirstResponder = input
        NSApplication.shared.activate(ignoringOtherApps: true)
        while alert.runModal() == .alertFirstButtonReturn {
            if let value = Int(input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)), value > 0 {
                let choice = DurationChoice(value: Double(value), unit: unit, isCustom: true)
                applyRule(.init(policy: .duration(seconds: choice.seconds, label: choice.label), durationChoice: choice), to: kind)
                return
            }
            alert.informativeText = "请输入大于零的整数。"
            NSSound.beep()
        }
    }

    @discardableResult
    func start(_ policy: SessionPolicy, durationChoice: DurationChoice? = nil) -> Bool {
        perform {
            try wakeSession.start(.init(policy: policy, durationChoice: durationChoice))
            appLog("WAKE START: " + policy.title)
        }
    }

    @discardableResult
    func configure(_ policy: SessionPolicy, durationChoice: DurationChoice? = nil, showAlert: Bool = true) -> Bool {
        perform(showAlert: showAlert) {
            try wakeSession.configure(.init(policy: policy, durationChoice: durationChoice))
            appLog("KEEPING METHOD: " + policy.title)
        }
    }

    @objc func endSession() { end(.manual) }

    func resume(_ request: ControlRequest) {
        guard let policy = request.policy, let enabled = request.resumeEnabled else { return }
        perform(showAlert: false) {
            try wakeSession.resume(.init(policy: policy, durationChoice: request.durationChoice), enabled: enabled,
                                   startedAt: request.resumeStartedAt, expiresAt: request.resumeExpiresAt,
                                   nextDefault: request.nextDefault, waiting: request.resumeWaiting == true)
            if let data = request.lockSnapshot {
                let lock = try ControlRequest.fromSavedState(data)
                if let policy = lock.policy {
                    try lockSession.resume(.init(policy: policy, durationChoice: lock.durationChoice),
                                           enabled: lock.resumeEnabled == true, startedAt: lock.resumeStartedAt,
                                           expiresAt: lock.resumeExpiresAt, waiting: lock.resumeWaiting == true)
                }
            } else if enabled && request.autoLockAllowed == false {
                // Older snapshots had a shared expiration for both protections.
                try lockSession.resume(.init(policy: policy, durationChoice: request.durationChoice),
                                       enabled: true, startedAt: request.resumeStartedAt,
                                       expiresAt: request.resumeExpiresAt, waiting: request.resumeWaiting == true)
            }
            if let dark = request.resumeBlackout, !privacy.state.active {
                try privacy.prepareBlackout(dark)
                try blackout.resume(dark)
            }
        }
    }

    func end(_ reason: SessionEndReason) {
        perform(showAlert: reason == .manual) {
            manager.end(reason)
            appLog("SESSION END: \(reason.rawValue)")
        }
    }

    func setWakeEnabled(_ enabled: Bool, showAlert: Bool = true) {
        perform(showAlert: showAlert) { try wakeSession.setEnabled(enabled) }
    }

    func setAutoLockAllowed(_ allowed: Bool) {
        perform { try lockSession.setEnabled(!allowed) }
    }

    func shortcutReleased() {
        if privacy.state.active {
            let phase = privacy.state.phase
            privacy.inspect()
            guard privacy.state.phase == phase, privacy.state.acceptsShortcut else { return }
            hideMenu()
            perform(showAlert: false) { try blackout.restore() }
        } else { toggleDisplays() }
    }

    @objc func toggleDisplays() {
        guard !privacy.state.active,
              Date().timeIntervalSince(lastToggle) > 0.35 else { return }
        lastToggle = Date()
        hideMenu()
        setBlackout(!blackout.isDark)
    }

    func restoreDisplays() { setBlackout(false) }

    func setBlackout(_ enabled: Bool) {
        guard !privacy.state.active else { return }
        perform(showAlert: !enabled || onboarding.canEnterBlackout || blackout.isDark) {
            try privacy.prepareBlackout(enabled)
            try blackout.setEnabled(enabled)
        }
    }

    func restoreForLifecycle() {
        guard !privacy.state.active else { return }
        perform(showAlert: false) { try blackout.restore() }
    }

    func cleanupForExit() {
        end(.applicationExit)
        lockSession.manager.end(.applicationExit)
        restoreForLifecycle()
    }

    @objc private func toggleStartup() {
        perform { try startup.setEnabled(!startup.isEnabled) }
        refreshNow(forceRender: true)
    }

    @objc private func configureBlackoutShortcut() {
        guard !privacy.state.active else { return }
        hideMenu()
        blackoutHotkey?.configure()
    }

    func systemWoke() {
        checkConditions(afterWake: true)
        monitor.rescheduleDeadlineAfterWake()
    }

    func checkConditions(afterWake: Bool = false) {
        for session in [wakeSession, lockSession] where session.isEnabled {
            do { try session.checkConditions(afterWake: afterWake) }
            catch { errorMessage = error.localizedDescription; appLog("ERROR: \(errorMessage)") }
        }
        refresh()
    }

    @discardableResult
    private func perform(showAlert: Bool = true, _ operation: () throws -> Void) -> Bool {
        var succeeded = true
        do { try operation(); errorMessage = "" }
        catch {
            succeeded = false
            errorMessage = error.localizedDescription
            appLog("ERROR: \(errorMessage)")
            if showAlert {
                let alert = NSAlert()
                alert.messageText = "操作未完成"
                alert.informativeText = errorMessage
                NSApplication.shared.activate(ignoringOtherApps: true)
                alert.runModal()
            }
        }
        refresh()
        return succeeded
    }

    func reportStartupError(_ error: Error) {
        errorMessage = error.localizedDescription
        appLog("Startup recovery failed: \(errorMessage)")
        refresh()
    }

    func refresh() {
        guard !refreshScheduled else { return }
        refreshScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self, self.refreshScheduled else { return }
            self.refreshNow()
        }
    }

    private func refreshNow(forceRender: Bool = false, opening: Bool = false) {
        refreshScheduled = false
        onboarding.updateShortcutAvailability(blackoutHotkey?.isRegistered == true && blackoutHotkey?.isRecording == false)
        let key = RenderKey(sleep: ProtectionState(wakeSession), lock: ProtectionState(lockSession),
            privacyEnabled: privacy.enabled, privacyPhase: privacy.state.phase, dark: blackout.isDark,
            startup: startup.isEnabled, canManageStartup: startup.canManage, shortcut: blackoutHotkey?.shortcut,
            recording: blackoutHotkey?.isRecording ?? false, registered: blackoutHotkey?.isRegistered ?? false,
            blackoutReady: onboarding.canEnterBlackout, introComplete: onboarding.isCompleted)
        let changed = lastModelKey != key
        if changed { updateMenuModel(key); lastModelKey = key }
        let monitoringChanged = monitor.rescheduleIfNeeded()
        if monitoringChanged { scheduleHeaderUpdate() }
        if forceRender || (popovers.isShown && lastRenderedKey != key) {
            renderMenu()
            popovers.updateRootSize()
            lastRenderedKey = key
        }
        if forceRender || popovers.isShown { updateHeader() }
        if !opening && (needsStatusWrite || changed || monitoringChanged || forceRender || lastWrittenError != errorMessage) { writeStatus() }
    }

    private func updateMenuModel(_ key: RenderKey) {
        let readyForBlackout = onboarding.canEnterBlackout
        blackoutHotkey?.isEnabled = readyForBlackout || blackout.isDark
        menu.updateModel(lock: key.lock, sleep: key.sleep, blackoutReady: readyForBlackout,
                         dark: key.dark, guideComplete: key.introComplete, loginEnabled: key.startup,
                         canManageLogin: key.canManageStartup, updateTitle: updateChecker.state.menuTitle,
                         privacyEnabled: key.privacyEnabled, phase: key.privacyPhase)
        if lastModelKey?.sleep.enabled != key.sleep.enabled || lastModelKey?.lock.enabled != key.lock.enabled {
            refreshStatusIcon()
        }
        let features = [(key.lock.enabled, "防锁屏"), (key.sleep.enabled, "防休眠"), (key.dark, "黑屏")]
        statusItem.button?.toolTip = ([AppMetadata.name] + features.filter { $0.0 }.map { $0.1 }).joined(separator: " · ")
    }

    private func updateHeader() {
        let previous = (menu.sleep.detail, menu.lock.detail)
        menu.sleep.render(remaining: manager.remaining)
        menu.lock.render(remaining: lockSession.manager.remaining)
        if previous != (menu.sleep.detail, menu.lock.detail) { headerUpdateCount += 1 }
    }

    private func renderMenu() {
        uiRenderCount += 1
        menu.render(hotkey: blackoutHotkey)
    }

    func writeStatus() {
        needsStatusWrite = false
        lastWrittenError = errorMessage
        statusWriteCount += 1
        var state: [String: Any] = [
            "schemaVersion": 8, "pid": ProcessInfo.processInfo.processIdentifier, "ready": ready,
            "dark": displays.isDark, "keepAwake": wake.isActive, "wakeEnabled": wakeSession.isEnabled,
            "allowsAutoLock": !lockSession.isEnabled, "preventsDisplaySleep": lockSession.manager.active != nil,
            "waitingForApplication": wakeSession.isWaitingForApplication, "launchAtLogin": startup.isEnabled,
            "displays": displayReadings, "version": AppMetadata.version,
            "accumulatedWakeSeconds": manager.accumulatedDuration,
            "accumulatedBlackoutCount": blackout.accumulatedBlackoutCount,
            "blackoutReady": onboarding.canEnterBlackout, "blackoutConsentCompleted": onboarding.isCompleted,
            "blackoutPracticeCompleted": onboarding.practiceCompleted, "blackoutAcknowledged": onboarding.acknowledged,
            "blackoutGuideVisible": setupAssistant?.window?.isVisible == true,
            "blackoutPrivacy": privacy.enabled, "privacyPhase": privacy.state.phase.rawValue,
            "privacyIncident": privacy.state.incident ?? "",
            "hotkey": privacy.state.active ? "" : blackoutHotkey?.shortcut.displayName ?? "", "hotkeyRegistered": blackoutHotkey?.isRegistered ?? false,
            "hotkeyError": blackoutHotkey?.errorMessage ?? "",
            "error": errorMessage, "updatedAt": dateFormatter.string(from: Date())
        ]
        state["performance"] = ["uiRenders": uiRenderCount, "headerUpdates": headerUpdateCount,
                                "statusWrites": statusWriteCount, "displaySamples": displaySampleCount,
                                "layoutPasses": menu.column.layoutPasses]
        state["menuTracking"] = popovers.isShown
        state["menuDepth"] = popovers.depth
        state["menuLayoutFits"] = menu.column.layoutIsValid
        state["menu"] = menu.snapshot(lockRemaining: lockSession.manager.remaining, sleepRemaining: manager.remaining)
        var lockState: [String: Any] = ["wakeEnabled": lockSession.isEnabled, "waitingForApplication": lockSession.isWaitingForApplication]
        SessionStatusSnapshot.append(to: &lockState, manager: lockSession.manager, configuration: lockSession.configuration,
                                     nextDefault: lockSession.defaultConfiguration, formatter: dateFormatter)
        state["lockSession"] = lockState
        SessionStatusSnapshot.append(to: &state, manager: manager, configuration: wakeSession.configuration, nextDefault: wakeSession.defaultConfiguration, formatter: dateFormatter)
        statusWriter.write(state)
    }

    func flushWrites() { statusWriter.flush() }

    deinit {
        headerTimer?.cancel()
    }
}
