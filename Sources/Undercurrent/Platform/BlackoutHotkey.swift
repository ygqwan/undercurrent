import AppKit
import Carbon

/// The pre-existing blackout shortcut; wake sessions have no keyboard shortcuts.
final class BlackoutHotkey {
    private var registration: UInt32 = 0
    private var pressed = false
    private var validAfter = GetCurrentEventTime()
    func invalidatePress() {
        pressed = false
        validAfter = GetCurrentEventTime()
    }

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
        var types = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        let result = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let context, let event else { return OSStatus(eventNotHandledErr) }
            let hotkey = Unmanaged<BlackoutHotkey>.fromOpaque(context).takeUnretainedValue()
            var key = EventHotKeyID()
            guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                nil, MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr,
                key.signature == 0x44544F47, key.id == hotkey.registration else { return OSStatus(eventNotHandledErr) }
            guard !hotkey.isRecording, GetEventTime(event) > hotkey.validAfter else { return noErr }
            if GetEventKind(event) == UInt32(kEventHotKeyPressed) {
                hotkey.pressed = true
            } else if hotkey.pressed {
                hotkey.pressed = false
                if let practice = hotkey.onPractice { practice() }
                else if hotkey.isEnabled { hotkey.onToggle() }
            }
            return noErr
        }, 2, &types, Unmanaged.passUnretained(self).toOpaque(), &handler)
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
            EventHotKeyID(signature: 0x44544F47, id: registration &+ 1), GetApplicationEventTarget(), 0, &replacement)
        guard result == noErr, let replacement else {
            throw AppFailure.message("快捷键 \(candidate.displayName) 注册失败（\(result)），可能已被占用。")
        }
        if let reference { UnregisterEventHotKey(reference) }
        registration &+= 1
        invalidatePress()
        reference = replacement
        shortcut = candidate
        errorMessage = ""
    }

    func configure() {
        guard !isRecording else { return }
        let recorder = ShortcutRecorder(current: shortcut)
        let panel = NSPanel(contentRect: recorder.bounds, styleMask: [.titled, .fullSizeContentView],
                            backing: .buffered, defer: false)
        panel.title = "设置黑屏快捷键"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.contentView = recorder
        panel.center()
        isRecording = true
        if let reference { UnregisterEventHotKey(reference); self.reference = nil }
        onChange?()
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.window === panel else { return event }
            let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
            if modifiers.isEmpty && event.keyCode == UInt16(kVK_Escape) {
                NSApplication.shared.stopModal(withCode: .alertSecondButtonReturn)
            } else if modifiers.isEmpty && event.keyCode == UInt16(kVK_Return) {
                if recorder.candidate != nil { NSApplication.shared.stopModal(withCode: .alertFirstButtonReturn) }
            } else {
                recorder.capture(event)
            }
            return nil
        }
        NSApplication.shared.activate(ignoringOtherApps: true)
        let response = NSApp.runModal(for: panel)
        panel.orderOut(nil)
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
