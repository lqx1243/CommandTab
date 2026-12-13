import CoreGraphics
import Testing
@testable import CommandTab

private let laptop = CGSize(width: 1470, height: 835)

@Test func nineCardsUseFiveThenFourCenteredFromTheTop() throws {
    let layout = try #require(PanelLayout(count: 9, selected: 5, available: laptop))
    #expect(layout.size == CGSize(width: 1180, height: 328))
    #expect(layout.visible == 0..<9)
    #expect(layout.visibleRowCount == 2)
    #expect(!layout.hasHiddenRows)
    #expect(layout.frame(for: 0) == CGRect(x: 10, y: 164, width: 232, height: 154))
    #expect(layout.frame(for: 4).maxX == layout.size.width - 10)
    #expect(layout.frame(for: 5).origin == CGPoint(x: 126, y: 10))
    #expect(layout.frame(for: 8).maxX == layout.size.width - 126)
}

@Test func unevenRowsDifferByAtMostOneCard() throws {
    let layout = try #require(PanelLayout(count: 17, selected: 16, available: laptop))
    let starts = layout.visible.filter { layout.frame(for: $0).minX < 232 }
    #expect(starts == [0, 5, 9, 13])
    #expect(layout.frame(for: 16).minY == 10)
}

@Test func scrollingKeepsWholeRowsAndGlobalIndices() throws {
    let compact = CGSize(width: 824, height: 480)
    let top = try #require(PanelLayout(count: 11, selected: 0, available: compact))
    let bottom = try #require(PanelLayout(count: 11, selected: 10, available: compact))
    #expect(top.visible == 0..<6)
    #expect(bottom.visible == 6..<11)
    #expect(top.size == bottom.size)
    #expect(bottom.frame(for: 5) == .zero)
    #expect(bottom.frame(for: 6).origin == CGPoint(x: 10, y: 164))
    #expect(bottom.frame(for: 9).origin == CGPoint(x: 126, y: 10))
}

@Test func tallScreenFitsSixFullRowsAndBalancesTheFirstAndLastPages() throws {
    let tall = CGSize(width: 1600, height: 1300)
    let full = try #require(PanelLayout(count: 36, selected: 35, available: tall))
    #expect(full.visible == 0..<36)
    #expect(!full.hasHiddenRows)
    #expect(full.visibleRowCount == 6)
    #expect(full.frame(for: 35).size == PanelLayout.cardSize)

    let top = try #require(PanelLayout(count: 397, selected: 0, available: tall))
    let bottom = try #require(PanelLayout(count: 397, selected: 396, available: tall))
    #expect(top.size == CGSize(width: 1412, height: 944))
    #expect(top.size == bottom.size)
    #expect(top.totalRows == 67)
    #expect(top.firstRow == 0)
    #expect(bottom.firstRow == 61)
    #expect(bottom.firstRow + bottom.visibleRowCount == bottom.totalRows)
    #expect(top.visible == 0..<36)
    #expect(bottom.visible == 362..<397)
}

@Test func crowdedDesktopsFitTheScreenAndAlwaysShowTheSelection() throws {
    for (screen, rows) in [(laptop, 4), (CGSize(width: 1600, height: 1300), 6),
                           (CGSize(width: 3840, height: 2160), 11)] {
        let first = try #require(PanelLayout(count: 397, selected: 0, available: screen))
        for selected in 0..<397 {
            let layout = try #require(PanelLayout(count: 397, selected: selected, available: screen))
            #expect(layout.visible.contains(selected))
            #expect(layout.visibleRowCount == rows)
            #expect(layout.hasHiddenRows)
            #expect(abs(first.visible.count - layout.visible.count) <= 1)
            #expect(layout.frame(for: selected).size == PanelLayout.cardSize)
            #expect(layout.size.width <= screen.width * 0.90)
            #expect(layout.size.height <= screen.height * 0.82)
            let grid = CGRect(origin: .zero, size: layout.size).insetBy(dx: 10, dy: 10)
            #expect(grid.contains(layout.frame(for: selected)))
        }
    }
}

@Test func wideScreensKeepShortListsCompactAndAllowEightColumnsForLongLists() throws {
    let wide = CGSize(width: 3840, height: 2160)
    let short = try #require(PanelLayout(count: 8, selected: 0, available: wide))
    let long = try #require(PanelLayout(count: 88, selected: 0, available: wide))
    #expect(short.size.width == 4 * PanelLayout.cardSize.width + 20)
    #expect(long.size.width == 8 * PanelLayout.cardSize.width + 20)
    #expect(long.visible == 0..<88)
}

@Test func narrowScreensKeepOneFullColumnUntilEvenOneCardCannotFit() throws {
    let thin = try #require(PanelLayout(count: 500, selected: 499, available: CGSize(width: 300, height: 1300)))
    #expect(thin.visible == 494..<500)
    #expect(thin.frame(for: 499).size == PanelLayout.cardSize)
    let tiny = try #require(PanelLayout(count: 500, selected: 245, available: CGSize(width: 240, height: 180)))
    #expect(tiny.visible == 245..<246)
    #expect(tiny.size.width <= 240 * 0.90)
    #expect(tiny.size.height <= 180 * 0.82)
    #expect(tiny.frame(for: 245).width > 0)
}

@Test func invalidPanelInputsHaveNoLayout() {
    #expect(PanelLayout(count: 0, selected: 0, available: laptop) == nil)
    #expect(PanelLayout(count: 2, selected: -1, available: laptop) == nil)
    #expect(PanelLayout(count: 2, selected: 2, available: laptop) == nil)
    #expect(PanelLayout(count: 1, selected: 0, available: .zero) == nil)
}
