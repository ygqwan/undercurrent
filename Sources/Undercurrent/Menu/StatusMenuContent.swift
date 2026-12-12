import AppKit
import UndercurrentCore

enum StatusMenuAction {
    case toggleDisplays, changeShortcut, openGuide, toggleStartup, checkUpdates, about, quit
    case setWake(Bool), allowAutoLock(Bool), configure(WakeConfiguration), customDuration(DurationUnit), chooseApps(MenuChoiceRow)
}

/// Owns root rows and their diagnostic menu tree. Each visible control has a
/// single parent; AppKit never lays it out as both a menu item and a popover row.
final class StatusMenuContent {
    let rules: WakeRuleMenus
    let panel: WakePanelMenuView
    let header = WakeSectionHeaderView()
    let screen = ScreenControlMenuView()
    let tree = NSMenu()
    private let guide = NSMenuItem(title: "新人引导…", action: nil, keyEquivalent: "")
    private let blackout = NSMenuItem(title: "关闭所有屏幕", action: nil, keyEquivalent: "")
    private let launch = NSMenuItem(title: "开机自启动", action: nil, keyEquivalent: "")
    private let updates = NSMenuItem(title: "检查更新…", action: nil, keyEquivalent: "")
    private let master = NSMenuItem(title: "防止电脑自动休眠", action: nil, keyEquivalent: "")
    private let wakeHeading = NSMenuItem(title: "休眠", action: nil, keyEquivalent: "")
    private var choices: [NSMenuItem: MenuChoiceRow] = [:]
    private var rows: [(NSMenuItem?, NSView, CGFloat)] = []
    private(set) lazy var column = MenuPopoverController(rows: rows)
    var onAction: ((StatusMenuAction) -> Void)?

    init(stack: MenuPopoverStack) {
        rules = WakeRuleMenus(stack: stack)
        panel = WakePanelMenuView(rules: rules)
        tree.autoenablesItems = false
        addHeading("黑屏")
        add(blackout, screen, 28)
        screen.onToggle = { [weak self] in self?.onAction?(.toggleDisplays) }
        addAction(guide, .openGuide)
        addAction(NSMenuItem(title: "设置黑屏快捷键…", action: nil, keyEquivalent: ""), .changeShortcut)
        addDivider()
        wakeHeading.isEnabled = false
        add(wakeHeading, header, 26)
        rows.append((nil, panel, panel.preferredHeight))
        for item in [master, rules.lock, rules.condition] { tree.addItem(item) }
        panel.master.onToggle = { [weak self] in self?.onAction?(.setWake($0)) }
        rules.onConfiguration = { [weak self] in self?.onAction?(.configure($0)) }
        rules.onLockChanged = { [weak self] in self?.onAction?(.allowAutoLock($0)) }
        rules.onCustomDuration = { [weak self] in self?.onAction?(.customDuration($0)) }
        rules.onChooseApps = { [weak self] in self?.onAction?(.chooseApps($0)) }
        addDivider()
        addHeading("系统")
        addAction(launch, .toggleStartup)
        addAction(updates, .checkUpdates)
        addAction(NSMenuItem(title: "关于 " + AppMetadata.name + "…", action: nil, keyEquivalent: ""), .about)
        addAction(NSMenuItem(title: "退出 undercurrent", action: nil, keyEquivalent: ""), .quit)
    }

    private func add(_ item: NSMenuItem, _ view: NSView, _ height: CGFloat) {
        tree.addItem(item)
        rows.append((item, view, height))
    }
    private func addHeading(_ title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        add(item, WakeSectionHeaderView(sectionTitle: title), 26)
    }
    private func addAction(_ item: NSMenuItem, _ action: StatusMenuAction) {
        let row = MenuChoiceRow(title: item.title, leading: MenuLayout.primaryTextX, width: 360)
        row.onSelect = { [weak self] in self?.onAction?(action) }
        choices[item] = row
        add(item, row, 27)
    }
    private func addDivider() {
        let line = NSBox()
        line.boxType = .separator
        add(.separator(), line, 8)
    }

    func updateModel(_ presentation: SessionPresentation, enabled: Bool, allowsAutoLock: Bool, blackoutReady: Bool,
                     dark: Bool, guideComplete: Bool, loginEnabled: Bool, canManageLogin: Bool, updateTitle: String = "检查更新…") {
        rules.update(presentation, enabled: enabled, allowsAutoLock: allowsAutoLock)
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
        choices[updates]?.update(title: title, selected: false, enabled: true)
    }

    func render(enabled: Bool, waiting: Bool, configuration: WakeConfiguration, allowsAutoLock: Bool, hotkey: BlackoutHotkey?) {
        panel.update(enabled: enabled, waiting: waiting, configuration: configuration, allowsAutoLock: allowsAutoLock)
        for (item, row) in choices { row.update(title: item.title, selected: item.state == .on, enabled: item.isEnabled) }
        if let hotkey {
            screen.update(isDark: blackout.state == .on, shortcut: hotkey.shortcut.displayName,
                          recording: hotkey.isRecording, enabled: blackout.isEnabled)
        }
        column.updateVisibility()
    }

    func snapshot(enabled: Bool, allowsAutoLock: Bool, badge: String) -> [[String: Any]] {
        func entries(_ menu: NSMenu) -> [[String: Any]] {
            menu.items.filter { !$0.isSeparatorItem && !$0.isHidden }.map { item in
                var row: [String: Any] = ["title": item.title, "enabled": item.isEnabled,
                    "checked": item.state == .on, "indentation": item.indentationLevel]
                if let submenu = item.submenu { row["submenu"] = entries(submenu); row["disclosure"] = true }
                if item === wakeHeading { row["statusBadge"] = badge }
                if item === master { row["switchOn"] = enabled; row["switchEditable"] = true }
                if item === rules.lock { row["allowsAutoLock"] = allowsAutoLock }
                return row
            }
        }
        return entries(tree)
    }
}

