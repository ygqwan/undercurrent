import AppKit
import UndercurrentCore

enum Protection: CaseIterable { case lock, sleep }

enum StatusMenuAction {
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
    private let guide = NSMenuItem(title: "新人引导…", action: nil, keyEquivalent: "")
    private let blackout = NSMenuItem(title: "关闭所有屏幕", action: nil, keyEquivalent: "")
    private let launch = NSMenuItem(title: "开机自启动", action: nil, keyEquivalent: "")
    private let login = WakeSwitchMenuView("开机自启动", symbol: "arrow.up.forward.app", feature: false)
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
        let shortcut = MenuChoiceRow(title: "设置黑屏快捷键", leading: MenuLayout.primaryTextX, style: .detail)
        shortcut.onSelect = { [weak self] in self?.onAction?(.changeShortcut) }
        add(NSMenuItem(title: "设置黑屏快捷键…", action: nil, keyEquivalent: ""), shortcut, 24)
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
        addAction("关于 " + AppMetadata.name + "…", "info.circle", .about)
        addDivider()
        addAction("退出 undercurrent", "power", .quit)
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
                     dark: Bool, guideComplete: Bool, loginEnabled: Bool, canManageLogin: Bool, updateTitle: String = "检查更新…") {
        self.lock.update(lock)
        self.sleep.update(sleep)
        blackout.isEnabled = blackoutReady || dark
        blackout.state = dark ? .on : .off
        guide.isHidden = guideComplete
        launch.state = loginEnabled ? .on : .off
        launch.isEnabled = canManageLogin
        updateDownloadTitle(updateTitle)
    }

    func updateDownloadTitle(_ title: String) {
        guard updates.title != title else { return }
        updates.title = title
        updateRow.update(title: title, selected: false, enabled: true)
    }

    func render(hotkey: BlackoutHotkey?) {
        login.update(enabled: launch.state == .on, editable: launch.isEnabled)
        screen.update(isDark: blackout.state == .on, shortcut: hotkey?.shortcut.displayName ?? "⌃⌥Q",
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
