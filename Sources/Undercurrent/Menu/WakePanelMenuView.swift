import AppKit
import UndercurrentCore

private final class MenuCard: NSView {
    var fill: NSColor = .controlBackgroundColor { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 9, yRadius: 9)
        fill.setFill()
        shape.fill()
        NSColor.separatorColor.setStroke()
        shape.stroke()
    }
}

/// The group's height is part of the popover layout, so turning wake off
/// collapses the inactive options without leaving blank rows.
final class WakePanelMenuView: NSView {
    override var isFlipped: Bool { true }
    let master = WakeSwitchMenuView(leading: 14)
    private let lock: MenuChoiceRow
    private let condition: MenuChoiceRow
    private let sessionCard = MenuCard()
    private let editor = MenuCard()
    private let heading = label("当前会话", small: true)
    private let stateLabel = label("", small: true)
    let scope = SessionScopeView()
    private let systemEffect = label("")
    private let lockEffect = label("")
    private let editorTitle = label("修改运行规则", small: true)
    private let summaryLock = label("")
    private let summaryCondition = label("")
    private var enabled = false
    var preferredHeight: CGFloat { enabled ? 260 : 99 }

    init(rules: WakeRuleMenus) {
        lock = rules.lockRow
        condition = rules.conditionRow
        super.init(frame: NSRect(x: 0, y: 0, width: 360, height: 99))
        [master, sessionCard, editor, summaryLock, summaryCondition].forEach(addSubview)
        [heading, stateLabel, scope, systemEffect, lockEffect].forEach(sessionCard.addSubview)
        [editorTitle, lock, condition].forEach(editor.addSubview)
        stateLabel.alignment = .right
        sessionCard.isHidden = true
        editor.isHidden = true
    }
    required init?(coder: NSCoder) { fatalError() }

    private static func label(_ text: String, small: Bool = false) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: small ? 11 : 13, weight: small ? .medium : .regular)
        label.textColor = small ? .secondaryLabelColor : .labelColor
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        return label
    }

    func update(enabled: Bool, waiting: Bool, configuration: WakeConfiguration, allowsAutoLock: Bool) {
        if self.enabled != enabled {
            self.enabled = enabled
            needsDisplay = true
            if !enabled { scope.menuOpen = false }
            sessionCard.isHidden = !enabled
            editor.isHidden = !enabled
            summaryLock.isHidden = enabled
            summaryCondition.isHidden = enabled
            needsLayout = true
        }
        master.update(enabled: enabled)
        updateSummary(summaryLock, title: "锁屏行为", value: allowsAutoLock ? "允许系统自动锁屏" : "同时防止自动锁屏")
        updateSummary(summaryCondition, title: "结束条件", value: configuration.policy.title)
        summaryCondition.toolTip = configuration.policy.title
        let style: WakeStatusStyle = waiting ? .waiting : .running
        sessionCard.fill = style.surface
        stateLabel.textColor = style.foreground
        stateLabel.stringValue = waiting ? "等待 App" : "运行中"
        updateEffect(systemEffect, text: "防止电脑自动休眠", style: style)
        updateEffect(lockEffect, text: allowsAutoLock ? "自动锁屏按系统设置" : "防止系统自动锁屏",
                     style: allowsAutoLock ? .off : style)
    }

    private func updateSummary(_ label: NSTextField, title: String, value: String) {
        let text = NSMutableAttributedString(string: title + "　　", attributes: [.foregroundColor: NSColor.secondaryLabelColor])
        text.append(NSAttributedString(string: value, attributes: [.foregroundColor: NSColor.labelColor]))
        text.addAttribute(.font, value: NSFont.systemFont(ofSize: 13), range: NSRange(location: 0, length: text.length))
        label.attributedStringValue = text
    }

    private func updateEffect(_ label: NSTextField, text: String, style: WakeStatusStyle) {
        let prefix = style == .off ? "—" : (style == .waiting ? "待启用" : "✓")
        let value = NSMutableAttributedString(string: prefix, attributes: [.foregroundColor: style.foreground,
            .font: NSFont.systemFont(ofSize: 13, weight: .medium)])
        value.append(NSAttributedString(string: "　" + text, attributes: [.foregroundColor:
            style == .off ? NSColor.secondaryLabelColor : NSColor.labelColor, .font: NSFont.systemFont(ofSize: 13)]))
        label.attributedStringValue = value
    }

    override func layout() {
        super.layout()
        let w = bounds.width
        master.frame = NSRect(x: 0, y: 4, width: w, height: 38)
        summaryLock.frame = NSRect(x: 14, y: 45, width: w - 28, height: 20)
        summaryCondition.frame = NSRect(x: 14, y: 69, width: w - 28, height: 20)
        sessionCard.frame = NSRect(x: 8, y: 43, width: w - 16, height: 105)
        let inner = sessionCard.bounds.width
        heading.frame = NSRect(x: 12, y: 10, width: 80, height: 16)
        stateLabel.frame = NSRect(x: inner - 122, y: 10, width: 110, height: 16)
        scope.frame = NSRect(x: 12, y: 31, width: inner - 24, height: 20)
        systemEffect.frame = NSRect(x: 12, y: 55, width: inner - 24, height: 19)
        lockEffect.frame = NSRect(x: 12, y: 78, width: inner - 24, height: 19)
        editor.frame = NSRect(x: 8, y: 156, width: w - 16, height: 96)
        editorTitle.frame = NSRect(x: 12, y: 9, width: inner - 24, height: 16)
        lock.frame = NSRect(x: 2, y: 30, width: inner - 4, height: 30)
        condition.frame = NSRect(x: 2, y: 61, width: inner - 4, height: 30)
    }
    var layoutIsValid: Bool {
        let visible = enabled ? [master, sessionCard, editor] as [NSView] : [master, summaryLock, summaryCondition]
        return MenuLayout.verticalRowsFit(visible, in: self)
    }
    override func draw(_ dirtyRect: NSRect) {
        let box = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10)
        NSColor.controlBackgroundColor.withAlphaComponent(enabled ? 0.48 : 1).setFill()
        box.fill()
        NSColor.separatorColor.setStroke()
        box.stroke()
    }
}

