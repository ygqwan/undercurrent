import AppKit

/// The whole title row activates its native switch, including the symbol.
final class WakeSwitchMenuView: NSView, MenuHoverRow {
    var onToggle: ((Bool) -> Void)?
    private let title: NSTextField
    private let icon = NSImageView()
    private let toggle = MenuToggleSwitch(frame: .zero)
    enum Style { case feature, action, detail }
    private let style: Style
    private var helpButton: MenuHelpButton?
    var renderedEnabled: Bool { toggle.state == .on }

    init(_ name: String, symbol: String? = nil, style: Style = .feature, help: String? = nil) {
        self.style = style
        let feature = style == .feature
        title = NSTextField(labelWithString: name)
        super.init(frame: NSRect(x: 0, y: 0, width: 276, height: feature ? 36 : 32))
        title.font = style == .detail ? MenuLayout.detailFont : .systemFont(ofSize: feature ? 14 : 13, weight: feature ? .medium : .regular)
        title.setAccessibilityElement(false)
        icon.image = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        icon.isHidden = symbol == nil
        icon.symbolConfiguration = .init(pointSize: feature ? 17 : 14, weight: feature ? .medium : .regular)
        icon.setAccessibilityElement(false)
        toggle.target = self
        toggle.action = #selector(changed)
        toggle.setAccessibilityLabel(name)
        toggle.setAccessibilityHelp(help)
        [title, icon, toggle].forEach(addSubview)
        if let help {
            let button = MenuHelpButton(symbol: "questionmark.circle", label: name + "说明", size: 12)
            button.contentTintColor = MenuPalette.secondary
            button.helpText = help
            addSubview(button)
            helpButton = button
        }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        update(enabled: false)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        let center = bounds.midY
        icon.frame = NSRect(x: 12, y: center - 11, width: 22, height: 22)
        toggle.frame = bounds
        let available = toggle.track.minX - MenuLayout.primaryTextX - 6
        let width = helpButton == nil ? available : min(ceil(title.intrinsicContentSize.width), max(0, available - 24))
        let height = style == .detail ? title.intrinsicContentSize.height : 20
        let y = floor(center - height / 2) - (style == .feature ? 1 : 0)
        title.frame = NSRect(x: MenuLayout.primaryTextX, y: y, width: width, height: height)
        helpButton?.frame = NSRect(x: title.frame.maxX + 3, y: center - 10, width: 20, height: 20)
    }
    override func mouseEntered(with event: NSEvent) { claimHover() }
    func clearHover() { helpButton?.hideHelp() }
    func update(enabled: Bool, editable: Bool = true) {
        toggle.state = enabled ? .on : .off
        toggle.isEnabled = editable
        title.textColor = editable ? (style == .detail ? MenuPalette.secondary : MenuPalette.text) : .disabledControlTextColor
        icon.contentTintColor = style == .feature && enabled ? MenuPalette.accent : MenuPalette.secondary
    }
    @objc private func changed() {
        icon.contentTintColor = style == .feature && renderedEnabled ? MenuPalette.accent : MenuPalette.secondary
        onToggle?(renderedEnabled)
    }
}
