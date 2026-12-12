import AppKit
import UndercurrentCore

/// A menu item and its AppKit row share the same selection and action. NSMenu
/// holds the option tree; nonblocking popovers present it at each depth.
final class WakeRuleMenus {
    let condition = NSMenuItem(title: "结束条件", action: nil, keyEquivalent: "")
    private let stack: MenuPopoverStack
    private let indefinite = NSMenuItem(title: "无限期", action: nil, keyEquivalent: "")
    private let apps = NSMenuItem(title: "当 App 正在运行时…", action: nil, keyEquivalent: "")
    private var branches: [DurationUnit: NSMenuItem] = [:]
    private var presets: [(NSMenuItem, DurationChoice)] = []
    private var custom: [DurationUnit: NSMenuItem] = [:]
    private var rows: [NSMenuItem: MenuChoiceRow] = [:]
    private var actions: [NSMenuItem: () -> Void] = [:]
    private var panels: [NSMenuItem: MenuPopoverController] = [:]
    var onConfiguration: ((WakeConfiguration) -> Void)?
    var onCustomDuration: ((DurationUnit) -> Void)?
    var onChooseApps: ((MenuChoiceRow) -> Void)?

    init(stack: MenuPopoverStack) {
        self.stack = stack
        let minutes = makeDurationBranch(.minutes, values: [1, 5, 10, 15, 20, 30, 45, 60])
        let hours = makeDurationBranch(.hours, values: [1, 2, 3, 4, 5, 8, 12, 24])
        group(condition, items: [indefinite, minutes, hours, apps])
        bind(indefinite) { [weak self] in self?.onConfiguration?(.init(policy: .indefinite)) }
        let row = MenuChoiceRow(title: apps.title, showsDisclosure: true)
        row.onSelect = { [weak self, weak row] in
            guard let self, let row, self.apps.isEnabled else { return }
            self.onChooseApps?(row)
        }
        row.onHover = row.onSelect
        row.onHoverExit = { [weak stack] in stack?.schedulePointerCheck() }
        rows[apps] = row
    }

    var appsRow: MenuChoiceRow { rows[apps]! }
    var conditionRow: MenuChoiceRow { rows[condition]! }

    private func makeDurationBranch(_ unit: DurationUnit, values: [Int]) -> NSMenuItem {
        let parent = NSMenuItem(title: unit.title, action: nil, keyEquivalent: "")
        var children = values.map { value -> NSMenuItem in
            let choice = DurationChoice(value: Double(value), unit: unit)
            let item = NSMenuItem(title: choice.label, action: nil, keyEquivalent: "")
            bind(item) { [weak self] in self?.onConfiguration?(.init(policy: .duration(seconds: choice.seconds, label: choice.label), durationChoice: choice)) }
            presets.append((item, choice))
            return item
        }
        let other = NSMenuItem(title: "自定义" + unit.title + "…", action: nil, keyEquivalent: "")
        bind(other) { [weak self] in self?.onCustomDuration?(unit) }
        custom[unit] = other
        children.append(.separator())
        children.append(other)
        group(parent, items: children)
        branches[unit] = parent
        return parent
    }

    private func bind(_ item: NSMenuItem, action: @escaping () -> Void) {
        actions[item] = { [weak stack] in stack?.close(from: 1); action() }
    }

    private func group(_ parent: NSMenuItem, items: [NSMenuItem]) {
        let menu = NSMenu(title: parent.title)
        menu.autoenablesItems = false
        items.forEach(menu.addItem)
        parent.submenu = menu
        let root = parent === condition
        let row = MenuChoiceRow(title: parent.title, leading: root ? MenuLayout.primaryTextX : 20,
                                showsDisclosure: true, style: root ? .detail : .choice)
        rows[parent] = row
        row.onSelect = { [weak self, weak row] in
            guard let self, let row, parent.isEnabled else { return }
            self.stack.showChild(from: row) { self.panel(for: parent) }
        }
        row.onHover = row.onSelect
        row.onHoverExit = { [weak stack] in stack?.schedulePointerCheck() }
    }

    private func panel(for parent: NSMenuItem) -> MenuPopoverController {
        if let panel = panels[parent] { return panel }
        let children: [(NSMenuItem?, NSView, CGFloat)] = (parent.submenu?.items ?? []).compactMap { item in
            if item.isSeparatorItem {
                let line = NSBox()
                line.boxType = .separator
                return (nil, line, 6)
            }
            if let action = actions[item] {
                let row = MenuChoiceRow(title: item.title)
                row.onSelect = action
                row.update(selected: item.state == .on, enabled: true)
                rows[item] = row
            }
            guard let row = rows[item] else { return nil }
            return (item, row, 28)
        }
        let panel = MenuPopoverController(rows: children, width: 210)
        panels[parent] = panel
        return panel
    }

    func update(_ presentation: SessionPresentation) {
        guard let config = presentation.configuration else { return }
        indefinite.state = presentation.branch == .indefinite ? .on : .off
        apps.state = presentation.branch == .applications ? .on : .off
        apps.title = presentation.applicationTitle
        for (unit, item) in branches {
            let selected = (unit == .minutes && presentation.branch == .minutes) || (unit == .hours && presentation.branch == .hours)
            item.state = selected ? .on : .off
            item.title = selected ? unit.title + " · " + config.policy.title : unit.title
        }
        for (item, choice) in presets { item.state = presentation.selects(choice) ? .on : .off }
        for (unit, item) in custom {
            let choice = config.durationChoice
            let selected = choice?.isCustom == true && choice?.unit == unit
            item.state = selected ? .on : .off
            item.title = "自定义" + unit.title + "…" + (selected ? "（" + config.policy.title + "）" : "")
        }
        for (item, row) in rows where item !== condition {
            row.update(title: item.title, selected: item.state == .on, enabled: true)
        }
    }
}

