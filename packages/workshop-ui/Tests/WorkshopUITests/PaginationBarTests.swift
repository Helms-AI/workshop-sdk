import AppKit
import SwiftUI
import Testing
import UIBase
import WorkshopTheme
@testable import WorkshopUI

@Suite("Pagination Bar & Viewport Slicing")
struct PaginationBarTests {
    struct Item: Identifiable, Equatable, Sendable {
        let id: Int
    }

    @Test func slicesPagesAndClampsOutOfRangeIndices() {
        let items = (1...7).map { Item(id: $0) }

        let first = PagedSlice(allItems: items, page: 0, pageSize: 3)
        #expect(first.items.map(\.id) == [1, 2, 3])
        #expect(first.page == 0)
        #expect(first.totalPages == 3)
        #expect(first.displayRange == 1...3)
        #expect(!first.hasPrevious)
        #expect(first.hasNext)

        let middle = PagedSlice(allItems: items, page: 1, pageSize: 3)
        #expect(middle.items.map(\.id) == [4, 5, 6])
        #expect(middle.displayRange == 4...6)
        #expect(middle.hasPrevious)
        #expect(middle.hasNext)

        let last = PagedSlice(allItems: items, page: 99, pageSize: 3)
        #expect(last.items.map(\.id) == [7])
        #expect(last.page == 2)
        #expect(last.displayRange == 7...7)
        #expect(last.hasPrevious)
        #expect(!last.hasNext)

        let negative = PagedSlice(allItems: items, page: -4, pageSize: 0)
        #expect(negative.page == 0)
        #expect(negative.pageSize == 1)
        #expect(negative.items.map(\.id) == [1])
    }

    @Test func emptySliceReportsZeroTotalItemsAndNilRange() {
        let empty = PagedSlice(allItems: [Item](), page: 2, pageSize: 5)
        #expect(empty.items.isEmpty)
        #expect(empty.page == 0)
        #expect(empty.totalPages == 1)
        #expect(empty.totalItems == 0)
        #expect(empty.displayRange == nil)
        #expect(!empty.hasPrevious)
        #expect(!empty.hasNext)
    }

    @Test func fittedRowCountAndResponsiveColumnsAdaptToViewport() {
        let compactRows = PagedSlice<Item>.fittedRowCount(
            availableHeight: 160,
            rowHeight: 40,
            spacing: 8,
            footerHeight: 36,
            minimumRows: 1
        )
        #expect(compactRows == 2)

        let tallRows = PagedSlice<Item>.fittedRowCount(
            availableHeight: 420,
            rowHeight: 56,
            spacing: 8,
            footerHeight: 36,
            minimumRows: 1
        )
        #expect(tallRows == 6)

        let tinyRows = PagedSlice<Item>.fittedRowCount(
            availableHeight: 10,
            rowHeight: 56,
            spacing: 8,
            footerHeight: 36,
            minimumRows: 2
        )
        #expect(tinyRows == 2)

        #expect(PagedSlice<Item>.responsiveColumnCount(availableWidth: 420, minimumColumnWidth: 320) == 1)
        #expect(PagedSlice<Item>.responsiveColumnCount(availableWidth: 700, minimumColumnWidth: 320, spacing: 10) == 2)
        #expect(PagedSlice<Item>.responsiveColumnCount(availableWidth: 1400, minimumColumnWidth: 320, spacing: 10, maximumColumns: 2) == 2)
    }

    @MainActor
    @Test(arguments: ThemeTokens.all)
    func paginationBarRendersAcrossAllThemes(theme: ThemeTokens) throws {
        let items = (1...8).map { Item(id: $0) }
        let slice = PagedSlice(allItems: items, page: 1, pageSize: 3)
        let view = PaginationBar(slice: slice, itemLabel: "projects") { _ in }
            .padding(theme.space.s2)
            .frame(width: 480)
            .background(theme.color(\.bg000))
            .environment(\.workshopTheme, theme)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        #expect(image.width >= 480)
        #expect(image.height > 20)
    }
}
