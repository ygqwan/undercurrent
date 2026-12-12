import AppKit

enum WakeStatusStyle: Equatable {
    case off, running, waiting

    private static func adaptive(_ light: Int, _ dark: Int) -> NSColor {
        NSColor(name: nil) { appearance in
            let rgb = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        }
    }

    var foreground: NSColor {
        switch self {
        case .off: return .secondaryLabelColor
        case .running: return Self.adaptive(0x155BA8, 0x99CDFF)
        case .waiting: return Self.adaptive(0x87500D, 0xFFD093)
        }
    }

    var surface: NSColor {
        switch self {
        case .off: return .controlBackgroundColor
        case .running: return Self.adaptive(0xEFF6FF, 0x233448)
        case .waiting: return Self.adaptive(0xFFF7E9, 0x403426)
        }
    }
}

final class WakeSectionHeaderView: NSView {
    private let title: NSTextField
    private let badge = NSView()
    private let status = NSTextField(labelWithString: "")
    private var style: WakeStatusStyle = .off
    var renderedStatus: String? { badge.isHidden ? nil : status.stringValue }
    var renderedStatusFits: Bool {
        let measured = (status.stringValue as NSString).size(withAttributes: [.font: status.font!]).width
        return measured + 6 <= status.bounds.width
    }
    init(sectionTitle: String = "休眠") {
        title = NSTextField(labelWithString: sectionTitle)
        super.init(frame: NSRect(x: 0, y: 0, width: 360, height: 26))
        autoresizingMask = [.width]
        title.font = .systemFont(ofSize: 12, weight: .medium)
        title.textColor = .secondaryLabelColor
        badge.wantsLayer = true
        badge.isHidden = true
        badge.layer?.cornerRadius = 9
        status.alignment = .center
        status.font = .monospacedDigitSystemFont(ofSize: 10, weight: .medium)
        status.lineBreakMode = .byTruncatingTail
        addSubview(title)
        addSubview(badge)
        badge.addSubview(status)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layout() {
        super.layout()
        title.frame = NSRect(x: 16, y: 5, width: 92, height: 17)
        let textWidth = ceil(status.intrinsicContentSize.width)
        let width = min(205, max(72, textWidth + 22))
        badge.frame = NSRect(x: bounds.width - width - 16, y: 5, width: width, height: 18)
        status.frame = NSRect(x: 6, y: 1, width: width - 12, height: 16)
    }
    func update(enabled: Bool, text: String, waiting: Bool) {
        let next: WakeStatusStyle = enabled ? (waiting ? .waiting : .running) : .off
        guard badge.isHidden || status.stringValue != text || style != next else { return }
        style = next
        badge.isHidden = false
        status.stringValue = text
        status.toolTip = text
        status.textColor = style.foreground
        updateBadgeColor()
        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBadgeColor()
    }

    private func updateBadgeColor() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            badge.layer?.backgroundColor = style.surface.cgColor
        }
    }
}
