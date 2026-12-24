import AppKit

/// Keep the same pane and PTY objects attached as the grid changes.
final class TerminalGrid: NSView {
    static let limit = 10
    private(set) var panes: [Pane] = []
    private(set) var maximized: Pane?
    private let gap: CGFloat = 9
    private var rows: [[Pane]] = []
    private var rowFractions: [CGFloat] = []
    private var columnFractions: [[CGFloat]] = []
    private var dividers: [Divider] = []

    override var isFlipped: Bool { true }

    func append(_ pane: Pane) {
        precondition(panes.count < Self.limit)
        panes.append(pane)
        addSubview(pane)
        arrange()
    }

    func remove(_ pane: Pane) {
        panes.removeAll { $0 === pane }
        pane.removeFromSuperview()
        arrange()
    }

    func toggleSize(of pane: Pane) {
        maximized = maximized === pane ? nil : pane
        updateVisibility()
    }

    private func updateVisibility() {
        for pane in panes {
            pane.isHidden = maximized != nil && pane !== maximized
            pane.showRestore(pane === maximized)
        }
        dividers.forEach { $0.isHidden = maximized != nil }
        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    private func arrange() {
        maximized = nil
        dividers.forEach { $0.removeFromSuperview() }
        dividers.removeAll()
        rows.removeAll()
        columnFractions.removeAll()
        // Balance incomplete rows without leaving blank terminal slots.
        let count = panes.count
        let rowCount = count <= 2 ? 1 : (count <= 6 ? 2 : 3)
        rowFractions = Array(repeating: 1 / CGFloat(rowCount), count: rowCount)
        var offset = 0
        for row in 0..<rowCount {
            let n = count / rowCount + (row < count % rowCount ? 1 : 0)
            rows.append(Array(panes[offset..<(offset + n)]))
            offset += n
            columnFractions.append(Array(repeating: 1 / CGFloat(max(n, 1)), count: n))
            for col in 1..<max(n, 1) {
                addDivider(vertical: true) { [weak self] delta in
                    guard let self else { return }
                    let space = self.bounds.width - CGFloat(n - 1) * self.gap
                    Self.move(&self.columnFractions[row], at: col, delta: delta, space: space, minimum: 200)
                }
            }
            if row + 1 < rowCount {
                addDivider(vertical: false) { [weak self] delta in
                    guard let self else { return }
                    let space = self.bounds.height - CGFloat(rowCount - 1) * self.gap
                    Self.move(&self.rowFractions, at: row + 1, delta: delta, space: space, minimum: 130)
                }
            }
        }
        updateVisibility()
    }

    private func addDivider(vertical: Bool, move: @escaping (CGFloat) -> Void) {
        let divider = Divider(frame: .zero)
        divider.vertical = vertical
        divider.move = move
        dividers.append(divider)
        addSubview(divider)
    }

    private static func move(_ sizes: inout [CGFloat], at index: Int, delta: CGFloat,
                             space: CGFloat, minimum: CGFloat) {
        guard space > 0 else { return }
        let pair = sizes[index - 1] + sizes[index]
        let minShare = min(minimum / space, pair / 2)
        sizes[index - 1] = min(pair - minShare, max(minShare, sizes[index - 1] + delta / space))
        sizes[index] = pair - sizes[index - 1]
    }

    // Preserve divider ratios on window resize, reserving readable space per pane.
    private func lengths(_ fractions: [CGFloat], extent: CGFloat, minimum: CGFloat) -> [CGFloat] {
        let space = extent - CGFloat(fractions.count - 1) * gap
        let floor = min(minimum, space / CGFloat(fractions.count))
        let spare = max(0, space - floor * CGFloat(fractions.count))
        let weights = fractions.map { max(0, $0 * space - floor) }
        let sum = weights.reduce(0, +)
        return weights.map { floor + (sum > 0 ? spare * $0 / sum : 0) }
    }

    override func layout() {
        super.layout()
        guard !panes.isEmpty else { return }
        if let maximized {
            maximized.frame = bounds
            return
        }
        let heights = lengths(rowFractions, extent: bounds.height, minimum: 130)
        var y: CGFloat = 0
        var divider = dividers.makeIterator()
        for (row, cells) in rows.enumerated() {
            let widths = lengths(columnFractions[row], extent: bounds.width, minimum: 200)
            let bottom = (y + heights[row]).rounded()
            var x: CGFloat = 0
            for (col, pane) in cells.enumerated() {
                let right = (x + widths[col]).rounded()
                pane.frame = NSRect(x: x.rounded(), y: y.rounded(), width: right - x.rounded(), height: bottom - y.rounded())
                x += widths[col] + gap
                if col + 1 < cells.count {
                    divider.next()?.frame = NSRect(x: right, y: y.rounded(), width: gap, height: pane.frame.height)
                }
            }
            y += heights[row] + gap
            if row + 1 < rows.count {
                divider.next()?.frame = NSRect(x: 0, y: bottom, width: bounds.width, height: gap)
            }
        }
    }
}

private final class Divider: NSView {
    var vertical = true
    var move: ((CGFloat) -> Void)?
    private var previous = NSPoint.zero

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: vertical ? .resizeLeftRight : .resizeUpDown)
    }

    override func mouseDown(with event: NSEvent) { previous = event.locationInWindow }

    override func mouseDragged(with event: NSEvent) {
        let point = event.locationInWindow
        move?(vertical ? point.x - previous.x : previous.y - point.y)
        previous = point
        superview?.needsLayout = true
    }
}
