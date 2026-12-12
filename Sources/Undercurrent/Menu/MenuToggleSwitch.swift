import AppKit

/// A menu-hosted switch whose on color does not depend on the host window being key.
final class MenuToggleSwitch: NSButton {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setButtonType(.pushOnPushOff)
        isBordered = false
        title = ""
        setAccessibilityRole(.checkBox)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override var state: NSControl.StateValue {
        didSet { if oldValue != state { needsDisplay = true } }
    }
    // Preserve the full row hit target even though the track is compact.
    var track: NSRect {
        NSRect(x: bounds.maxX - MenuLayout.wakeControlTrailingInset - 28, y: bounds.midY - 8, width: 28, height: 16)
    }
    override func draw(_ dirtyRect: NSRect) {
        let rect = track
        let on = state == .on
        let color: NSColor = on ? .systemBlue : NSColor(calibratedWhite: 0.68, alpha: 1)
        color.withAlphaComponent(isEnabled ? (isHighlighted ? 0.86 : 1) : 0.45).setFill()
        NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2).fill()
        let diameter = rect.height - 4
        let knob = NSRect(x: on ? rect.maxX - diameter - 2 : rect.minX + 2, y: rect.minY + 2, width: diameter, height: diameter)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.18)
        shadow.shadowBlurRadius = 2
        shadow.shadowOffset = NSSize(width: 0, height: -0.5)
        shadow.set()
        NSColor.white.setFill()
        NSBezierPath(ovalIn: knob).fill()
        NSGraphicsContext.restoreGraphicsState()
    }
}
