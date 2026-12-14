import AppKit

/// The recorder is the entire content of a fixed-size modal panel.
final class ShortcutRecorder: NSView {
    private let current: Shortcut
    private(set) var candidate: Shortcut?
    private let caption = NSTextField(labelWithString: "当前快捷键")
    let hint = NSTextField(labelWithString: "按下新的组合键，至少包含 ⌘、⌃、⌥ 中的一个。")
    let save = NSButton(title: "保存", target: nil, action: nil)

    init(current: Shortcut, icon: NSImage? = AppMetadata.appIcon) {
        self.current = current
        super.init(frame: NSRect(x: 0, y: 0, width: 464, height: 372))
        let logo = NSImageView(frame: NSRect(x: 19, y: 307, width: 48, height: 48))
        logo.image = icon
        logo.imageScaling = .scaleProportionallyUpOrDown
        logo.setAccessibilityElement(false)
        addSubview(logo)
        addLabel("设置黑屏快捷键", x: 73, center: 331, font: .systemFont(ofSize: 19, weight: .semibold))
        caption.font = .systemFont(ofSize: 14, weight: .medium)
        caption.frame = NSRect(x: 40, y: 252, width: 116, height: 20)
        caption.setAccessibilityLabel("当前快捷键 " + current.readableName)
        addSubview(caption)
        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .secondaryLabelColor
        hint.frame = NSRect(x: 25, y: 208, width: 413, height: 18)
        addSubview(hint)

        addLabel("黑屏时，让 Agent 继续工作", x: 40, center: 171,
                 font: .systemFont(ofSize: 14, weight: .semibold), color: MenuPalette.text)
        addLabel("按一次快捷键调黑所有屏幕，再按一次恢复。", x: 64, center: 145, color: MenuPalette.secondary)
        addLabel("黑屏后，Mac 仍处于解锁状态。建议设置一组只有你\n知道的快捷键，并开启「黑屏隐私保护」。",
                 x: 64, center: 104, color: MenuPalette.secondary)

        let reset = NSButton(title: "恢复默认", target: self, action: #selector(restoreDefault))
        reset.isBordered = false
        reset.contentTintColor = .controlAccentColor
        reset.alignment = .left
        reset.frame = NSRect(x: 24, y: 20, width: 90, height: 30)
        let cancel = NSButton(title: "取消", target: self, action: #selector(cancelRecording))
        cancel.controlSize = .large
        save.controlSize = .large
        cancel.frame = NSRect(x: 272, y: 20, width: 78, height: 30)
        save.target = self
        save.action = #selector(saveRecording)
        save.isEnabled = false
        save.keyEquivalent = "\r"
        save.frame = NSRect(x: 360, y: 20, width: 78, height: 30)
        [reset, cancel, save].forEach(addSubview)
    }

    required init?(coder: NSCoder) { fatalError() }

    private func addLabel(_ text: String, x: CGFloat, center: CGFloat,
                          font: NSFont = .systemFont(ofSize: 13), color: NSColor = .labelColor) {
        let label = NSTextField(wrappingLabelWithString: text)
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = 20
        label.attributedStringValue = NSAttributedString(string: text, attributes: [
            .font: font, .foregroundColor: color, .paragraphStyle: paragraph
        ])
        label.preferredMaxLayoutWidth = 424 - x
        let height = ceil(label.intrinsicContentSize.height)
        label.frame = NSRect(x: x, y: center - height / 2, width: 424 - x, height: height)
        addSubview(label)
    }

    @objc private func saveRecording() { NSApp.stopModal(withCode: .alertFirstButtonReturn) }
    @objc private func cancelRecording() { NSApp.stopModal(withCode: .alertSecondButtonReturn) }
    @objc private func restoreDefault() { NSApp.stopModal(withCode: .alertThirdButtonReturn) }

    func capture(_ event: NSEvent) {
        guard !event.isARepeat else { return }
        candidate = Shortcut.capture(event)
        save.isEnabled = candidate != nil
        caption.stringValue = candidate == nil ? "当前快捷键" : "新快捷键"
        caption.setAccessibilityLabel(caption.stringValue + " " + (candidate ?? current).readableName)
        hint.stringValue = candidate == nil ? "请按组合键，至少包含 ⌘、⌃、⌥ 中的一个。" : "已捕获，点击“保存”生效。"
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        MenuPalette.adaptive(0xFCFCFD, 0x202228).setFill()
        bounds.fill()
        let field = NSBezierPath(roundedRect: NSRect(x: 26, y: 233, width: 412, height: 57), xRadius: 12, yRadius: 12)
        NSColor.controlBackgroundColor.setFill()
        field.fill()
        NSColor.separatorColor.setStroke()
        field.stroke()
        drawKeys(candidate ?? current)

        MenuPalette.adaptive(0xEBF3FA, 0x1C2B40).setFill()
        NSBezierPath(roundedRect: NSRect(x: 26, y: 70, width: 412, height: 121), xRadius: 12, yRadius: 12).fill()
        for (number, center) in [CGFloat(143), 112].enumerated() {
            let circle = NSRect(x: 42, y: center - 8, width: 16, height: 16)
            MenuPalette.secondary.setStroke()
            let outline = NSBezierPath(ovalIn: circle)
            outline.lineWidth = 0.7
            outline.stroke()
            drawCentered(String(number + 1), in: circle, size: 11, color: MenuPalette.secondary)
        }
    }

    private func drawKeys(_ shortcut: Shortcut) {
        var right: CGFloat = 421
        for key in shortcut.keycaps.reversed() {
            let size: CGFloat = key == shortcut.keyName ? 16 : 18
            let width = max(34, ceil((key as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: .medium)]).width) + 14)
            let rect = NSRect(x: right - width, y: 246, width: width, height: 30)
            MenuPalette.adaptive(0xCDD2DA, 0x565B64).setFill()
            NSBezierPath(roundedRect: rect.offsetBy(dx: 0, dy: -2), xRadius: 7, yRadius: 7).fill()
            let cap = NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7)
            MenuPalette.adaptive(0xF6F7F9, 0x353941).setFill()
            cap.fill()
            NSColor.separatorColor.setStroke()
            cap.lineWidth = 0.6
            cap.stroke()
            drawCentered(key, in: rect, size: size, color: .labelColor)
            right = rect.minX - 7
        }
    }

    private func drawCentered(_ value: String, in rect: NSRect, size: CGFloat, color: NSColor) {
        let text = NSAttributedString(string: value, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: .medium), .foregroundColor: color
        ])
        text.draw(at: NSPoint(x: rect.midX - text.size().width / 2, y: rect.midY - text.size().height / 2))
    }
}
