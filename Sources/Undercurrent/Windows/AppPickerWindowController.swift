import AppKit
import UndercurrentCore

/// The setup assistant has no menu anchor. Only it needs a separate window.
final class AppPickerWindowController: NSWindowController, NSWindowDelegate {
    private let apply: ([ApplicationTarget]) -> Bool
    private let didSave: () -> Void

    init(apply: @escaping ([ApplicationTarget]) -> Bool, didSave: @escaping () -> Void) {
        self.apply = apply
        self.didSave = didSave
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 390, height: 440),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init(window: window)
        window.delegate = self
        window.title = "选择 App 条件"
        window.isReleasedWhenClosed = false
        window.center()
    }
    required init?(coder: NSCoder) { fatalError() }

    func windowWillClose(_ notification: Notification) { window?.contentView = nil }

    func show(targets: [ApplicationTarget]) {
        guard window?.isVisible != true else { window?.makeKeyAndOrderFront(nil); return }
        let picker = AppPickerView(targets: targets, apply: { [weak self] targets in
            guard let self, self.apply(targets) else { return }
            self.close()
            self.didSave()
        }, cancel: { [weak self] in self?.close() })
        window?.contentView = picker
        showWindow(nil)
        window?.makeFirstResponder(picker.search)
    }
}
