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

    var displayName: String {
        var text = ""
        if modifiers & UInt32(controlKey) != 0 { text += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { text += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { text += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { text += "⌘" }
        return text + keyName
    }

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

final class ShortcutRecorder: NSView {
    var candidate: Shortcut?
    let preview = NSTextField(labelWithString: "请直接按下新的组合键")
    let hint = NSTextField(labelWithString: "至少包含 ⌘、⌃、⌥ 其中一个修饰键")

    init(current: Shortcut) {
        super.init(frame: NSRect(x: 0, y: 0, width: 340, height: 86))
        preview.stringValue = "当前：" + current.displayName
        preview.font = .systemFont(ofSize: 20, weight: .medium)
        preview.alignment = .center
        preview.frame = NSRect(x: 0, y: 42, width: 340, height: 32)
        hint.textColor = .secondaryLabelColor
        hint.alignment = .center
        hint.frame = NSRect(x: 0, y: 8, width: 340, height: 24)
        addSubview(preview)
        addSubview(hint)
        setAccessibilityElement(true)
        setAccessibilityLabel("快捷键录制区域")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func capture(_ event: NSEvent) {
        guard !event.isARepeat else { return }
        candidate = Shortcut.capture(event)
        if let candidate {
            preview.stringValue = candidate.displayName
            hint.stringValue = "已捕获，点击“保存”生效"
        } else {
            hint.stringValue = "请按组合键，至少包含 ⌘、⌃、⌥ 中的一个"
        }
    }
}

