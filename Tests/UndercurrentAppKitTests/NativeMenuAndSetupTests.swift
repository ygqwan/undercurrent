import XCTest
import AppKit
import UndercurrentCore
@testable import Undercurrent

private final class PracticeKeyboard: SetupShortcut {
    let shortcut = Shortcut.standard
    let isRegistered = true
    let isRecording = false
    let errorMessage = ""
    var onPractice: (() -> Void)?
    func beginPractice(in window: NSWindow, onRelease: @escaping () -> Void) { onPractice = onRelease }
    func endPractice() { onPractice = nil }
    func configure() {}
}

private final class DraftPreferences: SetupPreferenceEditing {
    var current = SetupPreferences(configuration: .init(), options: .init(), launchAtLogin: false)
    var saves = 0
    func commit(original: SetupPreferences, draft: SetupPreferences, shortcut: String) throws {
        current = draft
        saves += 1
    }
}

final class NativeMenuAndSetupTests: XCTestCase {
    @MainActor
    private func prepareApp() throws {
        _ = NSApplication.shared
        try XCTSkipIf(NSScreen.screens.isEmpty, "Requires a macOS window server")
        NSApp.setActivationPolicy(.accessory)
    }

    @MainActor
    func testBlackoutRowClicksEverywhereExceptHelp() throws {
        try prepareApp()
        let row = ScreenControlMenuView()
        row.frame = NSRect(x: 0, y: 0, width: 360, height: 28)
        row.layoutSubtreeIfNeeded()
        var toggles = 0
        row.onToggle = { toggles += 1 }
        let help = try XCTUnwrap(row.subviews.compactMap { $0 as? NSButton }.first { $0.image != nil })
        let shortcut = try XCTUnwrap(row.subviews.compactMap { $0 as? NSTextField }.first { $0.stringValue == "⌃⌥Q" })
        func click(_ x: CGFloat) throws {
            let button = try XCTUnwrap(row.hitTest(NSPoint(x: x, y: row.bounds.midY)) as? NSButton)
            button.performClick(nil)
        }
        for x in [MenuLayout.primaryTextX + 5, row.bounds.midX, shortcut.frame.midX, row.bounds.maxX - 3] {
            let before = toggles
            try click(x)
            XCTAssertEqual(toggles, before + 1)
        }
        try click(help.frame.midX)
        XCTAssertEqual(toggles, 4)
        row.update(isDark: false, shortcut: "⌃⌥Q", recording: false, enabled: false)
        try click(row.bounds.midX)
        XCTAssertEqual(toggles, 4)
    }

    @MainActor
    func testStatusIconKeepsTemplateAndVisibleGlyphAcrossWakeChanges() throws {
        try prepareApp()
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appendingPathComponent("Resources/Brand/MenuBarIconTemplate.pdf")
        for enabled in [false, true, false] {
            let image = try XCTUnwrap(AppMetadata.menuBarIcon(wakeEnabled: enabled, url: url))
            XCTAssertTrue(image.isTemplate)
            XCTAssertEqual(image.size, NSSize(width: 18, height: 18))
            let bitmap = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(image.tiffRepresentation)))
            func alpha(_ x: Int, _ y: Int) -> CGFloat {
                bitmap.colorAt(x: x * bitmap.pixelsWide / 18, y: y * bitmap.pixelsHigh / 18)?.alphaComponent ?? 0
            }
            XCTAssertGreaterThan(alpha(4, 6), 0.4)
            XCTAssertEqual(alpha(9, 4) > 0.5, enabled)
        }
    }

    @MainActor
    func testWakeToggleKeepsBlackoutRowsVisible() throws {
        try prepareApp()
        let host = NSWindow(contentRect: NSRect(x: 80, y: try XCTUnwrap(NSScreen.main).visibleFrame.maxY - 60, width: 64, height: 30),
                            styleMask: [.titled], backing: .buffered, defer: false)
        host.isReleasedWhenClosed = false
        host.orderFront(nil)
        let anchor = try XCTUnwrap(host.contentView)
        let pointer = NSPoint(x: -90000, y: -90000)
        let stack = MenuPopoverStack(pointerLocation: { pointer })
        defer { stack.close(); host.close() }
        let menu = StatusMenuContent(stack: stack)
        let configuration = WakeConfiguration()
        let presentation = SessionPresentation(session: nil, remaining: nil, runningCount: 0, configuration: configuration)
        func render(_ enabled: Bool) {
            menu.updateModel(presentation, enabled: enabled, allowsAutoLock: false, blackoutReady: false,
                             dark: false, guideComplete: true, loginEnabled: false, canManageLogin: true, checking: false)
            menu.render(enabled: enabled, waiting: false, configuration: configuration, allowsAutoLock: false, hotkey: nil)
            stack.updateRootSize()
        }
        for initial in [false, true] {
            render(initial)
            stack.showRoot(menu.column, from: anchor)
            let column = menu.column.view
            let window = try XCTUnwrap(column.window)
            let chrome = window.frame.height - column.bounds.height
            for enabled in [!initial, initial] {
                render(enabled)
                RunLoop.current.run(until: Date().addingTimeInterval(0.08))
                XCTAssertEqual(window.frame.height - column.bounds.height, chrome, accuracy: 0.5)
                XCTAssertTrue(column.visibleRect.contains(column.bounds))
                XCTAssertEqual(menu.screen.visibleRect, menu.screen.bounds)
                XCTAssertEqual(column.frame.size, menu.column.preferredContentSize)
                XCTAssertTrue(menu.column.layoutIsValid)
            }
            stack.close()
        }
    }

    @MainActor
    func testRealPopoverTreeSelectsPresetAndKeepsRoot() throws {
        try prepareApp()
        let host = NSWindow(contentRect: NSRect(x: 80, y: 460, width: 64, height: 30),
                            styleMask: [.titled], backing: .buffered, defer: false)
        host.isReleasedWhenClosed = false
        host.orderFront(nil)
        let anchor = try XCTUnwrap(host.contentView)
        var pointer = NSPoint(x: -90000, y: -90000)
        let stack = MenuPopoverStack(pointerLocation: { pointer })
        defer { stack.close(); host.close() }
        let menu = StatusMenuContent(stack: stack)
        let value = DurationChoice(value: 5, unit: .hours)
        let configuration = WakeConfiguration(policy: .duration(seconds: value.seconds, label: value.label), durationChoice: value)
        let presentation = SessionPresentation(session: nil, remaining: 18000, runningCount: 0, configuration: configuration)
        func render(_ enabled: Bool) {
            menu.updateModel(presentation, enabled: enabled, allowsAutoLock: false, blackoutReady: false,
                             dark: false, guideComplete: false, loginEnabled: false, canManageLogin: true, checking: false)
            menu.render(enabled: enabled, waiting: false, configuration: configuration, allowsAutoLock: false, hotkey: nil)
            stack.updateRootSize()
        }
        render(true)
        stack.showRoot(menu.column, from: anchor)
        XCTAssertEqual(stack.depth, 1)
        menu.rules.conditionRow.onSelect?()
        XCTAssertEqual(stack.depth, 2)
        func visibleRow(_ title: String) -> MenuChoiceRow? {
            for window in NSApp.windows where window.isVisible {
                if let root = window.contentView, let row = descendants(root).compactMap({ $0 as? MenuChoiceRow }).first(where: {
                    $0.subviews.compactMap { $0 as? NSButton }.contains { $0.title == title }
                }) { return row }
            }
            return nil
        }
        try XCTUnwrap(visibleRow("小时 · 5 小时")).onSelect?()
        XCTAssertEqual(stack.depth, 3)
        var selected: WakeConfiguration?
        menu.onAction = { if case .configure(let value) = $0 { selected = value } }
        try XCTUnwrap(visibleRow("8 小时")).onSelect?()
        XCTAssertEqual(stack.depth, 1)
        XCTAssertEqual(selected?.durationChoice, .init(value: 8, unit: .hours))
        let row = menu.rules.conditionRow
        let entered = try XCTUnwrap(NSEvent.enterExitEvent(with: .mouseEntered, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: row.window!.windowNumber, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
        // Sweep across nested and direct siblings before their exit events arrive.
        let lock = menu.rules.lockRow
        let about = try XCTUnwrap(visibleRow("关于 " + AppMetadata.name + "…"))
        func highlighted() -> [MenuChoiceRow] {
            [lock, row, about].filter { ($0.layer?.backgroundColor?.alpha ?? 0) > 0 }
        }
        lock.mouseEntered(with: entered)
        lock.onSelect?()
        XCTAssertEqual(stack.depth, 2)
        XCTAssertEqual(highlighted(), [lock])
        row.mouseEntered(with: entered)
        XCTAssertEqual(stack.depth, 1)
        XCTAssertEqual(highlighted(), [row])
        about.mouseEntered(with: entered)
        XCTAssertEqual(highlighted(), [about])
        RunLoop.current.run(until: Date().addingTimeInterval(0.24))
        XCTAssertEqual(stack.depth, 1, "A skipped row must not open its submenu later")

        // Reopen through the delayed hover entry point. Cross the gap within
        // the grace interval, then leave the entire chain.
        row.mouseEntered(with: entered)
        XCTAssertEqual(stack.depth, 1)
        RunLoop.current.run(until: Date().addingTimeInterval(0.24))
        XCTAssertEqual(stack.depth, 2)
        let hours = try XCTUnwrap(visibleRow("小时 · 5 小时"))
        hours.onSelect?()
        XCTAssertEqual(stack.depth, 3)
        let preset = try XCTUnwrap(visibleRow("8 小时"))
        stack.schedulePointerCheck()
        let bounds = preset.window!.convertToScreen(preset.convert(preset.bounds, to: nil))
        pointer = NSPoint(x: bounds.midX, y: bounds.midY)
        RunLoop.current.run(until: Date().addingTimeInterval(0.30))
        XCTAssertEqual(stack.depth, 3)
        func escape() throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: host.windowNumber, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                isARepeat: false, keyCode: 53))
            NSApp.sendEvent(event)
        }
        try escape()
        XCTAssertEqual(stack.depth, 2)
        try escape()
        XCTAssertEqual(stack.depth, 1)
        row.onSelect?()
        pointer = NSPoint(x: -90000, y: -90000)
        stack.schedulePointerCheck()
        RunLoop.current.run(until: Date().addingTimeInterval(0.30))
        XCTAssertEqual(stack.depth, 1)
        let expanded = menu.column.preferredContentSize.height
        render(false)
        XCTAssertLessThan(menu.column.preferredContentSize.height, expanded)
        XCTAssertTrue(menu.column.layoutIsValid)
        menu.rules.conditionRow.onSelect?()
        XCTAssertEqual(stack.depth, 1)
    }

    @MainActor
    func testSessionScopeOnlyAnimatesVisibleOverflow() throws {
        try prepareApp()
        let scope = SessionScopeView()
        scope.frame = NSRect(x: 0, y: 0, width: 200, height: 20)
        scope.update("访达", scroll: true)
        scope.menuOpen = true
        XCTAssertFalse(scope.isScrolling)
        let names = String(repeating: "访达、音乐、日历、", count: 5)
        scope.update(names, scroll: true)
        XCTAssertEqual(scope.isScrolling, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        scope.menuOpen = false
        XCTAssertFalse(scope.isScrolling)
        scope.menuOpen = true
        scope.update("较短的会话", scroll: true)
        XCTAssertFalse(scope.isScrolling)
        scope.update(names, scroll: false)
        XCTAssertFalse(scope.isScrolling)
    }

    @MainActor
    func testAppPopoverFiltersDraftAndReleasesItOnClose() throws {
        try prepareApp()
        let host = NSWindow(contentRect: NSRect(x: 80, y: 540, width: 50, height: 24),
                            styleMask: [.titled], backing: .buffered, defer: false)
        host.isReleasedWhenClosed = false
        host.orderFront(nil)
        let stack = MenuPopoverStack()
        defer { stack.close(); host.close() }
        let menu = StatusMenuContent(stack: stack)
        let targets = [ApplicationTarget(bundleID: "local.sample.alpha", name: "Sample Alpha"),
                       ApplicationTarget(bundleID: "local.sample.beta", name: "Sample Beta")]
        let config = WakeConfiguration(policy: .applications(targets))
        let presentation = SessionPresentation(session: nil, remaining: nil, runningCount: 0, configuration: config)
        menu.updateModel(presentation, enabled: true, allowsAutoLock: false, blackoutReady: true,
                         dark: false, guideComplete: true, loginEnabled: false, canManageLogin: true, checking: false)
        menu.render(enabled: true, waiting: true, configuration: config, allowsAutoLock: false, hotkey: nil)
        weak var draft: AppPickerView?
        var saved: [ApplicationTarget]?
        var compact = false
        menu.onAction = { action in
            guard case .chooseApps(let anchor) = action else { return }
            stack.showPicker(from: anchor, width: compact ? 10000 : 366) {
                let picker = AppPickerView(targets: targets, apply: { saved = $0; stack.close(from: 1) },
                                           cancel: { stack.close(from: 1) })
                draft = picker
                return MenuPopoverController(rows: [(nil, picker, picker.frame.height)], width: 366)
            }
        }
        stack.showRoot(menu.column, from: try XCTUnwrap(host.contentView))
        func openPicker() throws {
            menu.rules.conditionRow.onSelect?()
            menu.rules.appsRow.onHover?()
            XCTAssertTrue(compact ? stack.depth == 2 : (2...3).contains(stack.depth))
            let picker = try XCTUnwrap(draft)
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
            XCTAssertTrue(try XCTUnwrap(picker.window).makeFirstResponder(picker.search))
            picker.search.stringValue = "Sample Alpha"
            picker.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
            let table = try XCTUnwrap(descendants(picker).compactMap { $0 as? NSTableView }.first)
            XCTAssertEqual(table.numberOfRows, 1)
            let cell = try XCTUnwrap(table.view(atColumn: 0, row: 0, makeIfNecessary: true))
            let checkbox = try XCTUnwrap(cell.subviews.compactMap { $0 as? NSButton }.first)
            XCTAssertEqual(checkbox.state, .on)
            checkbox.performClick(nil)
            let apply = try XCTUnwrap(picker.subviews.compactMap { $0 as? NSButton }.first { $0.title == "应用" })
            XCTAssertTrue(apply.isEnabled, "The filtered-out second selection is still valid")
            picker.search.stringValue = "Sample Beta"
            picker.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
            func toggleBeta() throws {
                let row = try XCTUnwrap(table.view(atColumn: 0, row: 0, makeIfNecessary: true))
                let button = try XCTUnwrap(row.subviews.compactMap { $0 as? NSButton }.first)
                button.performClick(nil)
            }
            try toggleBeta()
            XCTAssertFalse(apply.isEnabled)
            try toggleBeta()
            XCTAssertTrue(apply.isEnabled)
        }
        func click(_ title: String) throws {
            let buttons = descendants(try XCTUnwrap(draft)).compactMap { $0 as? NSButton }
            try XCTUnwrap(buttons.first { $0.title == title }).performClick(nil)
            XCTAssertEqual(stack.depth, 1)
        }
        try autoreleasepool {
            try openPicker()
            try click("取消")
        }
        XCTAssertNil(saved)
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        XCTAssertNil(draft)
        compact = true
        try openPicker()
        try click("应用")
        XCTAssertEqual(saved, [targets[1]])
    }

    @MainActor
    func testAssistantRequiresTwoReleasesAndExplicitFinish() throws {
        try prepareApp()
        let keys = PracticeKeyboard()
        let preferences = DraftPreferences()
        let consent = BlackoutOnboardingState()
        consent.updateShortcutAvailability(true)
        var result: Bool?
        let guide = SetupAssistantController(consent: consent, hotkey: keys, preferences: preferences) { result = $0 }
        guide.show()
        defer { guide.close() }
        let window = try XCTUnwrap(guide.window)
        let ui = try XCTUnwrap(window.contentView as? SetupAssistantView)
        ui.next.performClick(nil)
        ui.next.performClick(nil)
        XCTAssertFalse(ui.next.isEnabled)
        for dark in [true, false, true, false, true, false] {
            keys.onPractice?()
            let displays = descendants(ui).compactMap { $0 as? PracticeDisplayView }
            XCTAssertEqual(displays.map { $0.simulatesBlackout }, [dark, dark])
            XCTAssertEqual(ui.next.isEnabled, !dark)
            XCTAssertEqual(consent.phase, dark ? .awaitingRestore : .restored)
            XCTAssertFalse(consent.canEnterBlackout)
        }
        ui.next.performClick(nil)
        ui.back.performClick(nil)
        XCTAssertTrue(ui.next.isEnabled)
        ui.next.performClick(nil)
        ui.next.performClick(nil)
        XCTAssertEqual(ui.next.title, "完成设置")
        XCTAssertEqual(preferences.saves, 0)
        XCTAssertFalse(consent.canEnterBlackout)
        ui.next.performClick(nil)
        XCTAssertEqual(result, true)
        XCTAssertEqual(preferences.saves, 1)
        XCTAssertTrue(consent.canEnterBlackout)
        XCTAssertNil(keys.onPractice)
        guide.show()
        XCTAssertFalse(consent.canEnterBlackout)
        ui.later.performClick(nil)
        XCTAssertEqual(result, false)
        XCTAssertTrue(consent.canEnterBlackout)
        XCTAssertEqual(preferences.saves, 1)
    }

    @MainActor
    private func descendants(_ view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap(descendants)
    }
}

