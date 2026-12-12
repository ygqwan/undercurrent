import AppKit
import QuartzCore

/// Core Animation moves the cached text. No timer, display link or per-frame layout.
final class SessionScopeView: NSView {
    private let track = NSView()
    private let text = NSTextField(labelWithString: "")
    private let copyLabel = NSTextField(labelWithString: "")
    private var scroll = false
    private var distance: CGFloat = 0
    var menuOpen = false {
        didSet { if menuOpen != oldValue { updateMotion() } }
    }
    var isScrolling: Bool { track.layer?.animation(forKey: "loop") != nil }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        track.wantsLayer = true
        addSubview(track)
        for label in [text, copyLabel] {
            label.font = .systemFont(ofSize: 13)
            label.maximumNumberOfLines = 1
            label.lineBreakMode = .byTruncatingTail
            track.addSubview(label)
        }
        copyLabel.setAccessibilityElement(false)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited],
                                       owner: self, userInfo: nil))
    }
    required init?(coder: NSCoder) { fatalError() }

    func update(_ value: String, scroll: Bool) {
        guard text.stringValue != value || self.scroll != scroll else { return }
        distance = -1
        text.stringValue = value
        toolTip = value
        self.scroll = scroll
        updateMotion()
    }

    override func layout() {
        super.layout()
        updateMotion()
    }

    private func updateMotion() {
        let width = ceil(text.intrinsicContentSize.width)
        let animate = menuOpen && scroll && bounds.width > 0 && width > bounds.width
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let step = animate ? width + 40 : 0
        if step == distance && track.frame.height == bounds.height &&
            (animate ? isScrolling : track.frame.width == bounds.width) { return }
        distance = step
        guard let layer = track.layer else { return }
        layer.removeAnimation(forKey: "loop")
        layer.speed = 1
        layer.timeOffset = 0
        layer.beginTime = 0
        track.frame = NSRect(x: 0, y: 0, width: animate ? step + width : bounds.width, height: bounds.height)
        text.frame = NSRect(x: 0, y: 0, width: animate ? width : bounds.width, height: bounds.height)
        copyLabel.isHidden = !animate
        copyLabel.stringValue = animate ? text.stringValue : ""
        guard animate else { return }
        copyLabel.frame = text.frame.offsetBy(dx: step, dy: 0)
        let loop = CABasicAnimation(keyPath: "transform.translation.x")
        loop.fromValue = 0
        loop.toValue = -step
        loop.duration = step / 32
        loop.repeatCount = .infinity
        loop.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + 1
        loop.timingFunction = CAMediaTimingFunction(name: .linear)
        layer.add(loop, forKey: "loop")
    }

    override func mouseEntered(with event: NSEvent) {
        guard isScrolling, let layer = track.layer, layer.speed != 0 else { return }
        let now = layer.convertTime(CACurrentMediaTime(), from: nil)
        layer.speed = 0
        layer.timeOffset = now
    }

    override func mouseExited(with event: NSEvent) {
        guard let layer = track.layer, layer.speed == 0 else { return }
        let paused = layer.timeOffset
        layer.speed = 1
        layer.timeOffset = 0
        layer.beginTime = 0
        layer.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) - paused
    }
}
