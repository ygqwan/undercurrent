import AppKit

enum SetupStep: Int, CaseIterable {
    case welcome, shortcut, practice, preferences, review
    var name: String { ["欢迎", "黑屏快捷键", "恢复练习", "休眠偏好", "完成"][rawValue] }
}

final class SetupAssistantView: NSView {
    let back = NSButton(title: "上一步", target: nil, action: nil)
    let next = NSButton(title: "下一步", target: nil, action: nil)
    let later = NSButton(title: "稍后设置", target: nil, action: nil)
    let errorMessage = NSTextField(wrappingLabelWithString: "")
    let page = NSStackView()
    private let sidebar = NSVisualEffectView()
    private let steps = NSStackView()

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 800, height: 496))
        sidebar.material = .sidebar
        sidebar.state = .active
        let icon = NSImageView()
        icon.image = AppMetadata.appIcon
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.widthAnchor.constraint(equalToConstant: 30).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 30).isActive = true
        let brand = NSStackView(views: [icon, Self.text(AppMetadata.name, size: 14, weight: .semibold)])
        steps.orientation = .vertical
        steps.alignment = .leading
        steps.spacing = 5
        let navigation = NSStackView(views: [brand, steps])
        navigation.orientation = .vertical
        navigation.alignment = .leading
        navigation.spacing = 28
        sidebar.addSubview(navigation)
        let footer = NSStackView(views: [later, NSView(), back, next])
        footer.spacing = 10
        next.keyEquivalent = "\r"
        page.orientation = .vertical
        page.alignment = .leading
        page.spacing = 16
        let line = NSBox()
        line.boxType = .separator
        [sidebar, page, errorMessage, line, footer].forEach(addSubview)
        [sidebar, navigation, page, errorMessage, line, footer].forEach { $0.translatesAutoresizingMaskIntoConstraints = false }
        errorMessage.textColor = .systemRed
        NSLayoutConstraint.activate([
            sidebar.leadingAnchor.constraint(equalTo: leadingAnchor), sidebar.topAnchor.constraint(equalTo: topAnchor),
            sidebar.bottomAnchor.constraint(equalTo: bottomAnchor), sidebar.widthAnchor.constraint(equalToConstant: 178),
            navigation.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 18),
            navigation.topAnchor.constraint(equalTo: sidebar.topAnchor, constant: 22),
            page.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: 30),
            page.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -30),
            page.topAnchor.constraint(equalTo: topAnchor, constant: 26),
            errorMessage.topAnchor.constraint(greaterThanOrEqualTo: page.bottomAnchor, constant: 8),
            errorMessage.leadingAnchor.constraint(equalTo: page.leadingAnchor), errorMessage.trailingAnchor.constraint(equalTo: page.trailingAnchor),
            errorMessage.bottomAnchor.constraint(equalTo: line.topAnchor, constant: -10),
            line.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor), line.trailingAnchor.constraint(equalTo: trailingAnchor),
            line.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -12),
            footer.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: 18),
            footer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18), footer.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14)
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    func begin(_ step: SetupStep, title: String, instruction: String) {
        for view in page.arrangedSubviews { view.removeFromSuperview() }
        for view in steps.arrangedSubviews { view.removeFromSuperview() }
        for item in SetupStep.allCases {
            let selected = item == step
            let done = item.rawValue < step.rawValue
            let symbol = done ? "checkmark.circle.fill" : String(item.rawValue + 1) + (selected ? ".circle.fill" : ".circle")
            let badge = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage())
            badge.contentTintColor = selected ? .controlAccentColor : (done ? .systemGreen : .tertiaryLabelColor)
            let label = Self.text(item.name, size: 13, weight: selected ? .semibold : .regular)
            label.textColor = selected ? .labelColor : .secondaryLabelColor
            let row = NSStackView(views: [badge, label, NSView()])
            row.spacing = 8
            row.edgeInsets = NSEdgeInsets(top: 4, left: 8, bottom: 4, right: 8)
            row.wantsLayer = true
            row.layer?.cornerRadius = 6
            if selected { row.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.12).cgColor }
            row.heightAnchor.constraint(equalToConstant: 31).isActive = true
            row.widthAnchor.constraint(equalToConstant: 143).isActive = true
            steps.addArrangedSubview(row)
        }
        add(Self.text("第 " + String(step.rawValue + 1) + " 步，共 5 步", size: 12, secondary: true))
        add(Self.text(title, size: 25, weight: .semibold))
        add(Self.text(instruction, size: 14, secondary: true))
        back.isEnabled = step != .welcome
        next.title = step == .review ? "完成设置" : "下一步"
        later.isHidden = step == .review
        errorMessage.stringValue = ""
    }

    func add(_ view: NSView, fullWidth: Bool = true) {
        page.addArrangedSubview(view)
        if fullWidth { view.widthAnchor.constraint(equalTo: page.widthAnchor).isActive = true }
    }

    static func text(_ value: String, size: CGFloat, weight: NSFont.Weight = .regular, secondary: Bool = false) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: value)
        field.font = .systemFont(ofSize: size, weight: weight)
        field.textColor = secondary ? .secondaryLabelColor : .labelColor
        field.setContentCompressionResistancePriority(.required, for: .vertical)
        return field
    }

    static func featureCard(symbol: String, title: String, description: String) -> NSView {
        let icon = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage())
        icon.contentTintColor = .controlAccentColor
        icon.symbolConfiguration = .init(pointSize: 19, weight: .regular)
        let detail = text(description, size: 13, secondary: true)
        let stack = NSStackView(views: [icon, text(title, size: 15, weight: .semibold), detail])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 15, left: 14, bottom: 15, right: 14)
        detail.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -28).isActive = true
        stack.wantsLayer = true
        stack.layer?.cornerRadius = 9
        stack.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        stack.layer?.borderWidth = 1
        stack.layer?.borderColor = NSColor.separatorColor.cgColor
        return stack
    }

    static func settingsRow(_ title: String, control: NSView) -> NSStackView {
        let row = NSStackView(views: [text(title, size: 14), NSView(), control])
        row.spacing = 8
        return row
    }
}

