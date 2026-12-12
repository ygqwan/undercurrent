import AppKit

final class AboutWindowController: NSWindowController, NSWindowDelegate {
    private let accumulatedDuration: () -> Double
    private let blackoutCount: () -> Int
    private let updater: UpdateChecker
    private let showSetup: () -> Void
    private let updateStatus = NSTextField(labelWithString: "")
    private let progress = NSProgressIndicator()
    private let updatesButton = NSButton(title: "检查更新", target: nil, action: nil)
    private let usage = NSTextField(labelWithString: "")
    private let blackoutUsage = NSTextField(labelWithString: "")
    private var timer: DispatchSourceTimer?
    init(accumulatedDuration: @escaping () -> Double, blackoutCount: @escaping () -> Int,
         updater: UpdateChecker, showSetup: @escaping () -> Void) {
        self.showSetup = showSetup
        self.accumulatedDuration = accumulatedDuration
        self.blackoutCount = blackoutCount
        self.updater = updater
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 490),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init(window: window)
        window.title = "关于 " + AppMetadata.name
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        buildContent()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func show() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        refresh()
        if timer == nil {
            let timer = DispatchSource.makeTimerSource(queue: .main)
            timer.schedule(deadline: .now() + 30, repeating: 30, leeway: .seconds(2))
            timer.setEventHandler { [weak self] in self?.refresh() }
            timer.resume()
            self.timer = timer
        }
    }
    private func buildContent() {
        guard let content = window?.contentView else { return }
        let icon = NSImageView()
        icon.image = AppMetadata.appIcon ?? NSImage(systemSymbolName: "display", accessibilityDescription: AppMetadata.name)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.widthAnchor.constraint(equalToConstant: 112).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 112).isActive = true
        let name = NSTextField(labelWithString: AppMetadata.name)
        name.font = .systemFont(ofSize: 29, weight: .bold)
        let version = NSTextField(labelWithString: "版本：" + AppMetadata.version)
        version.textColor = .secondaryLabelColor
        let description = NSTextField(wrappingLabelWithString: """
            undercurrent 意为「暗流」。屏幕暗下来，Agent 在后台静静工作。
            开启黑屏和防休眠后，Mac 保持唤醒。已获授权的 Agent 仍可通过
            Computer Use 技能截屏查看桌面、点击按钮、输入文字。
            """)
        description.font = .systemFont(ofSize: 15)
        let details = NSStackView(views: [name, version, description])
        details.orientation = .vertical
        details.alignment = .leading
        details.spacing = 10
        let header = NSStackView(views: [icon, details])
        header.orientation = .horizontal
        header.spacing = 24
        let separator = NSBox()
        separator.boxType = .separator
        usage.font = .systemFont(ofSize: 17, weight: .medium)
        blackoutUsage.font = .systemFont(ofSize: 17, weight: .medium)
        updateStatus.textColor = .secondaryLabelColor
        updateStatus.alignment = .center
        updateStatus.lineBreakMode = .byTruncatingTail
        progress.isIndeterminate = false
        progress.maxValue = 100
        progress.widthAnchor.constraint(equalToConstant: 420).isActive = true
        updateStatus.widthAnchor.constraint(equalToConstant: 580).isActive = true
        let open = NSButton(title: "打开 GitHub", target: self, action: #selector(openGitHub))
        let close = NSButton(title: "关闭", target: self, action: #selector(closeWindow))
        close.keyEquivalent = "\u{1b}"
        updatesButton.target = self
        updatesButton.action = #selector(checkUpdates)
        let guide = NSButton(title: "新人引导…", target: self, action: #selector(openSetup))
        let buttons = NSStackView(views: [guide, updatesButton, open, close])
        buttons.spacing = 16
        let stack = NSStackView(views: [header, separator, blackoutUsage, usage, updateStatus, progress, buttons])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 28),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -28),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 24),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -20),
            header.widthAnchor.constraint(equalTo: stack.widthAnchor),
            separator.widthAnchor.constraint(equalTo: stack.widthAnchor),
            description.widthAnchor.constraint(equalTo: details.widthAnchor)
        ])
    }
    private func refresh() {
        let minutes = Int(max(0, accumulatedDuration()) / 60)
        let text = "累计防休眠：\(minutes / 1440) 天 \(minutes / 60 % 24) 小时 \(minutes % 60) 分钟"
        if usage.stringValue != text { usage.stringValue = text }
        blackoutUsage.stringValue = "累计黑屏次数：\(max(0, blackoutCount())) 次"
        refreshUpdate()
    }

    func refreshUpdate() {
        guard window?.isVisible == true else { return }
        let state = updater.state
        updatesButton.title = state.actionTitle ?? "正在验证…"
        updatesButton.isEnabled = state.actionTitle != nil
        updateStatus.stringValue = state.message
        updateStatus.isHidden = state.message.isEmpty
        progress.isHidden = state.percentage == nil
        progress.doubleValue = Double(state.percentage ?? 0)
    }
    @objc private func openSetup() { close(); showSetup() }
    @objc private func openGitHub() { NSWorkspace.shared.open(AppMetadata.github) }
    @objc private func closeWindow() { close() }
    @objc private func checkUpdates() { updater.performAction() }
    func windowWillClose(_ notification: Notification) { timer?.cancel(); timer = nil }
    deinit { timer?.cancel() }
}
