import AppKit

enum WakeStatusStyle: Equatable {
    case off, running, waiting

    var foreground: NSColor {
        switch self {
        case .off: return MenuPalette.secondary
        case .running: return MenuPalette.accent
        case .waiting: return MenuPalette.adaptive(0x87500D, 0xFFD093)
        }
    }

    var surface: NSColor {
        switch self {
        case .off: return MenuPalette.panel
        case .running: return MenuPalette.adaptive(0xDEEEFF, 0x153F68)
        case .waiting: return MenuPalette.adaptive(0xFFF7E9, 0x403426)
        }
    }
}
