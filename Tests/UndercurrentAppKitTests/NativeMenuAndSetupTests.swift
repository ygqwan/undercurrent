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
    var current = SetupPreferences(configuration: .init(), launchAtLogin: false)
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
    func testRecorderShowsPrivacyTipBelowShortcut() throws {
        try prepareApp()
        let recorder = ShortcutRecorder(current: .standard)
        let labels = recorder.subviews.compactMap { $0 as? NSTextField }
        let tip = try XCTUnwrap(labels.first { $0.stringValue.contains("黑屏隐私保护") })
        let heading = try XCTUnwrap(labels.first { $0.stringValue.contains("继续工作") })
        let first = try XCTUnwrap(labels.first { $0.stringValue.contains("按一次快捷键") })
        XCTAssertLessThan(tip.frame.maxY, first.frame.minY)
        XCTAssertLessThan(first.frame.maxY, heading.frame.minY)
        XCTAssertEqual(first.frame.minX, tip.frame.minX)
        XCTAssertFalse(labels.contains { $0.stringValue.contains("防休眠") })
        let buttons = recorder.subviews.compactMap { $0 as? NSButton }
        XCTAssertEqual(buttons.map(\.title), ["恢复默认", "取消", "保存"])
        XCTAssertEqual(Set(buttons.map { $0.frame.midY }).count, 1)
        XCTAssertTrue(buttons.allSatisfy { $0.frame.maxY < tip.frame.minY })
        XCTAssertLessThan(heading.frame.maxY, recorder.hint.frame.minY)
        let cell = try XCTUnwrap(tip.cell)
        let bounds = NSRect(x: 0, y: 0, width: tip.frame.width, height: 500)
        XCTAssertGreaterThanOrEqual(tip.frame.height, cell.cellSize(forBounds: bounds).height)
    }

    @MainActor
    func testRecorderRequiresValidKeysAndKeepsNamedKeyTogether() throws {
        try prepareApp()
        let recorder = ShortcutRecorder(current: .standard)
        XCTAssertEqual(Shortcut.standard.keycaps, ["⌃", "⌥", "Q"])
        XCTAssertFalse(recorder.save.isEnabled)
        func key(_ modifiers: NSEvent.ModifierFlags) throws -> NSEvent {
            try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                timestamp: 0, windowNumber: 0, context: nil, characters: "x",
                charactersIgnoringModifiers: "x", isARepeat: false, keyCode: 121))
        }
        recorder.capture(try key([.control, .option, .shift, .command]))
        XCTAssertEqual(recorder.candidate?.keycaps, ["⌃", "⌥", "⇧", "⌘", "Page Down"])
        XCTAssertTrue(recorder.save.isEnabled)
        recorder.capture(try key([]))
        XCTAssertNil(recorder.candidate)
        XCTAssertFalse(recorder.save.isEnabled)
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
    func testPrivacyHelpDismissesWithoutClosingMenu() throws {
        try prepareApp()
        let menu = StatusMenuContent(stack: MenuPopoverStack())
        let root = menu.column.view
        let window = NSPanel(contentRect: root.bounds, styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        window.contentView = root
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        root.layoutSubtreeIfNeeded()
        let help = try XCTUnwrap(descendants(root).compactMap { $0 as? MenuHelpButton }
            .first { $0.helpText.contains("隐私保护") })
        let previous = Set(NSApp.windows.filter(\.isVisible))
        help.performClick(nil)
        let panel = try XCTUnwrap(NSApp.windows.first { $0.isVisible && !previous.contains($0) && $0.ignoresMouseEvents })
        XCTAssertTrue(window.isVisible)
        menu.hideHelp()
        XCTAssertFalse(panel.isVisible)
        XCTAssertTrue(window.isVisible)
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
        func render(_ enabled: Bool) {
            menu.updateModel(lock: .init(configuration: .init(), enabled: false), sleep: .init(configuration: configuration, enabled: enabled), blackoutReady: false,
                             dark: false, guideComplete: true, loginEnabled: false, canManageLogin: true)
            menu.render(hotkey: nil)
            menu.lock.render(remaining: nil)
            menu.sleep.render(remaining: nil)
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
        func render(_ enabled: Bool) {
            menu.updateModel(lock: .init(configuration: .init(), enabled: false), sleep: .init(configuration: configuration, enabled: enabled), blackoutReady: false,
                             dark: false, guideComplete: false, loginEnabled: false, canManageLogin: true)
            menu.render(hotkey: nil)
            menu.lock.render(remaining: nil)
            menu.sleep.render(remaining: nil)
            stack.updateRootSize()
        }
        render(true)
        stack.showRoot(menu.column, from: anchor)
        XCTAssertEqual(stack.depth, 1)
        menu.sleep.rules.conditionRow.onSelect?()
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
        menu.onAction = { if case .configure(.sleep, let value) = $0 { selected = value } }
        try XCTUnwrap(visibleRow("8 小时")).onSelect?()
        XCTAssertEqual(stack.depth, 1)
        XCTAssertEqual(selected?.durationChoice, .init(value: 8, unit: .hours))
        let row = menu.sleep.rules.conditionRow
        let entered = try XCTUnwrap(NSEvent.enterExitEvent(with: .mouseEntered, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: row.window!.windowNumber, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
        // Sweep across nested and direct siblings before their exit events arrive.
        let lock = menu.lock.rules.conditionRow
        let about = try XCTUnwrap(visibleRow("关于"))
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
        XCTAssertEqual(menu.column.preferredContentSize.width, 288)
        XCTAssertEqual(menu.column.preferredContentSize.height, expanded)
        XCTAssertTrue(menu.column.layoutIsValid)
        menu.sleep.rules.conditionRow.onSelect?()
        XCTAssertEqual(stack.depth, 2)
    }

    @MainActor
    func testProtectedMenuHidesShortcutAndDisablesRecovery() throws {
        try prepareApp()
        let menu = StatusMenuContent(stack: MenuPopoverStack())
        let config = WakeConfiguration(policy: .duration(seconds: 300, label: "5 分钟"))
        let value = ProtectionState(configuration: config, enabled: false)
        menu.updateModel(lock: value, sleep: value, blackoutReady: true, dark: true, guideComplete: true,
                         loginEnabled: false, canManageLogin: true, privacyEnabled: true, phase: .monitoring)
        menu.render(hotkey: nil)
        XCTAssertFalse(menu.screen.helpText.contains("⌃⌥Q"))
        XCTAssertFalse(menu.tree.items[0].isEnabled)
        let privacy = try XCTUnwrap(menu.tree.items.first { $0.title.contains("隐私保护") })
        XCTAssertEqual(privacy.title, "黑屏隐私保护")
        XCTAssertEqual(privacy.state, .on)
        XCTAssertFalse(privacy.isEnabled)
        let labels = descendants(menu.column.view).compactMap { ($0 as? NSTextField)?.stringValue }
        XCTAssertFalse(labels.contains("⌃⌥Q"))
        XCTAssertTrue(labels.contains("请用快捷键恢复"))
    }

    @MainActor
    func testCompactMenuAlignmentAndToggleRouting() throws {
        try prepareApp()
        let menu = StatusMenuContent(stack: MenuPopoverStack())
        let choice = DurationChoice(value: 30, unit: .minutes)
        let rule = WakeConfiguration(policy: .duration(seconds: choice.seconds, label: choice.label), durationChoice: choice)
        menu.updateModel(lock: .init(configuration: rule, enabled: false),
                         sleep: .init(configuration: .init(policy: .duration(seconds: 18000, label: "5 小时")), enabled: true),
                         blackoutReady: true, dark: false, guideComplete: true, loginEnabled: true, canManageLogin: true)
        menu.render(hotkey: nil)
        menu.lock.render(remaining: nil)
        menu.sleep.render(remaining: 17700)
        let root = menu.column.view
        root.layoutSubtreeIfNeeded()
        XCTAssertEqual(root.frame.size, NSSize(width: 288, height: 382))
        XCTAssertEqual(menu.lock.detail, "开启后持续 30 分钟")
        XCTAssertEqual(menu.sleep.detail, "剩余 4 小时 55 分钟")
        let controls = descendants(root).compactMap { $0 as? MenuToggleSwitch }
        XCTAssertEqual(controls.count, 4)
        let help = try XCTUnwrap(descendants(root).compactMap { $0 as? MenuHelpButton }
            .first { $0.helpText.contains("隐私保护无法替代系统锁屏") })
        XCTAssertTrue(help.helpText.contains("检测到非快捷键亮屏时"))
        let row = try XCTUnwrap(help.superview as? WakeSwitchMenuView)
        let privacySwitch = try XCTUnwrap(controls.first { $0.superview === row })
        XCTAssertNil(privacySwitch.toolTip)
        let title = try XCTUnwrap(row.subviews.compactMap { $0 as? NSTextField }.first)
        let shortcut = try XCTUnwrap(descendants(root).compactMap { $0 as? NSTextField }
            .first { $0.stringValue == "设置黑屏快捷键" })
        XCTAssertEqual(title.font, shortcut.font)
        XCTAssertEqual(title.textColor, shortcut.textColor)
        XCTAssertEqual(title.convert(title.bounds, to: root).minX, shortcut.convert(shortcut.bounds, to: root).minX)
        XCTAssertEqual(help.frame.midY, title.frame.midY, accuracy: 0.5)
        XCTAssertGreaterThan(help.frame.minX, title.frame.maxX)
        XCTAssertLessThan(help.frame.maxX, privacySwitch.track.minX)
        let point = help.convert(NSPoint(x: help.bounds.midX, y: help.bounds.midY), to: row.superview)
        XCTAssertTrue(row.hitTest(point) === help)
        var privacyChanges: [Bool] = []
        menu.onAction = { if case .privacy(let enabled) = $0 { privacyChanges.append(enabled) } }
        help.performClick(nil)
        XCTAssertTrue(privacyChanges.isEmpty)
        privacySwitch.performClick(nil)
        privacySwitch.performClick(nil)
        XCTAssertEqual(privacyChanges, [true, false])
        for control in controls {
            XCTAssertEqual(control.track.size, NSSize(width: 28, height: 16))
            XCTAssertEqual(control.convert(control.track, to: root).maxX, 268)
        }
        for row in [menu.lock.rules.conditionRow, menu.sleep.rules.conditionRow] {
            row.submenuOpen = true
            let label = try XCTUnwrap(row.subviews.compactMap { $0 as? NSTextField }.first)
            let arrow = try XCTUnwrap(row.subviews.compactMap { $0 as? NSImageView }.first { !$0.isHidden })
            XCTAssertEqual(label.frame.midY, row.bounds.midY, accuracy: 0.5)
            XCTAssertEqual(arrow.frame.midY, row.bounds.midY)
            row.submenuOpen = false
        }
        let labels = descendants(root).compactMap { $0 as? NSTextField }
        for name in ["关闭所有屏幕", "防止自动锁屏", "防止电脑自动休眠", menu.lock.detail, menu.sleep.detail, "开机自启动"] {
            let label = try XCTUnwrap(labels.first { $0.stringValue == name })
            XCTAssertEqual(label.convert(label.bounds, to: root).minX, 50)
            XCTAssertGreaterThanOrEqual(label.frame.width, label.intrinsicContentSize.width)
        }
        var actions = 0
        menu.onAction = { if case .setEnabled(.lock, true) = $0 { actions += 1 } }
        try XCTUnwrap(controls.first { $0.superview === menu.lock.control }).performClick(nil)
        XCTAssertEqual(actions, 1)
        XCTAssertTrue(menu.sleep.control.renderedEnabled)
    }

    func testWakeReplacesBothAssertionsIndependentlyAndKeepsOldOnFailure() throws {
        final class Service: WakeAssertionService {
            var active: [UInt32: WakeAssertionKind] = [:]
            var next: UInt32 = 0
            var failSystem = false
            func acquire(_ kind: WakeAssertionKind) throws -> UInt32 {
                if failSystem && kind == .systemIdleSleep { throw SessionError.configurationDisabled }
                next += 1
                active[next] = kind
                return next
            }
            func release(_ id: UInt32) { active[id] = nil }
        }
        let service = Service()
        func session(_ kind: WakeAssertionKind) -> WakeSessionController {
            WakeSessionController(manager: SessionManager(
                wake: WakeController(kind, service: service), applicationIsRunning: { _ in false }))
        }
        let sleep = session(.systemIdleSleep)
        let lock = session(.displayIdleSleep)
        try sleep.setEnabled(true)
        try lock.setEnabled(true)
        try sleep.checkConditions(afterWake: true)
        try lock.checkConditions(afterWake: true)
        XCTAssertEqual(service.active, [3: .systemIdleSleep, 4: .displayIdleSleep])
        service.failSystem = true
        XCTAssertThrowsError(try sleep.checkConditions(afterWake: true))
        try lock.checkConditions(afterWake: true)
        XCTAssertEqual(service.active, [3: .systemIdleSleep, 5: .displayIdleSleep])
        XCTAssertTrue(sleep.isEnabled && lock.isEnabled)
    }

    func testIndependentProtectionAssertions() throws {
        final class Service: WakeAssertionService {
            var active = Set<UInt32>()
            func acquire(_ kind: WakeAssertionKind) throws -> UInt32 {
                let id: UInt32 = kind == .systemIdleSleep ? 1 : 2
                active.insert(id)
                return id
            }
            func release(_ id: UInt32) { active.remove(id) }
        }
        let service = Service()
        let sleep = WakeController(.systemIdleSleep, service: service)
        let lock = WakeController(.displayIdleSleep, service: service)
        final class Clock: SessionClock {
            let now = Date()
            var elapsedTime: TimeInterval = 0
        }
        let clock = Clock()
        func controller(_ wake: WakeController) -> WakeSessionController {
            WakeSessionController(manager: SessionManager(wake: wake, clock: clock, applicationIsRunning: { _ in false }))
        }
        let sleepSession = controller(sleep)
        let lockSession = controller(lock)
        var saved: WakeConfiguration?
        lockSession.onConfigurationChanged = { saved = $0 }
        try sleepSession.start(.init(policy: .duration(seconds: 300, label: "5 分钟")))
        let deadline = sleepSession.manager.active?.deadline
        try lockSession.selectRule(.init(policy: .duration(seconds: 60, label: "1 分钟")))
        XCTAssertEqual(saved, lockSession.configuration)
        XCTAssertEqual(service.active, [1])
        try lockSession.setEnabled(true)
        XCTAssertEqual(service.active, [1, 2])
        clock.elapsedTime = 60
        try lockSession.checkConditions()
        XCTAssertEqual(service.active, [1])
        XCTAssertEqual(sleepSession.manager.active?.deadline, deadline)
        try lockSession.setEnabled(true)
        try sleepSession.setEnabled(false)
        XCTAssertEqual(service.active, [2])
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
        menu.updateModel(lock: .init(configuration: .init(), enabled: false), sleep: .init(configuration: config, enabled: true, waiting: true), blackoutReady: true,
                         dark: false, guideComplete: true, loginEnabled: false, canManageLogin: true)
        menu.render(hotkey: nil)
        menu.lock.render(remaining: nil)
        menu.sleep.render(remaining: nil)
        weak var draft: AppPickerView?
        var saved: [ApplicationTarget]?
        var compact = false
        menu.onAction = { action in
            guard case .chooseApps(.sleep, let anchor) = action else { return }
            stack.showPicker(from: anchor, width: compact ? 10000 : 366) {
                let picker = AppPickerView(targets: targets, apply: { saved = $0; stack.close(from: 1) },
                                           cancel: { stack.close(from: 1) })
                draft = picker
                return MenuPopoverController(rows: [(nil, picker, picker.frame.height)], width: 366)
            }
        }
        stack.showRoot(menu.column, from: try XCTUnwrap(host.contentView))
        func openPicker() throws {
            menu.sleep.rules.conditionRow.onSelect?()
            menu.sleep.rules.appsRow.onHover?()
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

