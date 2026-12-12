import AppKit

/// The whole title row activates its native switch, including the symbol.
final class WakeSwitchMenuView: NSView, MenuHoverRow {
    var onToggle: ((Bool) -> Void)?
    private let title: NSTextField
    private let icon = NSImageView()
    private let toggle = MenuToggleSwitch(frame: .zero)
    private let feature: Bool
    var renderedEnabled: Bool { toggle.state == .on }

    init(_ name: String, symbol: String, feature: Bool = true) {
        self.feature = feature
        title = NSTextField(labelWithString: name)
        super.init(frame: NSRect(x: 0, y: 0, width: 276, height: feature ? 36 : 32))
        title.font = .systemFont(ofSize: feature ? 14 : 13, weight: feature ? .medium : .regular)
        title.setAccessibilityElement(false)
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        icon.symbolConfiguration = .init(pointSize: feature ? 17 : 14, weight: feature ? .medium : .regular)
        icon.setAccessibilityElement(false)
        toggle.target = self
        toggle.action = #selector(changed)
        toggle.setAccessibilityLabel(name)
        [title, icon, toggle].forEach(addSubview)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        update(enabled: false)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        let center = bounds.midY
        icon.frame = NSRect(x: 12, y: center - 11, width: 22, height: 22)
        toggle.frame = bounds
        title.frame = NSRect(x: MenuLayout.primaryTextX, y: center - (feature ? 11 : 10),
                             width: toggle.track.minX - MenuLayout.primaryTextX - 6, height: 20)
    }
    override func mouseEntered(with event: NSEvent) { claimHover() }
    func clearHover() {}
    func update(enabled: Bool, editable: Bool = true) {
        toggle.state = enabled ? .on : .off
        toggle.isEnabled = editable
        title.textColor = editable ? MenuPalette.text : .disabledControlTextColor
        icon.contentTintColor = feature && enabled ? MenuPalette.accent : MenuPalette.secondary
    }
    @objc private func changed() {
        icon.contentTintColor = feature && renderedEnabled ? MenuPalette.accent : MenuPalette.secondary
        onToggle?(renderedEnabled)
    }
}
