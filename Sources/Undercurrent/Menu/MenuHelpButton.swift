import AppKit

private final class MenuHelpPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// An independent hit target above a menu row's full-width button.
final class MenuHelpButton: NSButton {
    private var helpPanel: NSPanel?
    private var pending: DispatchWorkItem?
    var helpText = "" {
        didSet {
            setAccessibilityHelp(helpText)
            if helpPanel?.isVisible == true { showHelp() }
        }
    }

    init(symbol: String, label: String, size: CGFloat, weight: NSFont.Weight = .medium) {
        super.init(frame: .zero)
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        symbolConfiguration = .init(pointSize: size, weight: weight)
        setAccessibilityLabel(label)
        isBordered = false
        imagePosition = .imageOnly
        target = self
        action = #selector(showHelp)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }
    required init?(coder: NSCoder) { fatalError() }

    override func mouseEntered(with event: NSEvent) {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.showHelp() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
    }

    override func mouseExited(with event: NSEvent) { hideHelp() }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { hideHelp() }
    }

    @objc private func showHelp() {
        guard !helpText.isEmpty, let window, window.isVisible else { return }
        let panel = helpPanel ?? MenuHelpPanel(contentRect: NSRect(x: 0, y: 0, width: 350, height: 78),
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
                               range: (helpText as NSString).paragraphRange(for: NSRange(location: (helpText as NSString).length - 1, length: 1)))
            label.attributedStringValue = text
            let textHeight = max(36, label.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: 322, height: 1000)).height ?? 36)
            label.frame = NSRect(x: 14, y: 10, width: 322, height: textHeight)
            panel.setContentSize(NSSize(width: 350, height: textHeight + 20))
        }
        let anchor = window.convertToScreen(convert(bounds, to: nil))
        let screen = window.screen?.frame ?? NSScreen.main?.frame ?? anchor.insetBy(dx: -500, dy: -500)
        let x = min(max(screen.minX + 4, anchor.midX - 175), screen.maxX - 354)
        let y = anchor.maxY + 6 + panel.frame.height <= screen.maxY - 4
            ? anchor.maxY + 6 : anchor.minY - panel.frame.height - 6
        panel.setFrameOrigin(NSPoint(x: x, y: y))
        panel.orderFrontRegardless()
    }
    func hideHelp() {
        pending?.cancel()
        pending = nil
        helpPanel?.orderOut(nil)
    }
    deinit { helpPanel?.close() }
}
