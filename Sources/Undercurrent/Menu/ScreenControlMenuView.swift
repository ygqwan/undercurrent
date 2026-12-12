import AppKit

private final class ScreenHelpPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// The entire row toggles blackout except for the help button.
final class ScreenControlMenuView: NSView, MenuHoverRow {
    weak var owningMenu: NSMenu?
    var onToggle: (() -> Void)?
    private let rowButton = NSButton(title: "关闭所有屏幕", target: nil, action: nil)
    private let titleLabel = NSTextField(labelWithString: "关闭所有屏幕")
    private let helpButton = NSButton()
    private let checkmark = NSImageView()
    private let shortcutLabel = NSTextField(labelWithString: "")
    private var shortcut = "⌃⌥Q"
    private var tracking: [NSTrackingArea] = []
    private var hovered = false
    private var helpHovered = false
    private var helpPanel: NSPanel?
    private struct RenderState: Equatable { let dark: Bool; let shortcut: String; let recording: Bool; let enabled: Bool }
    private var renderedState: RenderState?
    private var trackedHelpRect: NSRect?

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 340, height: 26))
        autoresizingMask = [.width]
        wantsLayer = true
        layer?.cornerRadius = 5
        rowButton.target = self
        rowButton.action = #selector(toggleScreens)
        rowButton.isBordered = false
        // The menu window is not key. Draw the title as a label so AppKit does
        // not dim a button's attributed title when the menu is inactive.
        rowButton.isTransparent = true
        rowButton.alignment = .left
        rowButton.setAccessibilityRole(.checkBox)
        titleLabel.font = .menuFont(ofSize: 0)
        titleLabel.setAccessibilityElement(false)
        helpButton.image = NSImage(systemSymbolName: "questionmark.circle", accessibilityDescription: "关闭和恢复屏幕的说明")
        helpButton.isBordered = false
        helpButton.imagePosition = .imageOnly
        helpButton.target = self
        helpButton.action = #selector(showHelp)
        checkmark.image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)
        checkmark.setAccessibilityElement(false)
        shortcutLabel.font = .menuFont(ofSize: 0)
        addSubview(checkmark)
        addSubview(titleLabel)
        addSubview(shortcutLabel)
        // The transparent button covers all labels. Help takes precedence over it.
        addSubview(rowButton)
        addSubview(helpButton)
        update(isDark: false, shortcut: shortcut, recording: false)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(isDark: Bool, shortcut: String, recording: Bool, enabled: Bool = true) {
        let state = RenderState(dark: isDark, shortcut: shortcut, recording: recording, enabled: enabled)
        guard renderedState != state else { return }
        renderedState = state
        rowButton.isEnabled = enabled
        checkmark.isHidden = !isDark
        rowButton.setAccessibilityValue(isDark ? 1 : 0)
        self.shortcut = shortcut
        shortcutLabel.stringValue = recording ? "" : shortcut
        helpButton.setAccessibilityHelp(helpText)
        needsLayout = true
        updateAppearance()
        if helpPanel?.isVisible == true { showHelp() }
    }

    var helpText: String {
        "• 作用：仅仅关闭显示器，不感知休眠、锁屏。\n• 使用快捷键 \(shortcut) 将关闭所有屏幕。\n• " + restoreInstruction
    }
    private var restoreInstruction: String { "必须再次使用快捷键 \(shortcut) 才能恢复屏幕显示。" }
    private var titleWidth: CGFloat {
        ("关闭所有屏幕" as NSString).size(withAttributes: [.font: NSFont.menuFont(ofSize: 0)]).width + 6
    }
    private var helpRect: NSRect { NSRect(x: MenuLayout.primaryTextX + titleWidth + 5, y: 4, width: 18, height: 18) }

    override func layout() {
        super.layout()
        checkmark.frame = NSRect(x: 17, y: 7, width: 12, height: 12)
        rowButton.frame = bounds
        titleLabel.frame = NSRect(x: MenuLayout.primaryTextX, y: 5, width: titleWidth, height: 18)
        helpButton.frame = helpRect
        let width = max(44, shortcutLabel.intrinsicContentSize.width)
        shortcutLabel.frame = NSRect(x: bounds.width - width - 15, y: 5, width: width, height: 18)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard trackedHelpRect != helpRect else { return }
        trackedHelpRect = helpRect
        for area in tracking { removeTrackingArea(area) }
        tracking = [NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil),
                    NSTrackingArea(rect: helpRect, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: ["help": true])]
        for area in tracking { addTrackingArea(area) }
    }
    override func mouseEntered(with event: NSEvent) {
        if event.trackingArea?.userInfo?["help"] as? Bool == true {
            helpHovered = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                guard let self, self.helpHovered, self.window != nil else { return }
                self.showHelp()
            }
        } else {
            claimHover()
            hovered = true
            updateAppearance()
        }
    }
    override func mouseExited(with event: NSEvent) {
        if event.trackingArea?.userInfo?["help"] as? Bool == true { helpHovered = false; hideHelp() }
        else { clearHover() }
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { clearHover() }
    }
    func clearHover() {
        hovered = false
        helpHovered = false
        hideHelp()
        updateAppearance()
    }
    private func updateAppearance() {
        let active = hovered && rowButton.isEnabled
        let foreground: NSColor = !rowButton.isEnabled ? .disabledControlTextColor : (active ? .selectedMenuItemTextColor : .labelColor)
        layer?.backgroundColor = (active ? NSColor.selectedContentBackgroundColor : .clear).cgColor
        titleLabel.textColor = foreground
        checkmark.contentTintColor = foreground
        helpButton.contentTintColor = active ? foreground : .secondaryLabelColor
        shortcutLabel.textColor = active ? foreground : .secondaryLabelColor
    }

    @objc private func toggleScreens() {
        guard rowButton.isEnabled else { return }
        hideHelp(); owningMenu?.cancelTracking(); onToggle?()
    }

    @objc private func showHelp() {
        guard let window else { return }
        let panel = helpPanel ?? ScreenHelpPanel(contentRect: NSRect(x: 0, y: 0, width: 350, height: 78),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        if helpPanel == nil {
            panel.isOpaque = false
            panel.isReleasedWhenClosed = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.ignoresMouseEvents = true
            panel.hidesOnDeactivate = false
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1)
            let effect = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 350, height: 78))
            effect.material = .popover
            effect.state = .active
            effect.wantsLayer = true
            effect.layer?.cornerRadius = 8
            effect.layer?.masksToBounds = true
            let label = NSTextField(wrappingLabelWithString: helpText)
            label.alignment = .left
            label.font = .systemFont(ofSize: 13)
            label.frame = NSRect(x: 14, y: 10, width: 322, height: 58)
            effect.addSubview(label)
            panel.contentView = effect
            helpPanel = panel
        }
        if let label = panel.contentView?.subviews.first as? NSTextField {
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .left
            paragraph.headIndent = 12
            paragraph.paragraphSpacing = 5
            let text = NSMutableAttributedString(string: helpText,
                attributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.labelColor,
                             .paragraphStyle: paragraph])
            text.addAttributes([.foregroundColor: NSColor.systemRed, .font: NSFont.systemFont(ofSize: 13, weight: .semibold)],
                               range: (helpText as NSString).range(of: "• " + restoreInstruction))
            label.attributedStringValue = text
            let textHeight = max(36, label.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: 322, height: 1000)).height ?? 36)
            label.frame = NSRect(x: 14, y: 10, width: 322, height: textHeight)
            panel.setContentSize(NSSize(width: 350, height: textHeight + 20))
        }
        let anchor = window.convertToScreen(convert(helpButton.frame, to: nil))
        let screen = window.screen?.frame ?? NSScreen.main?.frame ?? anchor.insetBy(dx: -500, dy: -500)
        let x = min(max(screen.minX + 4, anchor.midX - 175), screen.maxX - 354)
        let y = min(anchor.maxY + 6, screen.maxY - panel.frame.height - 4)
        panel.setFrameOrigin(NSPoint(x: x, y: y))
        panel.orderFrontRegardless()
    }
    func hideHelp() { helpPanel?.orderOut(nil) }
    deinit { helpPanel?.close() }
}
