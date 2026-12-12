import AppKit
import UndercurrentCore

protocol SetupShortcut: AnyObject {
    var shortcut: Shortcut { get }
    var isRegistered: Bool { get }
    var isRecording: Bool { get }
    var errorMessage: String { get }
    func beginPractice(in window: NSWindow, onRelease: @escaping () -> Void)
    func endPractice()
    func configure()
}
extension BlackoutHotkey: SetupShortcut {}

/// The window edits a draft until Finish. Only the shortcut recorder saves its
/// own selection immediately, since practice must use the registered shortcut.
final class SetupAssistantController: NSWindowController, NSWindowDelegate {
    private let ui = SetupAssistantView()
    private let consent: BlackoutOnboardingState
    private let hotkey: SetupShortcut
    private let preferences: SetupPreferenceEditing
    private let onClose: (Bool) -> Void
    private var original: SetupPreferences
    private var draft: SetupPreferences
    private var step: SetupStep = .welcome
    private var finished = false
    private var practicedShortcut: Shortcut?
    private var appPicker: AppPickerWindowController?
    private var conditionChoices: [WakeConfiguration] = []

    init(consent: BlackoutOnboardingState, hotkey: SetupShortcut, preferences: SetupPreferenceEditing,
         onClose: @escaping (Bool) -> Void) {
        self.consent = consent
        self.hotkey = hotkey
        self.preferences = preferences
        self.onClose = onClose
        original = preferences.current
        draft = original
        let window = NSWindow(contentRect: ui.bounds, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init(window: window)
        window.title = "设置 undercurrent"
        window.contentView = ui
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        ui.back.target = self
        ui.next.target = self
        ui.later.target = self
        ui.back.action = #selector(previousStep)
        ui.next.action = #selector(nextStep)
        ui.later.action = #selector(deferSetup)
    }
    required init?(coder: NSCoder) { fatalError() }

    func show() {
        if window?.isVisible != true {
            original = preferences.current
            draft = original
            step = .welcome
            finished = false
            practicedShortcut = hotkey.shortcut
            consent.setGuideOpen(true)
            // Carbon delivers one release for each completed shortcut. The real
            // display action stays intercepted throughout the assistant.
            if let window {
                hotkey.beginPractice(in: window) { [weak self] in self?.practiceShortcut() }
            }
            renderPage()
        }
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func practiceShortcut() {
        guard step == .practice, hotkey.isRegistered, !hotkey.isRecording else { return }
        consent.updateShortcutAvailability(true)
        consent.recordShortcutRelease()
        renderPage()
    }

    @objc private func changeShortcut() {
        hotkey.configure()
        shortcutDidChange()
    }

    func shortcutDidChange() {
        guard window?.isVisible == true else { return }
        consent.updateShortcutAvailability(hotkey.isRegistered && !hotkey.isRecording)
        if practicedShortcut != hotkey.shortcut || !hotkey.isRegistered {
            practicedShortcut = hotkey.shortcut
            consent.resetPractice()
            if step.rawValue > SetupStep.shortcut.rawValue { step = .shortcut }
        }
        renderPage()
    }

    @objc private func previousStep() {
        guard let previous = SetupStep(rawValue: step.rawValue - 1) else { return }
        step = previous
        renderPage()
    }
    @objc private func nextStep() {
        if step == .shortcut && !hotkey.isRegistered { return }
        if step.rawValue >= SetupStep.practice.rawValue && !consent.practiceCompleted { return }
        if let next = SetupStep(rawValue: step.rawValue + 1) {
            step = next
            renderPage()
        } else {
            do {
                consent.acknowledge(true)
                finished = try consent.complete {
                    try preferences.commit(original: original, draft: draft, shortcut: hotkey.shortcut.displayName)
                }
                if finished { close() }
            } catch {
                ui.errorMessage.stringValue = "保存设置失败。" + error.localizedDescription
            }
        }
    }

    private func renderPage() {
        let keys = hotkey.shortcut.displayName
        ui.next.isEnabled = true
        switch step {
        case .welcome:
            ui.begin(step, title: "欢迎使用 undercurrent", instruction: "在菜单栏中，分别控制所有显示器和电脑的闲置休眠。")
            let features = NSStackView(views: [
                SetupAssistantView.featureCard(symbol: "display.2", title: "关闭所有屏幕",
                    description: "一起调黑所有显示器，再用同一个快捷键恢复。"),
                SetupAssistantView.featureCard(symbol: "moon", title: "保持电脑唤醒",
                    description: "按时长或 App 运行条件保持唤醒，并可同时防止自动锁屏。")
            ])
            features.distribution = .fillEqually
            features.spacing = 12
            ui.add(features)
        case .shortcut:
            ui.begin(step, title: "选择黑屏快捷键", instruction: "选择一个容易记住的组合。黑屏后需要用它恢复所有显示器。")
            ui.add(SetupAssistantView.text(keys, size: 32, weight: .medium))
            ui.add(SetupAssistantView.text(hotkey.shortcut.readableName, size: 14, secondary: true))
            ui.add(NSButton(title: "设置快捷键…", target: self, action: #selector(changeShortcut)), fullWidth: false)
            if !hotkey.isRegistered {
                ui.next.isEnabled = false
                ui.errorMessage.stringValue = "快捷键不可用，请重新设置。" + hotkey.errorMessage
            }
        case .practice:
            ui.begin(step, title: "练习关闭和恢复屏幕", instruction: "按下并松开快捷键两次。练习只改变下面两块模拟屏幕。")
            let monitors = NSStackView(views: [PracticeDisplayView(), PracticeDisplayView()])
            monitors.spacing = 14
            monitors.alignment = .centerY
            for case let display as PracticeDisplayView in monitors.arrangedSubviews {
                display.simulatesBlackout = consent.phase == .awaitingRestore
            }
            let centered = NSStackView(views: [monitors])
            centered.orientation = .vertical
            centered.alignment = .centerX
            ui.add(centered)
            let prompt: String
            switch consent.phase {
            case .awaitingBlackout: prompt = "按 " + keys + " 模拟关闭"
            case .awaitingRestore: prompt = "再次按 " + keys + " 模拟恢复"
            case .restored: prompt = "✓  两块屏幕已恢复。按 " + keys + " 再练一次，或点击“下一步”。"
            }
            ui.add(SetupAssistantView.text(prompt, size: 16, weight: .semibold))
            let warning = SetupAssistantView.text("真正黑屏后，必须再次使用快捷键 " + keys + " 才能恢复屏幕显示。", size: 13)
            warning.textColor = .systemRed
            ui.add(warning)
            ui.next.isEnabled = consent.practiceCompleted
        case .preferences:
            ui.begin(step, title: "设置休眠偏好", instruction: "下次从菜单开启防休眠时使用这些设置。")
            showPreferenceControls()
        case .review:
            ui.begin(step, title: "确认并完成设置", instruction: "点击完成即确认已掌握恢复方式。完成后可从菜单主动使用黑屏或开始防休眠。")
            for (title, value) in [("恢复快捷键", keys), ("保持唤醒时", lockTitle), ("结束条件", draft.configuration.policy.title),
                                   ("开机自启动", draft.launchAtLogin ? "开启" : "关闭")] {
                ui.add(SetupAssistantView.settingsRow(title, control: SetupAssistantView.text(value, size: 14, weight: .medium)))
            }
        }
    }

    private var lockTitle: String { draft.options.allowsAutoLock ? "允许系统自动锁屏" : "同时防止自动锁屏" }

    private func showPreferenceControls() {
        let lock = NSPopUpButton()
        lock.addItems(withTitles: ["同时防止自动锁屏", "允许系统自动锁屏"])
        lock.selectItem(at: draft.options.allowsAutoLock ? 1 : 0)
        lock.target = self
        lock.action = #selector(chooseLock(_:))
        lock.setAccessibilityLabel("保持唤醒时")
        ui.add(SetupAssistantView.settingsRow("保持唤醒时", control: lock))
        conditionChoices = [.init()]
        for choice in [DurationChoice(value: 30, unit: .minutes), DurationChoice(value: 5, unit: .hours)] {
            conditionChoices.append(.init(policy: .duration(seconds: choice.seconds, label: choice.label), durationChoice: choice))
        }
        if !conditionChoices.contains(draft.configuration) { conditionChoices.append(draft.configuration) }
        let conditions = NSPopUpButton()
        conditions.addItems(withTitles: conditionChoices.map { $0.policy.title } + ["选择 App…"])
        conditions.selectItem(at: conditionChoices.firstIndex(of: draft.configuration) ?? 0)
        conditions.target = self
        conditions.action = #selector(chooseCondition(_:))
        conditions.setAccessibilityLabel("默认结束条件")
        ui.add(SetupAssistantView.settingsRow("默认结束条件", control: conditions))
        let login = NSSwitch()
        login.state = draft.launchAtLogin ? .on : .off
        login.target = self
        login.action = #selector(chooseLogin(_:))
        login.setAccessibilityLabel("开机自启动")
        ui.add(SetupAssistantView.settingsRow("开机自启动", control: login))
    }

    @objc private func chooseLock(_ sender: NSPopUpButton) { draft.options.allowsAutoLock = sender.indexOfSelectedItem == 1 }
    @objc private func chooseLogin(_ sender: NSSwitch) { draft.launchAtLogin = sender.state == .on }
    @objc private func chooseCondition(_ sender: NSPopUpButton) {
        if conditionChoices.indices.contains(sender.indexOfSelectedItem) {
            draft.configuration = conditionChoices[sender.indexOfSelectedItem]
            return
        }
        sender.selectItem(at: conditionChoices.firstIndex(of: draft.configuration) ?? 0)
        if appPicker == nil {
            appPicker = AppPickerWindowController(apply: { [weak self] targets in
                guard let self else { return false }
                self.draft.configuration = .init(policy: .applications(targets))
                return true
            }, didSave: { [weak self] in self?.renderPage() })
        }
        appPicker?.show(targets: draft.configuration.policy.applicationTargets)
    }

    override func cancelOperation(_ sender: Any?) { close() }

    @objc private func deferSetup() { close() }

    func windowWillClose(_ notification: Notification) {
        hotkey.endPractice()
        appPicker?.close()
        consent.setGuideOpen(false)
        onClose(finished)
    }
}

