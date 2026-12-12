import AppKit
import UndercurrentCore

// Keep NSButton's keyboard, tracking and accessibility behavior, but don't
// let an inactive popover make enabled controls look disabled.
private final class PickerCheckbox: NSButton {
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let box = NSBezierPath(roundedRect: bounds.insetBy(dx: 1.5, dy: 1.5), xRadius: 4, yRadius: 4)
        if state == .on {
            (isHighlighted ? WakeStatusStyle.running.foreground : NSColor.systemBlue).setFill()
            box.fill()
            let tick = NSBezierPath()
            tick.move(to: NSPoint(x: 5, y: 9))
            tick.line(to: NSPoint(x: 8, y: 12))
            tick.line(to: NSPoint(x: 13, y: 6))
            tick.lineWidth = 1.9
            tick.lineJoinStyle = .round
            tick.lineCapStyle = .round
            NSColor.white.setStroke()
            tick.stroke()
        } else {
            (isHighlighted ? WakeStatusStyle.running.surface : NSColor.controlBackgroundColor).setFill()
            box.fill()
            NSColor.labelColor.withAlphaComponent(0.32).setStroke()
            box.stroke()
        }
    }
}

private final class PickerApplyButton: NSButton {
    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 7, dy: 4)
        let fill: NSColor = isEnabled ? .systemBlue : .quaternaryLabelColor
        (isHighlighted ? fill.shadow(withLevel: 0.18) ?? fill : fill).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).fill()
        let label = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: isEnabled ? NSColor.white : NSColor.disabledControlTextColor
        ])
        let size = label.size()
        label.draw(at: NSPoint(x: round(rect.midX - size.width / 2), y: round(rect.midY - size.height / 2)))
    }
}

private final class AppRow: NSTableCellView {
    let check = PickerCheckbox(frame: .zero)
    let icon = NSImageView()
    let name = NSTextField(labelWithString: "")
    let status = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        check.setButtonType(.switch)
        check.title = ""
        check.setAccessibilityRole(.checkBox)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect],
                                       owner: self, userInfo: nil))
        name.font = .systemFont(ofSize: 13, weight: .medium)
        name.lineBreakMode = .byTruncatingTail
        name.maximumNumberOfLines = 1
        status.font = .systemFont(ofSize: 11, weight: .medium)
        status.alignment = .right
        icon.imageScaling = .scaleProportionallyUpOrDown
        [check, icon, name, status].forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func mouseEntered(with event: NSEvent) { needsDisplay = true }
    override func mouseExited(with event: NSEvent) { needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let window, visibleRect.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)) else { return }
        WakeStatusStyle.running.surface.setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 3, dy: 1), xRadius: 7, yRadius: 7).fill()
    }

    override func layout() {
        super.layout()
        let y = bounds.midY
        check.frame = NSRect(x: 9, y: y - 9, width: 18, height: 18)
        icon.frame = NSRect(x: 34, y: y - 13, width: 26, height: 26)
        name.frame = NSRect(x: 67, y: y - 9, width: max(0, bounds.width - 145), height: 18)
        status.frame = NSRect(x: bounds.width - 75, y: y - 8, width: 64, height: 16)
    }
}

/// A draft lives only as long as its picker. Searching never enumerates the disk or running processes.
final class AppPickerView: NSView, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    static let selectionKey = "selectedApplications"
    override var isFlipped: Bool { true }
    private let catalog = ApplicationCatalog()
    private var candidates: [ApplicationCandidate] = []
    private var urls: [String: URL] = [:]
    private var visible: [ApplicationCandidate] = []
    private var selection: ApplicationSelection
    private let title = NSTextField(labelWithString: "选择 App")
    private let summary = NSTextField(labelWithString: "")
    private let badge = NSBox()
    let search = NSSearchField()
    private let filters = NSSegmentedControl(labels: ["正在运行", "全部 App", "只看已选"], trackingMode: .selectOne, target: nil, action: nil)
    private let table = NSTableView()
    private let scroll = NSScrollView()
    private let empty = NSTextField(labelWithString: "没有匹配的 App")
    private let rule = NSTextField(labelWithString: "任一所选 App 运行时生效")
    private let cancelButton = NSButton(title: "取消", target: nil, action: nil)
    private let saveButton = PickerApplyButton(frame: .zero)
    private let apply: ([ApplicationTarget]) -> Void
    private let cancel: () -> Void

    init(targets: [ApplicationTarget], selectionKey: String = AppPickerView.selectionKey, apply: @escaping ([ApplicationTarget]) -> Void, cancel: @escaping () -> Void) {
        var initial = targets
        if initial.isEmpty, let data = UserDefaults.standard.data(forKey: selectionKey),
           let saved = try? JSONDecoder().decode([ApplicationTarget].self, from: data) { initial = saved }
        selection = ApplicationSelection(targets: initial)
        self.apply = apply
        self.cancel = cancel
        super.init(frame: NSRect(x: 0, y: 0, width: 354, height: 404))
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        summary.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        summary.alignment = .center
        badge.boxType = .custom
        badge.borderWidth = 0
        badge.cornerRadius = 10
        search.placeholderString = "搜索 App"
        search.delegate = self
        filters.target = self
        filters.action = #selector(filterChanged)
        filters.selectedSegment = 1
        filters.segmentDistribution = .fillEqually
        let column = NSTableColumn(identifier: .init("application"))
        column.width = 320
        table.addTableColumn(column)
        table.headerView = nil
        table.style = .plain
        table.intercellSpacing = .zero
        table.rowHeight = 40
        table.delegate = self
        table.dataSource = self
        table.selectionHighlightStyle = .none
        table.target = self
        table.action = #selector(rowClicked)
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.wantsLayer = true
        scroll.layer?.cornerRadius = 9
        scroll.layer?.masksToBounds = true
        empty.alignment = .center
        empty.textColor = .secondaryLabelColor
        rule.font = .systemFont(ofSize: 11)
        rule.textColor = .secondaryLabelColor
        cancelButton.target = self
        cancelButton.action = #selector(cancelSelection)
        cancelButton.keyEquivalent = "\u{1b}"
        saveButton.title = "应用"
        saveButton.target = self
        saveButton.action = #selector(save)
        saveButton.keyEquivalent = "\r"
        [title, badge, summary, search, filters, scroll, empty, rule, cancelButton, saveButton].forEach(addSubview)
        for event in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(applicationsChanged), name: event, object: nil)
        }
        catalog.load { [weak self] entries in self?.reload(entries) }
    }
    required init?(coder: NSCoder) { fatalError() }
    deinit { NSWorkspace.shared.notificationCenter.removeObserver(self) }

    override func layout() {
        super.layout()
        let w = bounds.width, h = bounds.height
        title.frame = NSRect(x: 9, y: 8, width: 100, height: 21)
        badge.frame = NSRect(x: w - 165, y: 7, width: 156, height: 21)
        summary.frame = badge.frame.insetBy(dx: 3, dy: 2)
        search.frame = NSRect(x: 9, y: 39, width: w - 18, height: 24)
        filters.frame = NSRect(x: 7, y: 72, width: w - 14, height: 25)
        scroll.frame = NSRect(x: 8, y: 106, width: w - 16, height: h - 154)
        empty.frame = NSRect(x: 10, y: scroll.frame.midY - 10, width: w - 20, height: 20)
        rule.frame = NSRect(x: 8, y: h - 30, width: w - 150, height: 18)
        cancelButton.frame = NSRect(x: w - 136, y: h - 36, width: 67, height: 30)
        saveButton.frame = NSRect(x: w - 70, y: h - 36, width: 67, height: 30)
    }

    @objc private func applicationsChanged() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window?.isVisible == true else { return }
            self.reload(self.catalog.merged())
        }
    }

    private func reload(_ entries: [InstalledApplication]) {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap { $0.isTerminated ? nil : $0.bundleIdentifier })
        var targets = Dictionary(uniqueKeysWithValues: selection.targets.map { ($0.bundleID, $0) })
        urls.removeAll(keepingCapacity: true)
        for entry in entries {
            targets[entry.target.bundleID] = entry.target
            urls[entry.target.bundleID] = entry.url
        }
        candidates = targets.values.map { ApplicationCandidate(target: $0, isRunning: running.contains($0.bundleID)) }
        refresh()
    }

    private func refresh() {
        visible = selection.filtered(candidates, query: search.stringValue,
                                     filter: ApplicationSelection.Filter(rawValue: filters.selectedSegment) ?? .all)
        let count = selection.count
        let running = candidates.filter { $0.isRunning && selection.contains($0.target.bundleID) }.count
        let style: WakeStatusStyle = count == 0 ? .off : (running == 0 ? .waiting : .running)
        summary.stringValue = "已选 \(count) 个 · \(running) 个运行中"
        summary.textColor = style.foreground
        badge.fillColor = style.surface
        filters.setLabel("只看已选 (\(count))", forSegment: 2)
        empty.isHidden = !visible.isEmpty
        saveButton.isEnabled = count > 0
        table.reloadData()
    }

    func controlTextDidChange(_ obj: Notification) { filterChanged() }
    @objc private func filterChanged() { refresh(); table.scroll(.zero) }
    func numberOfRows(in tableView: NSTableView) -> Int { visible.count }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard visible.indices.contains(row) else { return nil }
        let app = visible[row], id = app.target.bundleID
        let reuse = NSUserInterfaceItemIdentifier("appRow")
        let cell = tableView.makeView(withIdentifier: reuse, owner: self) as? AppRow ?? AppRow(frame: .zero)
        cell.identifier = reuse
        cell.check.identifier = .init(id)
        cell.check.target = self
        cell.check.action = #selector(toggleSelection)
        cell.check.setAccessibilityLabel("选择 " + app.target.name)
        cell.check.state = selection.contains(id) ? .on : .off
        cell.icon.image = urls[id].map { NSWorkspace.shared.icon(forFile: $0.path) }
            ?? NSImage(systemSymbolName: "app", accessibilityDescription: nil)
        cell.name.stringValue = app.target.name
        cell.toolTip = id
        cell.status.stringValue = app.isRunning ? "●  运行中" : "未运行"
        cell.status.textColor = app.isRunning ? WakeStatusStyle.running.foreground : .secondaryLabelColor
        return cell
    }
    @objc private func rowClicked() {
        guard NSApp.currentEvent?.type == .leftMouseUp || NSApp.currentEvent?.type == .leftMouseDown else { return }
        let row = table.clickedRow
        guard visible.indices.contains(row) else { return }
        selection.toggle(visible[row].target)
        refresh()
    }
    @objc private func toggleSelection(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue, let candidate = visible.first(where: { $0.target.bundleID == id }) else { return }
        selection.toggle(candidate.target)
        refresh()
    }
    @objc private func save() {
        guard saveButton.isEnabled else { return }
        apply(selection.targets)
    }
    @objc private func cancelSelection() { cancel() }
}
