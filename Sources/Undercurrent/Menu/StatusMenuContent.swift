import AppKit
import UndercurrentCore

enum Protection: CaseIterable { case lock, sleep }

enum StatusMenuAction {
    case privacy(Bool)
    case toggleDisplays, changeShortcut, openGuide, toggleStartup, checkUpdates, about, quit
    case setEnabled(Protection, Bool), configure(Protection, WakeConfiguration)
    case customDuration(Protection, DurationUnit), chooseApps(Protection, MenuChoiceRow)
}

struct ProtectionState: Equatable {
    let configuration: WakeConfiguration
    let enabled: Bool
    let waiting: Bool
    let runningCount: Int

    init(configuration: WakeConfiguration, enabled: Bool, waiting: Bool = false, runningCount: Int = 0) {
        self.configuration = configuration
        self.enabled = enabled
        self.waiting = waiting
        self.runningCount = runningCount
    }

    init(_ session: WakeSessionController) {
        configuration = session.configuration
        enabled = session.isEnabled
        waiting = session.isWaitingForApplication
        runningCount = session.manager.runningApplications.count
    }

    func detail(remaining: TimeInterval?) -> String {
        let policy = configuration.policy
        if !enabled {
            return policy.kind == "duration" ? "开启后持续 " + policy.title : policy.title
        }
        if let remaining {
            let minutes = Int(ceil(max(0, remaining) / 60))
            let hours = minutes / 60
            let parts = [hours > 0 ? "\(hours) 小时" : nil,
                         minutes % 60 > 0 || hours == 0 ? "\(minutes % 60) 分钟" : nil]
            return "剩余 " + parts.compactMap { $0 }.joined(separator: " ")
        }
        let apps = policy.applicationTargets
        if waiting { return apps.count == 1 ? "等待 \(apps[0].name) 启动" : "等待所选 App 启动" }
        if apps.count == 1 { return apps[0].name + " 运行中" }
        if !apps.isEmpty { return "\(runningCount)/\(apps.count) 个 App 运行中" }
        return "持续运行，直到手动关闭"
    }
}

final class ProtectionRows {
    let rules: WakeRuleMenus
    let control: WakeSwitchMenuView
    let item: NSMenuItem
    private(set) var state: ProtectionState?
    private(set) var detail = ""

    init(_ kind: Protection, stack: MenuPopoverStack) {
        let title = kind == .lock ? "防止自动锁屏" : "防止电脑自动休眠"
        item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        control = WakeSwitchMenuView(title, symbol: kind == .lock ? "lock.open" : "moon")
        rules = WakeRuleMenus(stack: stack)
    }

    func update(_ value: ProtectionState) {
        guard state != value else { return }
        if state?.configuration != value.configuration {
            rules.update(SessionPresentation(session: nil, remaining: nil, runningCount: value.runningCount,
                                             configuration: value.configuration))
        }
        state = value
        item.state = value.enabled ? .on : .off
    }

    func render(remaining: TimeInterval?) {
        guard let state else { return }
        if control.renderedEnabled != state.enabled { control.update(enabled: state.enabled) }
        detail = state.detail(remaining: remaining)
        let policy = state.configuration.policy
        let names = policy.applicationTargets.map(\.name).joined(separator: "、")
        let help = item.title + " · 结束条件：" + (names.isEmpty ? policy.title : names)
        rules.conditionRow.setDetail(detail, active: state.enabled && !state.waiting, help: help)
    }
}

final class StatusMenuContent {
    let lock: ProtectionRows
    let sleep: ProtectionRows
    let screen = ScreenControlMenuView()
    let tree = NSMenu()
    private let privacy = NSMenuItem(title: "黑屏隐私保护", action: nil, keyEquivalent: "")
    private let privacyRow = WakeSwitchMenuView(
        "黑屏隐私保护", style: .detail,
        help: "• 黑屏期间仅允许使用快捷键恢复亮屏。\n• 检测到非快捷键亮屏时，自动尝试锁定 Mac。\n• 隐私保护无法替代系统锁屏。")
    private let shortcut = MenuChoiceRow(title: "设置黑屏快捷键", leading: MenuLayout.primaryTextX, style: .detail)
    private var phase = BlackoutPrivacy.Phase.idle
    private let guide = NSMenuItem(title: "新人引导…", action: nil, keyEquivalent: "")
    private let blackout = NSMenuItem(title: "关闭所有屏幕", action: nil, keyEquivalent: "")
    private let launch = NSMenuItem(title: "开机自启动", action: nil, keyEquivalent: "")
    private let login = WakeSwitchMenuView("开机自启动", symbol: "arrow.up.forward.app", style: .action)
    private let updates = NSMenuItem(title: "检查更新…", action: nil, keyEquivalent: "")
    private let updateRow = MenuChoiceRow(title: "检查更新…", leading: MenuLayout.primaryTextX,
                                         style: .action("arrow.triangle.2.circlepath"))
    private var rows: [(NSMenuItem?, NSView, CGFloat)] = []
    private(set) lazy var column = MenuPopoverController(rows: rows, width: MenuLayout.rootWidth)
    var onAction: ((StatusMenuAction) -> Void)?

    init(stack: MenuPopoverStack) {
        lock = ProtectionRows(.lock, stack: stack)
        sleep = ProtectionRows(.sleep, stack: stack)
        tree.autoenablesItems = false
        add(blackout, screen, 36)
        screen.onToggle = { [weak self] in self?.onAction?(.toggleDisplays) }
        shortcut.onSelect = { [weak self] in self?.onAction?(.changeShortcut) }
        add(NSMenuItem(title: "设置黑屏快捷键…", action: nil, keyEquivalent: ""), shortcut, 26)
        add(privacy, privacyRow, 26)
        privacyRow.onToggle = { [weak self] in self?.onAction?(.privacy($0)) }
        let guideRow = MenuChoiceRow(title: guide.title, leading: MenuLayout.primaryTextX, style: .action("book"))
        guideRow.onSelect = { [weak self] in self?.onAction?(.openGuide) }
        add(guide, guideRow, 32)
        addDivider()
        for kind in Protection.allCases {
            let group = kind == .lock ? lock : sleep
            add(group.item, group.control, 36)
            add(group.rules.condition, group.rules.conditionRow, 24)
            group.control.onToggle = { [weak self] in self?.onAction?(.setEnabled(kind, $0)) }
            group.rules.onConfiguration = { [weak self] in self?.onAction?(.configure(kind, $0)) }
            group.rules.onCustomDuration = { [weak self] in self?.onAction?(.customDuration(kind, $0)) }
            group.rules.onChooseApps = { [weak self] in self?.onAction?(.chooseApps(kind, $0)) }
        }
        addDivider()
        add(launch, login, 32)
        login.onToggle = { [weak self] _ in self?.onAction?(.toggleStartup) }
        updateRow.onSelect = { [weak self] in self?.onAction?(.checkUpdates) }
        add(updates, updateRow, 32)
        addAction("关于", "info.circle", .about)
        addDivider()
        addAction("退出", "power", .quit)
    }

    private func add(_ item: NSMenuItem, _ view: NSView, _ height: CGFloat) {
        tree.addItem(item)
        rows.append((item, view, height))
    }
    private func addAction(_ title: String, _ symbol: String, _ action: StatusMenuAction) {
        let row = MenuChoiceRow(title: title, leading: MenuLayout.primaryTextX, style: .action(symbol))
        row.onSelect = { [weak self] in self?.onAction?(action) }
        add(NSMenuItem(title: title, action: nil, keyEquivalent: ""), row, 32)
    }
    private func addDivider() {
        let line = NSBox()
        line.boxType = .separator
        add(.separator(), line, 10)
    }

    func updateModel(lock: ProtectionState, sleep: ProtectionState, blackoutReady: Bool,
                     dark: Bool, guideComplete: Bool, loginEnabled: Bool, canManageLogin: Bool, updateTitle: String = "检查更新…",
                     privacyEnabled: Bool = false, phase: BlackoutPrivacy.Phase = .idle) {
        self.lock.update(lock)
        self.sleep.update(sleep)
        self.phase = phase
        privacy.state = privacyEnabled ? .on : .off
        privacy.isEnabled = !dark && (blackoutReady || privacyEnabled)
        blackout.isEnabled = (blackoutReady || dark) && phase == .idle
        blackout.state = dark ? .on : .off
        guide.isHidden = guideComplete
        launch.state = loginEnabled ? .on : .off
        launch.isEnabled = canManageLogin
        updateDownloadTitle(updateTitle)
    }

    @MainActor func hideHelp() {
        screen.hideHelp()
        privacyRow.clearHover()
    }

    func updateDownloadTitle(_ title: String) {
        guard updates.title != title else { return }
        updates.title = title
        updateRow.update(title: title, selected: false, enabled: true)
    }

    func render(hotkey: BlackoutHotkey?) {
        login.update(enabled: launch.state == .on, editable: launch.isEnabled)
        privacyRow.update(enabled: privacy.state == .on, editable: privacy.isEnabled)
        let title: String
        switch phase {
        case .idle: title = "设置黑屏快捷键"
        case .monitoring, .sleeping: title = "请用快捷键恢复"
        case .lockPending: title = "正在请求系统锁屏…"
        case .locked: title = "等待系统解锁"
        case .lockFailed: title = "锁屏失败，请按 ⌃⌘Q 锁屏"
        case .lockUnconfirmed: title = "已解锁？请按黑屏快捷键恢复"
        }
        shortcut.update(title: title, selected: false, enabled: phase == .idle)
        screen.update(isDark: blackout.state == .on, shortcut: phase == .idle ? hotkey?.shortcut.displayName ?? "⌃⌥Q" : "",
                      recording: hotkey?.isRecording ?? false, enabled: blackout.isEnabled)
        column.updateVisibility()
    }

    func snapshot(lockRemaining: TimeInterval?, sleepRemaining: TimeInterval?) -> [[String: Any]] {
        func entries(_ menu: NSMenu) -> [[String: Any]] {
            menu.items.filter { !$0.isSeparatorItem && !$0.isHidden }.map { item in
                var row: [String: Any] = ["title": item.title, "enabled": item.isEnabled,
                    "checked": item.state == .on, "indentation": item.indentationLevel]
                if let submenu = item.submenu { row["submenu"] = entries(submenu); row["disclosure"] = true }
                if item === lock.item || item === sleep.item {
                    let group = item === lock.item ? lock : sleep
                    row["switchOn"] = item.state == .on
                    row["switchEditable"] = true
                    row["statusBadge"] = group.state?.detail(remaining: item === lock.item ? lockRemaining : sleepRemaining)
                }
                return row
            }
        }
        return entries(tree)
    }
}
