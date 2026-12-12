import AppKit
import UndercurrentCore

final class StatusMenuController: NSObject {
    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let manager: SessionManager
    private let wakeSession: WakeSessionController
    private let popovers = MenuPopoverStack()
    private lazy var menu = StatusMenuContent(stack: popovers)
    private let blackout: BlackoutController
    private let displays: DisplayManager
    private let wake: WakeController
    private let startup = LoginStartup()
    private lazy var preferences = SetupPreferencesController(session: wakeSession, wake: wake, login: startup)
    private let onboarding: BlackoutOnboardingState
    private var setupAssistant: SetupAssistantController?
    private let updateChecker = UpdateChecker()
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
       checkForUpdates: { [weak self] in self?.checkForUpdates() },
       checkingUpdates: { [weak self] in self?.updateChecker.isChecking ?? false },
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
        let configuration: WakeConfiguration
        let enabled: Bool
        let active: Bool
        let waiting: Bool
        let allowLock: Bool
        let dark: Bool
        let startup: Bool
        let canManageStartup: Bool
        let shortcut: Shortcut?
        let recording: Bool
        let registered: Bool
        let blackoutReady: Bool
        let introComplete: Bool
        let checkingUpdates: Bool
        let runningCount: Int
    }
    private var lastModelKey: RenderKey?
    private var lastRenderedKey: RenderKey?
    private lazy var monitor = WakeSessionMonitor(session: wakeSession, check: { [weak self] in self?.checkConditions() },
                                               checkpoint: { [weak self] in self?.writeStatus() })
    private var lastToggle = Date.distantPast
    private(set) var errorMessage = ""
    private(set) var ready = false

    init(wakeSession: WakeSessionController, blackout: BlackoutController, displays: DisplayManager, wake: WakeController, onboarding: BlackoutOnboardingState) {
        self.wakeSession = wakeSession
        self.manager = wakeSession.manager
        self.blackout = blackout
        self.displays = displays
        self.wake = wake
        self.onboarding = onboarding
        super.init()
        connectMenu()
        manager.onChange = { [weak self] in self?.refresh() }
        wakeSession.onConfigurationChanged = { [weak self] configuration in
            WakeConfigurationStore.save(configuration)
            self?.refresh()
        }
        wakeSession.onStateChanged = { [weak self] in
            self?.preferences.sessionStateChanged()
            self?.refresh()
        }
        blackout.onChange = { [weak self] in self?.refreshDisplays() }
        onboarding.onChange = { [weak self] in
            self?.needsStatusWrite = true
            self?.refresh()
        }
        updateChecker.onChange = { [weak self] in self?.refresh() }
    }

    func startMonitoring() {
        ready = true
        refreshDisplays()
    }

    func refreshDisplays() {
        displayReadings = displays.readings()
        displaySampleCount += 1
        refresh()
    }

    func applicationsChanged() {
        guard wakeSession.isEnabled, wakeSession.configuration.policy.kind == "application" else { return }
        checkConditions()
        refresh()
    }

    private func scheduleHeaderUpdate() {
        headerTimer?.cancel(); headerTimer = nil
        guard popovers.isShown, let remaining = manager.remaining,
              let delay = SessionPresentation.nextMinuteChange(after: remaining) else { return }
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
        button.image = AppMetadata.menuBarIcon(wakeEnabled: wakeSession.isEnabled)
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
            self.menu.panel.scope.menuOpen = false
            self.menu.screen.hideHelp()
            self.statusItem.button?.needsDisplay = true
            self.writeStatus()
        }
    }

    private func handleMenuAction(_ action: StatusMenuAction) {
        switch action {
        case .toggleDisplays: toggleDisplays()
        case .changeShortcut: configureBlackoutShortcut()
        case .openGuide: showSetupAssistant()
        case .toggleStartup: hideMenu(); toggleStartup()
        case .checkUpdates: checkForUpdates()
        case .about: showAbout()
        case .quit: NSApp.terminate(nil)
        case .setWake(let enabled): setWakeEnabled(enabled)
        case .allowAutoLock(let allowed): setAutoLockAllowed(allowed)
        case .configure(let config): configure(config.policy, durationChoice: config.durationChoice)
        case .customDuration(let unit): customDuration(unit)
        case .chooseApps(let row): showApplicationPicker(from: row)
        }
    }

    func chooseApplications() {
        guard wakeSession.isEnabled else { return }
        showMenu()
        menu.rules.conditionRow.onSelect?()
        menu.rules.appsRow.onSelect?()
        writeStatus()
    }

    private func showApplicationPicker(from anchor: MenuChoiceRow) {
        guard wakeSession.isEnabled else { return }
        menu.screen.hideHelp()
        let width: CGFloat = 366
        popovers.showPicker(from: anchor, width: width) {
            let picker = AppPickerView(targets: wakeSession.configuration.policy.applicationTargets,
                apply: { [weak self] targets in
                    guard let self, self.wakeSession.isEnabled, self.configure(.applications(targets)) else { return }
                    if let data = try? JSONEncoder().encode(targets) {
                        UserDefaults.standard.set(data, forKey: AppPickerView.selectionKey)
                    }
                    self.popovers.close(from: 1)
                }, cancel: { [weak self] in self?.popovers.close(from: 1) })
            return MenuPopoverController(rows: [(nil, picker, picker.frame.height)], width: width)
        }
    }

    @objc func showAbout() { hideMenu(); about.show() }
    @objc private func checkForUpdates() { hideMenu(); updateChecker.check() }
    func showMenu() { if !popovers.isShown { toggleMenu() } }

    @objc private func toggleMenu() {
        if popovers.isShown { hideMenu(); return }
        guard let button = statusItem.button else { return }
        checkConditions()
        refreshNow(forceRender: true)
        popovers.showRoot(menu.column, from: button)
        menu.panel.scope.menuOpen = popovers.isShown && wakeSession.isEnabled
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

    private func customDuration(_ unit: DurationUnit) {
        let reopen = popovers.isShown
        hideMenu()
        defer { if reopen { DispatchQueue.main.async { [weak self] in self?.showMenu() } } }
        let alert = NSAlert()
        alert.messageText = "自定义\(unit.title)"
        alert.informativeText = "输入大于零的整数，保存后立即更新当前防休眠会话。"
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
                configure(.duration(seconds: choice.seconds, label: choice.label), durationChoice: choice)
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
            if wakeSession.isEnabled, let allow = request.autoLockAllowed {
                try wake.setOptions(.init(allowsAutoLock: allow))
            }
            if let dark = request.resumeBlackout { try blackout.resume(dark) }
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
        guard wakeSession.isEnabled else { return }
        perform {
            try preferences.setSessionOptions(.init(allowsAutoLock: allowed))
            appLog("AUTO LOCK: " + (allowed ? "allowed" : "prevent idle display sleep"))
        }
    }

    @objc func toggleDisplays() {
        // A menu key equivalent and the global key-release event can arrive together.
        guard Date().timeIntervalSince(lastToggle) > 0.35 else { return }
        lastToggle = Date()
        hideMenu()
        perform(showAlert: onboarding.canEnterBlackout || blackout.isDark) { try blackout.toggle() }
    }

    @objc func restoreDisplays() {
        perform { try blackout.restore() }
    }

    func setBlackout(_ enabled: Bool) {
        perform(showAlert: !enabled || onboarding.canEnterBlackout || blackout.isDark) { try blackout.setEnabled(enabled) }
    }

    func restoreForLifecycle() { perform(showAlert: false) { try blackout.restore() } }

    func cleanup(_ reason: SessionEndReason) {
        end(reason)
        restoreForLifecycle()
    }

    @objc private func toggleStartup() {
        perform { try startup.setEnabled(!startup.isEnabled) }
    }

    @objc private func configureBlackoutShortcut() { hideMenu(); blackoutHotkey?.configure() }


    func checkConditions() {
        guard wakeSession.isEnabled else { return }
        let before = manager.active
        do { try wakeSession.checkConditions() }
        catch { errorMessage = error.localizedDescription; appLog("ERROR: \(errorMessage)"); refresh() }
        refresh()
        if before != nil, manager.active == nil { appLog("SESSION END: \(manager.lastEndReason?.rawValue ?? "unknown")") }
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

    private func refreshNow(forceRender: Bool = false) {
        refreshScheduled = false
        onboarding.updateShortcutAvailability(blackoutHotkey?.isRegistered == true && blackoutHotkey?.isRecording == false)
        let key = RenderKey(configuration: wakeSession.configuration, enabled: wakeSession.isEnabled, active: manager.active != nil,
            waiting: wakeSession.isWaitingForApplication, allowLock: wake.options.allowsAutoLock, dark: blackout.isDark,
            startup: startup.isEnabled, canManageStartup: startup.canManage, shortcut: blackoutHotkey?.shortcut,
            recording: blackoutHotkey?.isRecording ?? false, registered: blackoutHotkey?.isRegistered ?? false,
            blackoutReady: onboarding.canEnterBlackout, introComplete: onboarding.isCompleted, checkingUpdates: updateChecker.isChecking, runningCount: manager.runningApplications.count)
        let changed = lastModelKey != key
        if changed { updateMenuModel(); lastModelKey = key }
        let monitoringChanged = monitor.rescheduleIfNeeded()
        if monitoringChanged { scheduleHeaderUpdate() }
        if forceRender || (popovers.isShown && lastRenderedKey != key) {
            renderMenu()
            popovers.updateRootSize()
            lastRenderedKey = key
        }
        if forceRender || popovers.isShown { updateHeader() }
        if needsStatusWrite || changed || monitoringChanged || forceRender || lastWrittenError != errorMessage { writeStatus() }
    }

    private func updateMenuModel() {
        let readyForBlackout = onboarding.canEnterBlackout
        blackoutHotkey?.isEnabled = readyForBlackout || blackout.isDark
        let presentation = SessionPresentation(session: manager.active, remaining: manager.remaining,
                                               runningCount: manager.runningApplications.count, configuration: wakeSession.configuration)
        menu.updateModel(presentation, enabled: wakeSession.isEnabled, allowsAutoLock: wake.options.allowsAutoLock,
                         blackoutReady: readyForBlackout, dark: blackout.isDark, guideComplete: onboarding.isCompleted,
                         loginEnabled: startup.isEnabled, canManageLogin: startup.canManage, checking: updateChecker.isChecking)
        if lastModelKey?.enabled != wakeSession.isEnabled { refreshStatusIcon() }
        statusItem.button?.toolTip = "undercurrent · " + (wakeSession.isEnabled ? "防休眠开启 · " + wakeSession.configuration.policy.title : "防休眠关闭") + " · 黑屏" + (blackout.isDark ? "开启" : "关闭")
    }

    private var headerText: String {
        if !wakeSession.isEnabled { return "已关闭" }
        if wakeSession.isWaitingForApplication { return "等待 App 运行" }
        if let remaining = manager.remaining { return "剩余 " + SessionPresentation.minuteClockText(remaining) }
        if let session = manager.active, session.policy.kind == "application" {
            let apps = session.policy.applicationTargets
            return apps.count == 1 ? apps[0].name + "运行中" : "\(manager.runningApplications.count)/\(apps.count) 运行中"
        }
        return "无限期"
    }

    private func updateHeader() {
        let old = menu.header.renderedStatus
        menu.header.update(enabled: wakeSession.isEnabled, text: headerText, waiting: wakeSession.isWaitingForApplication)
        if wakeSession.isEnabled {
            let apps = wakeSession.configuration.policy.applicationTargets.map(\.name).joined(separator: "、")
            let scope: String
            if wakeSession.isWaitingForApplication { scope = "等待 " + apps + " 运行" }
            else if !apps.isEmpty { scope = apps + " 运行期间" }
            else if let remaining = manager.remaining { scope = "剩余 " + SessionPresentation.minuteClockText(remaining) + "内" }
            else { scope = "直到手动结束" }
            menu.panel.scope.update(scope + (apps.isEmpty && !wake.options.allowsAutoLock ? "，两项同时生效" : ""), scroll: !apps.isEmpty)
            menu.panel.scope.menuOpen = popovers.isShown
        }
        if old != menu.header.renderedStatus { headerUpdateCount += 1 }
    }

    private func renderMenu() {
        uiRenderCount += 1
        menu.render(enabled: wakeSession.isEnabled, waiting: wakeSession.isWaitingForApplication,
                    configuration: wakeSession.configuration, allowsAutoLock: wake.options.allowsAutoLock, hotkey: blackoutHotkey)
    }

    func writeStatus() {
        needsStatusWrite = false
        lastWrittenError = errorMessage
        statusWriteCount += 1
        var state: [String: Any] = [
            "schemaVersion": 7, "pid": ProcessInfo.processInfo.processIdentifier, "ready": ready,
            "dark": displays.isDark, "keepAwake": wake.isActive, "wakeEnabled": wakeSession.isEnabled,
            "allowsAutoLock": wake.options.allowsAutoLock, "preventsDisplaySleep": wake.preventsDisplaySleep,
            "waitingForApplication": wakeSession.isWaitingForApplication, "launchAtLogin": startup.isEnabled,
            "displays": displayReadings, "version": AppMetadata.version,
            "accumulatedWakeSeconds": manager.accumulatedDuration,
            "accumulatedBlackoutCount": blackout.accumulatedBlackoutCount,
            "blackoutReady": onboarding.canEnterBlackout, "blackoutConsentCompleted": onboarding.isCompleted,
            "blackoutPracticeCompleted": onboarding.practiceCompleted, "blackoutAcknowledged": onboarding.acknowledged,
            "blackoutGuideVisible": setupAssistant?.window?.isVisible == true,
            "hotkey": blackoutHotkey?.shortcut.displayName ?? "", "hotkeyRegistered": blackoutHotkey?.isRegistered ?? false,
            "hotkeyError": blackoutHotkey?.errorMessage ?? "",
            "error": errorMessage, "updatedAt": dateFormatter.string(from: Date())
        ]
        state["performance"] = ["uiRenders": uiRenderCount, "headerUpdates": headerUpdateCount,
                                "statusWrites": statusWriteCount, "displaySamples": displaySampleCount,
                                "layoutPasses": menu.column.layoutPasses]
        state["menuTracking"] = popovers.isShown
        state["menuDepth"] = popovers.depth
        state["menuLayoutFits"] = menu.column.layoutIsValid
        state["menu"] = menu.snapshot(enabled: wakeSession.isEnabled, allowsAutoLock: wake.options.allowsAutoLock, badge: headerText)
        SessionStatusSnapshot.append(to: &state, manager: manager, configuration: wakeSession.configuration, nextDefault: wakeSession.defaultConfiguration, formatter: dateFormatter)
        statusWriter.write(state)
    }

    func flushWrites() { statusWriter.flush() }

    deinit {
        headerTimer?.cancel()
    }
}
