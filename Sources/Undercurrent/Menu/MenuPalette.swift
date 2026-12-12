import AppKit

enum MenuPalette {
    static let background = adaptive(0xFFFFFF, 0x141D2B)
    static let panel = adaptive(0xF2F7FF, 0x1C2B40)
    static let text = adaptive(0x11233C, 0xF1F6FF)
    static let secondary = adaptive(0x4B617D, 0xB9CAE2)
    static let accent = adaptive(0x075CCB, 0x86C2FF)

    static func adaptive(_ light: Int, _ dark: Int) -> NSColor {
        NSColor(name: nil) { appearance in
            let rgb = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        }
    }
}
