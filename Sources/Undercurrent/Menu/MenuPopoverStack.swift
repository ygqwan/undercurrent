import AppKit

/// Owns the root status popover and its open descendants. All coordinates used
/// for tracking are screen coordinates, including on displays left of the Mac.
final class MenuPopoverStack: NSObject, NSPopoverDelegate {
    private struct Level {
        let popover: NSPopover
        let anchor: NSView
    }

    private let rootPopover = NSPopover()
    private var levels: [Level] = []
    private var dismissal: DispatchWorkItem?
    private var localEvents: Any?
    private var outsideEvents: Any?
    private let pointerLocation: () -> NSPoint

    init(pointerLocation: @escaping () -> NSPoint = { NSEvent.mouseLocation }) {
        self.pointerLocation = pointerLocation
    }

    var onRootClosed: (() -> Void)?
    var isShown: Bool { !levels.isEmpty }
    var depth: Int { levels.count }

    func showRoot(_ content: MenuPopoverController, from anchor: NSView) {
        guard !isShown else { return }
        show(content, from: anchor, edge: .minY)
        guard isShown else { return }
        anchor.setAccessibilityExpanded(true)
        localEvents = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown {
                if event.keyCode == 53 {
                    self.close(from: self.levels.count - 1)
                    return nil
                }
            } else if !self.levels.contains(where: { $0.popover.contentViewController?.view.window === event.window }),
                      event.window !== self.levels.first?.anchor.window {
                self.close()
            }
            return event
        }
        outsideEvents = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self, !self.levels.contains(where: {
                self.containsPointer($0.anchor) || self.containsPointer($0.popover.contentViewController?.view)
            }) else { return }
            self.close()
        }
    }

    func showChild(from anchor: NSView, content: () -> MenuPopoverController) {
        guard let window = anchor.window, window.isVisible,
              let parent = levels.firstIndex(where: { $0.popover.contentViewController?.view.window === window }) else { return }
        dismissal?.cancel()
        if levels.indices.contains(parent + 1), levels[parent + 1].anchor === anchor { return }
        close(from: parent + 1)
        let child = content()
        child.onPointerEntered = { [weak self] in self?.schedulePointerCheck() }
        child.onPointerExited = { [weak self] in self?.schedulePointerCheck() }
        show(child, from: anchor, edge: .maxX)
    }

    /// AppKit can flip the third panel over the root. On narrow screens replace
    /// the middle panel instead, keeping the status menu visible and interactive.
    func showPicker(from row: MenuChoiceRow, width: CGFloat, content: () -> MenuPopoverController) {
        guard levels.count >= 2, let window = row.window, let screen = window.screen,
              let root = levels[0].popover.contentViewController?.view.window?.frame,
              levels[1].popover.contentViewController?.view.window === window else { return }
        if levels.count > 2, levels[2].anchor === row { return }
        let frame = screen.visibleFrame
        let room = frame.maxX - window.frame.maxX
        if room < width + 26 || window.frame.midX < root.midX {
            let parent = levels[1].anchor
            close(from: 1)
            showChild(from: parent, content: content)
        } else {
            showChild(from: row, content: content)
        }
    }

    func updateRootSize() {
        guard let root = levels.first?.popover, let content = root.contentViewController,
              root.contentSize != content.preferredContentSize else { return }
        root.contentSize = content.preferredContentSize
    }

    func schedulePointerCheck() {
        dismissal?.cancel()
        guard levels.count > 1 else { return }
        let check = DispatchWorkItem { [weak self] in
            guard let self else { return }
            // Keep every ancestor of the deepest row or panel under the pointer.
            let last = self.levels.indices.reversed().first { index in
                self.containsPointer(self.levels[index].anchor)
                    || self.containsPointer(self.levels[index].popover.contentViewController?.view)
            } ?? 0
            self.close(from: last + 1)
        }
        dismissal = check
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: check)
    }

    private func containsPointer(_ view: NSView?) -> Bool {
        guard let view, let window = view.window, window.isVisible else { return false }
        return window.convertToScreen(view.convert(view.visibleRect, to: nil)).contains(pointerLocation())
    }

    private func show(_ content: MenuPopoverController, from anchor: NSView, edge: NSRectEdge) {
        let popover = levels.isEmpty ? rootPopover : NSPopover()
        content.onRowEntered = { [weak self, weak popover] row in
            // The grace period bridges the gap to a child, not a move to a sibling.
            guard let self, let parent = self.levels.firstIndex(where: { $0.popover === popover }),
                  self.levels.indices.contains(parent + 1),
                  self.levels[parent + 1].anchor !== row else { return }
            self.close(from: parent + 1)
        }
        popover.contentViewController = content
        popover.behavior = .applicationDefined
        popover.animates = false
        popover.delegate = self
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: edge)
        if popover.isShown {
            levels.append(Level(popover: popover, anchor: anchor))
            (anchor as? MenuChoiceRow)?.submenuOpen = true
        }
    }

    func close(from index: Int = 0) {
        dismissal?.cancel()
        guard levels.indices.contains(index) else { return }
        let removed = Array(levels[index...])
        levels.removeSubrange(index...)
        for level in removed.reversed() {
            (level.anchor as? MenuChoiceRow)?.submenuOpen = false
            (level.popover.contentViewController as? MenuPopoverController)?.resetHover()
            level.popover.delegate = nil
            level.popover.performClose(nil)
            level.popover.contentViewController = nil
        }
        if index == 0 {
            removed[0].anchor.setAccessibilityExpanded(false)
            if let localEvents { NSEvent.removeMonitor(localEvents); self.localEvents = nil }
            if let outsideEvents { NSEvent.removeMonitor(outsideEvents); self.outsideEvents = nil }
            onRootClosed?()
        }
    }

    func popoverDidClose(_ notification: Notification) {
        if let popover = notification.object as? NSPopover,
           let index = levels.firstIndex(where: { $0.popover === popover }) { close(from: index) }
    }
}

