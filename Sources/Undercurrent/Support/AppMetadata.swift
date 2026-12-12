import AppKit

enum AppMetadata {
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "undercurrent"
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "开发版"
    static let github = URL(string: "https://github.com/ygqwan/undercurrent")!
    static let releases = github.appendingPathComponent("releases")
    static let releasesAPI = URL(string: "https://api.github.com/repos/ygqwan/undercurrent/releases/latest")!
    static var appIcon: NSImage? {
        Bundle.main.url(forResource: "AppIcon", withExtension: "icns").flatMap { NSImage(contentsOf: $0) }
    }
    static func menuBarIcon(wakeEnabled: Bool, url: URL? = Bundle.main.url(forResource: "MenuBarIconTemplate", withExtension: "pdf")) -> NSImage? {
        guard let url,
              let base = NSImage(contentsOf: url) else {
            return NSImage(systemSymbolName: "display", accessibilityDescription: name)
        }
        base.size = NSSize(width: 18, height: 18)
        base.isTemplate = true
        guard wakeEnabled else { return base }

        // Keep the whole glyph in the menu bar's foreground color on every display.
        let image = NSImage(size: base.size, flipped: false) { rect in
            base.draw(in: rect)
            NSColor.black.setFill()
            NSBezierPath(ovalIn: NSRect(x: 7, y: 12, width: 4, height: 4)).fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
