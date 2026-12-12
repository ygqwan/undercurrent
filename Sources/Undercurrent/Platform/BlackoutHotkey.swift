import AppKit
import Carbon

/// The pre-existing blackout shortcut; wake sessions have no keyboard shortcuts.
final class BlackoutHotkey {
    private var reference: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let onToggle: () -> Void
    var onChange: (() -> Void)?
    var isEnabled = false
    private var onPractice: (() -> Void)?
    private(set) var shortcut = Shortcut.load()
    private(set) var isRecording = false
    private(set) var errorMessage = ""
    var isRegistered: Bool { reference != nil }

    init(onToggle: @escaping () -> Void) {
        self.onToggle = onToggle
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))
        let result = InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            let hotkey = Unmanaged<BlackoutHotkey>.fromOpaque(context).takeUnretainedValue()
            if !hotkey.isRecording {
                if let practice = hotkey.onPractice { practice() }
                else if hotkey.isEnabled { hotkey.onToggle() }
            }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        do {
            guard result == noErr else { throw AppFailure.message("黑屏快捷键监听失败：\(result)") }
            try register(shortcut)
        } catch { errorMessage = error.localizedDescription; appLog(errorMessage) }
    }

    /// Reserve the shortcut throughout setup. Only a release delivered to the
    /// guide's key window can advance practice; all other releases are consumed.
    func beginPractice(in window: NSWindow, onRelease: @escaping () -> Void) {
        onPractice = { [weak window] in
            if window?.isKeyWindow == true { onRelease() }
        }
    }

    func endPractice() { onPractice = nil }

    private func register(_ candidate: Shortcut) throws {
        guard candidate.isValid, handler != nil else { throw AppFailure.message("无效的黑屏快捷键。") }
        if candidate == shortcut && reference != nil { return }
        var replacement: EventHotKeyRef?
        let result = RegisterEventHotKey(candidate.keyCode, candidate.modifiers,
            EventHotKeyID(signature: 0x44544F47, id: 1), GetApplicationEventTarget(), 0, &replacement)
        guard result == noErr, let replacement else {
            throw AppFailure.message("快捷键 \(candidate.displayName) 注册失败（\(result)），可能已被占用。")
        }
        if let reference { UnregisterEventHotKey(reference) }
        reference = replacement
        shortcut = candidate
        errorMessage = ""
    }

    func configure() {
        guard !isRecording else { return }
        let alert = NSAlert()
        alert.messageText = "设置黑屏快捷键"
        alert.informativeText = "只控制黑屏／恢复所有屏幕，不影响防休眠会话。\n必须再次使用快捷键 " + shortcut.displayName + " 才能恢复屏幕显示。"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")
        alert.addButton(withTitle: "恢复默认")
        alert.buttons[0].isEnabled = false
        for button in alert.buttons { button.keyEquivalent = "" }
        let recorder = ShortcutRecorder(current: shortcut)
        alert.accessoryView = recorder
        isRecording = true
        if let reference { UnregisterEventHotKey(reference); self.reference = nil }
        onChange?()
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.window === alert.window else { return event }
            let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
            if modifiers.isEmpty && event.keyCode == UInt16(kVK_Escape) {
                NSApplication.shared.stopModal(withCode: .alertSecondButtonReturn)
            } else if modifiers.isEmpty && event.keyCode == UInt16(kVK_Return) {
                if recorder.candidate != nil { NSApplication.shared.stopModal(withCode: .alertFirstButtonReturn) }
            } else {
                recorder.capture(event)
                alert.buttons[0].isEnabled = recorder.candidate != nil
                if let candidate = recorder.candidate {
                    alert.informativeText = "保存后，必须再次使用快捷键 " + candidate.displayName + " 才能恢复屏幕显示。"
                }
            }
            return nil
        }
        NSApplication.shared.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        if let monitor { NSEvent.removeMonitor(monitor) }
        isRecording = false
        do { try register(shortcut) } catch { errorMessage = error.localizedDescription; appLog(errorMessage) }
        let candidate = response == .alertThirdButtonReturn ? Shortcut.standard
            : (response == .alertFirstButtonReturn ? recorder.candidate : nil)
        if let candidate {
            do {
                let data = try JSONEncoder().encode(candidate)
                try register(candidate)
                UserDefaults.standard.set(data, forKey: "toggleShortcut")
            } catch {
                let failure = NSAlert()
                failure.messageText = "无法使用这个快捷键"
                failure.informativeText = error.localizedDescription + "\n原快捷键保留为 " + shortcut.displayName
                failure.runModal()
            }
        }
        onChange?()
    }

    deinit {
        if let reference { UnregisterEventHotKey(reference) }
        if let handler { RemoveEventHandler(handler) }
    }
}
