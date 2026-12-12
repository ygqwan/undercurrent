import AppKit

/// A drawing inside the assistant. It has no connection to the display service.
final class PracticeDisplayView: NSView {
    var simulatesBlackout = false { didSet { needsDisplay = true } }
    override var intrinsicContentSize: NSSize { NSSize(width: 166, height: 105) }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.secondaryLabelColor.setFill()
        NSBezierPath(roundedRect: NSRect(x: bounds.midX - 4, y: 4, width: 8, height: 14),
                     xRadius: 2, yRadius: 2).fill()
        NSBezierPath(roundedRect: NSRect(x: bounds.midX - 24, y: 0, width: 48, height: 4),
                     xRadius: 2, yRadius: 2).fill()
        let frame = NSRect(x: 1, y: 14, width: bounds.width - 2, height: bounds.height - 15)
        NSBezierPath(roundedRect: frame, xRadius: 7, yRadius: 7).fill()
        (simulatesBlackout ? NSColor.black : NSColor.systemTeal.blended(withFraction: 0.65, of: .windowBackgroundColor) ?? .systemTeal).setFill()
        NSBezierPath(roundedRect: frame.insetBy(dx: 4, dy: 4), xRadius: 4, yRadius: 4).fill()
    }
}

