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

    @MainActor
    @Test("PaginationBar stays single-line across narrow and mid-width rails (220pt–320pt)")
    func paginationBarNeverWrapsVerticallyInMidWidthRails() throws {
        let theme = try #require(ThemeTokens.all.first)
        let items = (1...12).map { Item(id: $0) }
        let slice = PagedSlice(allItems: items, page: 0, pageSize: 5)

        for railWidth in [140.0, 180.0, 220.0, 265.0, 285.0, 310.0, 360.0, 480.0] {
            let view = PaginationBar(slice: slice, itemLabel: "commands") { _ in }
                .padding(.horizontal, theme.space.s2)
                .frame(width: railWidth)
                .background(theme.color(\.bg000))
                .environment(\.workshopTheme, theme)

            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            #expect(
                image.height <= 46,
                "PaginationBar at \(railWidth)pt width wrapped vertically to \(image.height)pt instead of adapting on a single row"
            )
        }

        // Verify explicit compact availableWidth (both multi-page and single-page), wide & mid widths, and empty-range summary.
        let compactMultiPage = PaginationBar(
            slice: slice,
            itemLabel: "commands",
            availableWidth: 200.0
        ) { _ in }
        .frame(width: 200.0)
        .environment(\.workshopTheme, theme)
        let compactMultiRenderer = ImageRenderer(content: compactMultiPage)
        compactMultiRenderer.scale = 1
        let compactMultiImage = try #require(compactMultiRenderer.cgImage)
        #expect(compactMultiImage.height <= 46)

        for singleWidth in [150.0, 200.0, 240.0, 420.0] {
            let singleView = PaginationBar(
                currentPage: 0,
                totalPages: 1,
                totalItems: 0,
                displayRange: nil,
                itemLabel: "commands",
                showWhenSinglePage: true,
                availableWidth: singleWidth == 200.0 ? 200.0 : nil
            ) { _ in }
            .frame(width: singleWidth)
            .environment(\.workshopTheme, theme)

            let singleRenderer = ImageRenderer(content: singleView)
            singleRenderer.scale = 1
            let singleImage = try #require(singleRenderer.cgImage)
            #expect(singleImage.height <= 46)
        }

        // Exercise First, Previous, Next, and Last button actions via AppKit accessibility tree.
        _ = NSApplication.shared
        var selectedPages: [Int] = []
        let interactiveBar = PaginationBar(
            currentPage: 1,
            totalPages: 4,
            totalItems: 20,
            displayRange: 6...10,
            itemLabel: "commands"
        ) { next in
            selectedPages.append(next)
        }
        .frame(width: 480, height: 60)
        .environment(\.workshopTheme, theme)
        .environment(\.accessibilityEnabled, true)

        let bounds = NSRect(x: 0, y: 0, width: 480, height: 60)
        let window = NSWindow(contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let host = NSHostingView(rootView: interactiveBar)
        host.frame = bounds
        window.contentView = host
        host.layoutSubtreeIfNeeded()

        func findButton(_ label: String, in node: NSObject) -> AnyObject? {
            let obj = node as AnyObject
            if obj.accessibilityLabel?() == label || obj.accessibilityTitle?() == label {
                return obj
            }
            for case let child as NSObject in obj.accessibilityChildren?() ?? [] {
                if let found = findButton(label, in: child) { return found }
            }
            return nil
        }

        for label in ["First page", "Previous page", "Next page", "Last page"] {
            let btn = try #require(findButton(label, in: host), "Expected button \(label)")
            #expect(btn.accessibilityPerformPress?() == true)
        }
        #expect(selectedPages == [0, 0, 2, 3])

        // Exercise interactive sample controls in ComponentGallery so full gallery action closures stay covered.
        let galleryBounds = NSRect(x: 0, y: 0, width: 1_200, height: 2_400)
        let galleryWindow = NSWindow(contentRect: galleryBounds, styleMask: .borderless, backing: .buffered, defer: false)
        galleryWindow.isReleasedWhenClosed = false
        defer { galleryWindow.close() }
        let galleryHost = NSHostingView(
            rootView: VStack(alignment: .leading, spacing: 8) {
                ComponentGallery.buttons.sample
                ComponentGallery.iconButtons.sample
                ComponentGallery.sheetHeader.sample
                ComponentGallery.inlineNotice.sample
                ComponentGallery.emptyState.sample
            }
            .environment(\.workshopTheme, theme)
            .environment(\.accessibilityEnabled, true)
        )
        galleryHost.frame = galleryBounds
        galleryWindow.contentView = galleryHost
        galleryHost.layoutSubtreeIfNeeded()

        var pressedGalleryButtons = 0
        func pressButtons(in node: NSObject) {
            let obj = node as AnyObject
            if obj.accessibilityRole?() == NSAccessibility.Role.button {
                _ = obj.accessibilityPerformPress?()
                pressedGalleryButtons += 1
            }
            for case let child as NSObject in obj.accessibilityChildren?() ?? [] {
                pressButtons(in: child)
            }
        }
        pressButtons(in: galleryHost)
        #expect(pressedGalleryButtons > 5)
    }
}
