import AppKit

/// The entire row toggles blackout except for the help button.
final class ScreenControlMenuView: NSView, MenuHoverRow {
    weak var owningMenu: NSMenu?
    var onToggle: (() -> Void)?
    private let rowButton = NSButton(title: "关闭所有屏幕", target: nil, action: nil)
    private let titleLabel = NSTextField(labelWithString: "关闭所有屏幕")
    private let helpButton = MenuHelpButton(symbol: "display", label: "关闭和恢复屏幕的说明", size: 13, weight: .regular)
    private let shortcutLabel = NSTextField(labelWithString: "")
    private var shortcut = "⌃⌥Q"
    private var hovered = false
    private struct RenderState: Equatable { let dark: Bool; let shortcut: String; let recording: Bool; let enabled: Bool }
    private var renderedState: RenderState?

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
        titleLabel.font = .systemFont(ofSize: 14, weight: .medium)
        titleLabel.setAccessibilityElement(false)
        shortcutLabel.alignment = .right
        addSubview(titleLabel)
        addSubview(shortcutLabel)
        // The transparent button covers all labels. Help takes precedence over it.
        addSubview(rowButton)
        addSubview(helpButton)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        update(isDark: false, shortcut: shortcut, recording: false)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(isDark: Bool, shortcut: String, recording: Bool, enabled: Bool = true) {
        let state = RenderState(dark: isDark, shortcut: shortcut, recording: recording, enabled: enabled)
        guard renderedState != state else { return }
        renderedState = state
        rowButton.isEnabled = enabled
        titleLabel.stringValue = isDark ? "恢复所有屏幕" : "关闭所有屏幕"
        rowButton.setAccessibilityValue(isDark ? 1 : 0)
        self.shortcut = shortcut
        shortcutLabel.stringValue = recording ? "" : shortcut
        helpButton.helpText = helpText
        needsLayout = true
        updateAppearance()
    }

    var helpText: String {
        if shortcut.isEmpty { return "• 检测到非快捷键亮屏时，会尝试锁屏。\n• " + restoreInstruction }
        return "• 作用：仅仅关闭显示器，不感知休眠、锁屏。\n• 使用快捷键 \(shortcut) 将关闭所有屏幕。\n• " + restoreInstruction
    }
    private var restoreInstruction: String { shortcut.isEmpty ? "确认桌面安全后，使用自定义快捷键恢复。" : "必须再次使用快捷键 \(shortcut) 才能恢复屏幕显示。" }
    private var helpRect: NSRect { NSRect(x: 14, y: bounds.midY - 9, width: 18, height: 18) }

    override func layout() {
        super.layout()
        rowButton.frame = bounds
        helpButton.frame = helpRect
        let width = min(94, max(44, ceil(shortcutLabel.intrinsicContentSize.width)))
        titleLabel.frame = NSRect(x: MenuLayout.primaryTextX, y: bounds.midY - 11,
                                  width: bounds.width - MenuLayout.primaryTextX - width - 20, height: 20)
        shortcutLabel.frame = NSRect(x: bounds.width - width - MenuLayout.wakeControlTrailingInset, y: bounds.midY - 9, width: width, height: 18)
    }

    override func mouseEntered(with event: NSEvent) {
        claimHover()
        hovered = true
        updateAppearance()
    }
    override func mouseExited(with event: NSEvent) { clearHover() }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { clearHover() }
    }
    func clearHover() {
        hovered = false
        hideHelp()
        updateAppearance()
    }
    private func updateAppearance() {
        let active = hovered && rowButton.isEnabled
        let foreground: NSColor = !rowButton.isEnabled ? .disabledControlTextColor : (active ? .selectedMenuItemTextColor : MenuPalette.text)
        layer?.backgroundColor = (active ? NSColor.selectedContentBackgroundColor : .clear).cgColor
        titleLabel.textColor = foreground
        helpButton.contentTintColor = active ? foreground : MenuPalette.accent
        shortcutLabel.textColor = active ? foreground : MenuPalette.secondary
    }

    @objc private func toggleScreens() {
        guard rowButton.isEnabled else { return }
        hideHelp(); owningMenu?.cancelTracking(); onToggle?()
    }

    func hideHelp() { helpButton.hideHelp() }
}
