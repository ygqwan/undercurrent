import AppKit

/// A clickable popover row with optional selection, value and disclosure.
final class MenuChoiceRow: NSView, MenuHoverRow {
    var onSelect: (() -> Void)?
    var onHover: (() -> Void)?
    var onHoverExit: (() -> Void)?
    private let title = NSTextField(labelWithString: "")
    private let valueLabel = NSTextField(labelWithString: "")
    private let checkmark = NSImageView()
    private let disclosure = NSImageView()
    private let button = NSButton(title: "", target: nil, action: nil)
    private let leading: CGFloat
    private var hoverAction: DispatchWorkItem?
    var submenuOpen = false { didSet { updateColors() } }
    private var hovered = false
    private var tracking: NSTrackingArea?
    let showsDisclosure: Bool
    private var selected = false
    private var hasRendered = false

    init(title: String, leading: CGFloat = 20, width: CGFloat = 180, showsDisclosure: Bool = false) {
        self.leading = leading
        self.showsDisclosure = showsDisclosure
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 26))
        autoresizingMask = [.width]
        wantsLayer = true
        layer?.cornerRadius = 5
        self.title.stringValue = title
        self.title.font = .menuFont(ofSize: 0)
        self.title.lineBreakMode = .byTruncatingTail
        self.title.maximumNumberOfLines = 1
        checkmark.image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)
        checkmark.setAccessibilityElement(false)
        disclosure.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)
        disclosure.symbolConfiguration = .init(pointSize: 11, weight: .semibold)
        disclosure.isHidden = !showsDisclosure
        disclosure.setAccessibilityElement(false)
        button.isTransparent = true
        button.title = title
        button.target = self
        button.action = #selector(selectChoice)
        button.setAccessibilityLabel(title)
        valueLabel.font = .menuFont(ofSize: 12)
        valueLabel.alignment = .right
        valueLabel.lineBreakMode = .byTruncatingTail
        valueLabel.maximumNumberOfLines = 1
        addSubview(valueLabel)
        addSubview(self.title)
        addSubview(checkmark)
        addSubview(disclosure)
        addSubview(button)
        update(selected: false, enabled: true)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layout() {
        super.layout()
        let disclosureX = bounds.width - MenuLayout.disclosureTrailingInset - MenuLayout.disclosureWidth
        let textEnd = showsDisclosure ? disclosureX - MenuLayout.disclosureTextGap : bounds.width - 12
        let valueWidth = valueLabel.stringValue.isEmpty ? 0 : min(bounds.width * 0.51, ceil(valueLabel.intrinsicContentSize.width) + 4)
        valueLabel.frame = NSRect(x: textEnd - valueWidth, y: 5, width: valueWidth, height: 18)
        title.frame = NSRect(x: leading, y: 5, width: max(0, textEnd - leading - valueWidth - (valueWidth > 0 ? 6 : 0)), height: 18)
        checkmark.frame = NSRect(x: leading - 15, y: 7, width: 12, height: 12)
        disclosure.frame = NSRect(x: disclosureX, y: 6, width: MenuLayout.disclosureWidth, height: 14)
        button.frame = bounds
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard tracking == nil else { return }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }
    override func mouseEntered(with event: NSEvent) {
        claimHover()
        hovered = true
        updateColors()
        if button.isEnabled, onHover != nil {
            hoverAction?.cancel()
            let action = DispatchWorkItem { [weak self] in
                guard let self, self.hovered, self.window?.isVisible == true, self.button.isEnabled else { return }
                self.onHover?()
            }
            hoverAction = action
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: action)
        }
    }
    override func mouseExited(with event: NSEvent) {
        guard hovered else { return }
        clearHover()
        onHoverExit?()
    }
    func clearHover() {
        guard hovered else { return }
        hoverAction?.cancel()
        hovered = false
        updateColors()
    }
    func setValue(_ text: String) {
        guard valueLabel.stringValue != text else { return }
        valueLabel.stringValue = text
        valueLabel.toolTip = text
        button.setAccessibilityValue(text)
        needsLayout = true
    }
    func update(title: String? = nil, selected: Bool, enabled: Bool) {
        let titleChanged = title.map { $0 != self.title.stringValue } ?? false
        guard !hasRendered || titleChanged || self.selected != selected || button.isEnabled != enabled else { return }
        let firstRender = !hasRendered
        hasRendered = true
        if let title, titleChanged {
            self.title.stringValue = title
            button.title = title
            button.setAccessibilityLabel(title)
        }
        self.selected = selected
        checkmark.isHidden = !selected
        if valueLabel.stringValue.isEmpty { button.setAccessibilityValue(selected ? 1 : 0) }
        button.isEnabled = enabled
        updateColors()
        if firstRender || titleChanged { needsLayout = true }
    }
    private func updateColors() {
        let active = (hovered || submenuOpen) && button.isEnabled
        layer?.backgroundColor = (active ? NSColor.selectedContentBackgroundColor : .clear).cgColor
        let color: NSColor = !button.isEnabled ? .disabledControlTextColor : (active ? .selectedMenuItemTextColor : .labelColor)
        title.textColor = color
        valueLabel.textColor = button.isEnabled ? color : .disabledControlTextColor
        checkmark.contentTintColor = color
        disclosure.contentTintColor = color
    }
    @objc private func selectChoice() {
        hoverAction?.cancel()
        if button.isEnabled { onSelect?() }
    }
}
