import AppKit

enum MenuLayout {
    static let detailFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    static let rootWidth: CGFloat = 288
    static let primaryTextX: CGFloat = 44
    static let wakeControlTrailingInset: CGFloat = 14
    // Custom menu views include the trailing gutter that AppKit reserves for
    // native submenu arrows. Keep the disclosure column inside that gutter.
    static let disclosureTrailingInset: CGFloat = 18
    static let disclosureWidth: CGFloat = 10
    static let disclosureTextGap: CGFloat = 10

    static func verticalRowsFit(_ rows: [NSView], in parent: NSView) -> Bool {
        let rects = rows.filter { !$0.isHidden }.map { $0.convert($0.bounds, to: parent) }
        let bounds = parent.bounds.insetBy(dx: -0.5, dy: -0.5)
        guard rects.allSatisfy({ $0.width > 0 && $0.height > 0 && bounds.contains($0) }) else { return false }
        for index in rects.indices.dropFirst() {
            let previous = rects[index - 1], current = rects[index]
            if parent.isFlipped {
                if previous.maxY > current.minY + 0.5 { return false }
            } else if current.maxY > previous.minY + 0.5 { return false }
        }
        return true
    }
}
