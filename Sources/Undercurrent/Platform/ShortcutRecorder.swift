import AppKit
import Carbon

struct Shortcut: Codable, Equatable {
    let keyCode: UInt32
    let modifiers: UInt32
    let keyName: String
    let menuKey: String

    static let standard = Shortcut(keyCode: UInt32(kVK_ANSI_Q), modifiers: UInt32(controlKey | optionKey),
                                   keyName: "Q", menuKey: "q")

    var isValid: Bool {
        let allowed = UInt32(controlKey | optionKey | cmdKey | shiftKey)
        return keyCode < 128 && modifiers & UInt32(controlKey | optionKey | cmdKey) != 0
            && modifiers & ~allowed == 0 && !keyName.isEmpty && !menuKey.isEmpty
    }

    var cocoaModifiers: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if modifiers & UInt32(controlKey) != 0 { flags.insert(.control) }
        if modifiers & UInt32(optionKey) != 0 { flags.insert(.option) }
        if modifiers & UInt32(shiftKey) != 0 { flags.insert(.shift) }
        if modifiers & UInt32(cmdKey) != 0 { flags.insert(.command) }
        return flags
    }

    var keycaps: [String] {
        var keys: [String] = []
        if modifiers & UInt32(controlKey) != 0 { keys.append("⌃") }
        if modifiers & UInt32(optionKey) != 0 { keys.append("⌥") }
        if modifiers & UInt32(shiftKey) != 0 { keys.append("⇧") }
        if modifiers & UInt32(cmdKey) != 0 { keys.append("⌘") }
        return keys + [keyName]
    }

    var displayName: String { keycaps.joined() }

    var readableName: String {
        var names: [String] = []
        if modifiers & UInt32(controlKey) != 0 { names.append("Control") }
        if modifiers & UInt32(optionKey) != 0 { names.append("Option") }
        if modifiers & UInt32(shiftKey) != 0 { names.append("Shift") }
        if modifiers & UInt32(cmdKey) != 0 { names.append("Command") }
        return (names + [keyName]).joined(separator: " + ")
    }

    static func load() -> Shortcut {
        guard let data = UserDefaults.standard.data(forKey: "toggleShortcut"),
              let shortcut = try? JSONDecoder().decode(Shortcut.self, from: data), shortcut.isValid else {
            return .standard
        }
        return shortcut
    }

    static func capture(_ event: NSEvent) -> Shortcut? {
        guard event.type == .keyDown, !event.isARepeat else { return nil }
        let flags = event.modifierFlags
        var modifiers: UInt32 = 0
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }
        let names: [UInt16: String] = [
            36: "Return", 48: "Tab", 49: "Space", 51: "Delete", 53: "Esc", 117: "⌦",
            115: "Home", 119: "End", 116: "Page Up", 121: "Page Down",
            123: "←", 124: "→", 125: "↓", 126: "↑",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
            98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
            105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18",
            80: "F19", 90: "F20"
        ]
        guard let characters = event.charactersIgnoringModifiers, !characters.isEmpty else { return nil }
        let name = names[event.keyCode] ?? characters.uppercased()
        let shortcut = Shortcut(keyCode: UInt32(event.keyCode), modifiers: modifiers,
                                keyName: name, menuKey: characters.lowercased())
        return shortcut.isValid ? shortcut : nil
    }
}
