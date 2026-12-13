import CoreGraphics

struct PanelLayout {
    static let cardSize = CGSize(width: 232, height: 154)

    let size: CGSize
    let visible: Range<Int>
    let totalRows: Int
    let firstRow: Int
    let visibleRowCount: Int
    var hasHiddenRows: Bool { visibleRowCount < totalRows }
    private let frames: [CGRect]

    init?(count: Int, selected: Int, available: CGSize) {
        guard selected >= 0, selected < count else { return nil }
        let padding: CGFloat = 10
        let width = floor(available.width * 0.90) - 2 * padding
        let height = floor(available.height * 0.82) - 2 * padding
        guard width.isFinite, height.isFinite, width > 0, height > 0 else { return nil }

        // Shrink only when the screen cannot fit even one full-size tile.
        let card = Self.cardSize
        let scale = min(1, width / card.width, height / card.height)
        let tile = CGSize(width: floor(card.width * scale), height: floor(card.height * scale))
        guard tile.width > 0, tile.height > 0 else { return nil }
        // Keep short lists compact. Longer lists can use two more columns on wide screens.
        let maxColumns = Int(min(count <= 12 ? 6 : 8, width / tile.width))
        let totalRows = (count - 1) / maxColumns + 1
        guard count <= Int.max / totalRows else { return nil }
        let rows = Int(min(CGFloat(totalRows), height / tile.height))

        // Round each row boundary up, spreading shorter rows across the whole list.
        func start(of row: Int) -> Int {
            row == 0 ? 0 : (row * count - 1) / totalRows + 1
        }
        let selectedRow = selected * totalRows / count
        let firstRow = min(totalRows - rows, max(0, selectedRow - (rows - 1) / 2))
        self.firstRow = firstRow
        self.totalRows = totalRows
        visibleRowCount = rows
        visible = start(of: firstRow)..<start(of: firstRow + rows)
        size = CGSize(width: CGFloat(start(of: 1)) * tile.width + 2 * padding,
                      height: CGFloat(rows) * tile.height + 2 * padding)

        var frames: [CGRect] = []
        for row in 0..<rows {
            let items = start(of: firstRow + row + 1) - start(of: firstRow + row)
            let left = (size.width - CGFloat(items) * tile.width) / 2
            let y = padding + CGFloat(rows - 1 - row) * tile.height
            for column in 0..<items {
                let x = left + CGFloat(column) * tile.width
                frames.append(CGRect(origin: CGPoint(x: x, y: y), size: tile))
            }
        }
        self.frames = frames
    }

    func frame(for index: Int) -> CGRect {
        guard visible.contains(index) else { return .zero }
        return frames[index - visible.lowerBound]
    }
}
