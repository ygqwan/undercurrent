import AppKit

@MainActor
protocol MenuHoverRow: NSView {
    func clearHover()
}

extension MenuHoverRow {
    func claimHover() {
        // Rule rows are nested inside the editor, system actions are direct children.
        var ancestor = superview
        while let view = ancestor {
            if let column = view as? MenuColumnView {
                column.enter(self)
                return
            }
            ancestor = view.superview
        }
    }
}

private final class MenuColumnView: NSVisualEffectView {
    let rows: [(NSMenuItem?, NSView, CGFloat)]
    var onPointerEntered: (() -> Void)?
    var onPointerExited: (() -> Void)?
    weak var hoveredRow: (any MenuHoverRow)?
    var onRowEntered: ((NSView) -> Void)?

    func enter(_ row: any MenuHoverRow) {
        // A new enter can arrive before the previous exit.
        if hoveredRow !== row {
            hoveredRow?.clearHover()
            hoveredRow = row
        }
        onRowEntered?(row)
    }

    private var pointerTracking: NSTrackingArea?
    override var isFlipped: Bool { true }
    init(rows: [(NSMenuItem?, NSView, CGFloat)]) {
        self.rows = rows
        super.init(frame: NSRect(x: 0, y: 0, width: 372, height: 600))
        material = .menu
        blendingMode = .withinWindow
        state = .active
        rows.forEach { addSubview($0.1) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard pointerTracking == nil else { return }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        pointerTracking = area
    }
    override func mouseEntered(with event: NSEvent) { onPointerEntered?() }
    override func mouseExited(with event: NSEvent) { onPointerExited?() }
    override func layout() {
        super.layout()
        var y: CGFloat = 8
        for (item, row, height) in rows {
            let hidden = item?.isHidden == true
            if row.isHidden != hidden { row.isHidden = hidden }
            if row.isHidden { continue }
            let rowHeight = (row as? WakePanelMenuView)?.preferredHeight ?? height
            let frame = NSRect(x: 6, y: y, width: bounds.width - 12, height: rowHeight)
            if row.frame != frame { row.frame = frame; row.needsLayout = true }
            if row.needsLayout { row.layoutSubtreeIfNeeded() }
            y += rowHeight
        }
    }
}

final class MenuPopoverController: NSViewController {
    var onPointerEntered: (() -> Void)?
    var onPointerExited: (() -> Void)?
    var onRowEntered: ((NSView) -> Void)?
    func resetHover() {
        guard isViewLoaded, let column = view as? MenuColumnView else { return }
        column.hoveredRow?.clearHover()
        column.hoveredRow = nil
    }
    private let rows: [(NSMenuItem?, NSView, CGFloat)]
    private let width: CGFloat
    private var renderedHeights: [CGFloat]?
    private(set) var layoutPasses = 0
    init(rows: [(NSMenuItem?, NSView, CGFloat)], width: CGFloat = 372) { self.rows = rows; self.width = width; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func loadView() {
        let column = MenuColumnView(rows: rows)
        column.onPointerEntered = { [weak self] in self?.onPointerEntered?() }
        column.onPointerExited = { [weak self] in self?.onPointerExited?() }
        column.onRowEntered = { [weak self] in self?.onRowEntered?($0) }
        view = column
        renderedHeights = nil
        updateVisibility()
    }
    func updateVisibility() {
        let heights = rows.map { item, row, height in
            item?.isHidden == true ? 0 : (row as? WakePanelMenuView)?.preferredHeight ?? height
        }
        guard renderedHeights != heights else { return }
        renderedHeights = heights
        let height = heights.reduce(CGFloat(16), +)
        let size = NSSize(width: width, height: height)
        preferredContentSize = size
        if isViewLoaded {
            // A shown popover derives contentSize from this frame. Resizing it first
            // masks the change and leaves the window at its previous height.
            if view.window == nil, view.frame.size != size { view.setFrameSize(size) }
            view.needsLayout = true
            view.layoutSubtreeIfNeeded()
            layoutPasses += 1
        }
    }
    var layoutIsValid: Bool {
        guard isViewLoaded else { return true }
        let visible = rows.filter { $0.0?.isHidden != true }.map { $0.1 }
        return MenuLayout.verticalRowsFit(visible, in: view)
            && visible.compactMap { $0 as? WakePanelMenuView }.allSatisfy { $0.layoutIsValid }
    }
}
