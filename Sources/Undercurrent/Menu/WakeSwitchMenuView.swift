import AppKit

final class WakeSwitchMenuView: NSView {
    var onToggle: ((Bool) -> Void)?
    private let title = NSTextField(labelWithString: "")
    private let leading: CGFloat
    private let toggle = MenuToggleSwitch(frame: NSRect(x: 0, y: 0, width: 38, height: 22))
    var renderedEnabled: Bool { toggle.state == .on }
    var renderedEditable: Bool { toggle.isEnabled }

    init(title: String = "防止电脑自动休眠", leading: CGFloat = MenuLayout.primaryTextX,
         emphasizesTitle: Bool = true, accessibilityLabel: String = "防止电脑自动休眠总开关",
         help: String = "开启后按保持方式执行；关闭后结束防休眠。") {
        self.leading = leading
        super.init(frame: NSRect(x: 0, y: 0, width: 360, height: 34))
        autoresizingMask = [.width]
        self.title.stringValue = title
        self.title.font = .systemFont(ofSize: NSFont.menuFont(ofSize: 0).pointSize, weight: emphasizesTitle ? .medium : .regular)
        toggle.target = self
        toggle.action = #selector(changed)
        toggle.setAccessibilityLabel(accessibilityLabel)
        toggle.setAccessibilityHelp(help)
        addSubview(self.title)
        addSubview(toggle)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layout() {
        super.layout()
        title.frame = NSRect(x: leading, y: 7, width: max(0, bounds.width - leading - 76), height: 20)
        toggle.frame = NSRect(x: bounds.width - 52, y: 6, width: 38, height: 22)
    }
    func update(enabled: Bool, editable: Bool = true) {
        guard toggle.state != (enabled ? .on : .off) || toggle.isEnabled != editable else { return }
        toggle.state = enabled ? .on : .off
        toggle.isEnabled = editable
        title.textColor = editable ? .labelColor : .disabledControlTextColor
    }
    @objc private func changed() { onToggle?(toggle.state == .on) }
}
