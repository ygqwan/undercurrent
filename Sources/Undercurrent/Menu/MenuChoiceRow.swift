import AppKit

/// A clickable popover row with optional selection, value and disclosure.
final class MenuChoiceRow: NSView, MenuHoverRow {
    var onSelect: (() -> Void)?
    var onHover: (() -> Void)?
    var onHoverExit: (() -> Void)?
    private let title = NSTextField(labelWithString: "")
    enum Style { case choice, action(String), detail }
    private let style: Style
    private var emphasized = false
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

    init(title: String, leading: CGFloat = 20, width: CGFloat = 180, showsDisclosure: Bool = false, style: Style = .choice) {
        self.style = style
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
        switch style {
        case .choice: break
        case .action(let symbol):
            checkmark.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            checkmark.symbolConfiguration = .init(pointSize: 14, weight: .regular)
        case .detail:
            self.title.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            disclosure.image = NSImage(systemSymbolName: showsDisclosure ? "chevron.down" : "chevron.right", accessibilityDescription: nil)
            disclosure.symbolConfiguration = .init(pointSize: 9, weight: .semibold)
            disclosure.isHidden = false
        }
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
        title.frame = NSRect(x: leading, y: bounds.midY - 10, width: max(0, textEnd - leading), height: 19)
        checkmark.frame = NSRect(x: leading - 15, y: bounds.midY - 6, width: 12, height: 12)
        disclosure.frame = NSRect(x: disclosureX, y: bounds.midY - 7, width: MenuLayout.disclosureWidth, height: 14)
        switch style {
        case .choice: break
        case .action:
            checkmark.frame = NSRect(x: 12, y: bounds.midY - 11, width: 22, height: 22)
        case .detail:
            title.sizeToFit()
            let size = title.frame.size
            title.frame = NSRect(x: leading, y: floor(bounds.midY - size.height / 2),
                                 width: min(ceil(size.width), max(0, bounds.width - leading - 30)), height: size.height)
            disclosure.frame = NSRect(x: title.frame.maxX + 3, y: bounds.midY - 8, width: 11, height: 16)
        }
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
    func setDetail(_ text: String, active: Bool, help: String) {
        if emphasized != active { emphasized = active; updateColors() }
        if toolTip != help { toolTip = help }
        update(title: text, selected: false, enabled: true)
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
        if case .action = style { checkmark.isHidden = false }
        if case .choice = style { button.setAccessibilityValue(selected ? 1 : 0) }
        button.isEnabled = enabled
        updateColors()
        if firstRender || titleChanged { needsLayout = true }
    }
    private func updateColors() {
        let active = (hovered || submenuOpen) && button.isEnabled
        layer?.backgroundColor = (active ? NSColor.selectedContentBackgroundColor : .clear).cgColor
        let color: NSColor = !button.isEnabled ? .disabledControlTextColor : (active ? .selectedMenuItemTextColor : MenuPalette.text)
        title.textColor = color
        checkmark.contentTintColor = color
        if !active && button.isEnabled {
            if case .detail = style { title.textColor = emphasized ? MenuPalette.accent : MenuPalette.secondary }
            if case .action = style { checkmark.contentTintColor = MenuPalette.secondary }
            if case .choice = style { checkmark.contentTintColor = MenuPalette.accent }
        }
        disclosure.contentTintColor = title.textColor
    }
    @objc private func selectChoice() {
        hoverAction?.cancel()
        if button.isEnabled { onSelect?() }
    }
}
