import AppKit
import SwiftUI
import Testing
import WorkshopTheme

@testable import WorkshopUI

/// A paged list shows as many rows as really fit, whatever height its caller guessed.
@Suite(.serialized)
@MainActor
struct PagedListFitTests {
    private struct Row: Identifiable {
        let id: Int
        let height: Double
    }

    private struct Layout {
        let rows: [NSRect]
        let next: NSRect?
        let floor: Double
    }

    @Observable
    fileprivate final class Model {
        var width: Double
        var tall = false

        init(width: Double) {
            self.width = width
        }
    }

    private static func collect(_ item: NSObject, into found: inout [(label: String, frame: NSRect)]) {
        let element: AnyObject = item
        if let label = element.accessibilityLabel?(), !label.isEmpty {
            found.append((label, element.accessibilityFrame?() ?? .zero))
        }
        for case let child as NSObject in element.accessibilityChildren?() ?? [] {
            collect(child, into: &found)
        }
    }

    private static func inspect(_ window: NSWindow) throws -> Layout {
        let host = try #require(window.contentView)
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        var found: [(label: String, frame: NSRect)] = []
        collect(host, into: &found)
        return Layout(
            rows: found.filter { $0.label.hasPrefix("Row ") }.map(\.frame),
            next: found.first { $0.label == "Next page" }?.frame,
            floor: window.frame.minY
        )
    }

    private static func window(_ view: some View, width: Double, height: Double) -> NSWindow {
        _ = NSApplication.shared
        let bounds = NSRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: view.environment(\.accessibilityEnabled, true))
        host.sizingOptions = []
        host.frame = bounds
        window.contentView = host
        return window
    }

    private static func label(_ row: Row) -> some View {
        Color.gray.frame(height: row.height)
            .accessibilityElement()
            .accessibilityLabel("Row \(row.id)")
    }

    /// Every row and the page bar stay inside, and no room for another row is left.
    private static func expectFilled(_ layout: Layout, total: Int, tallest: Double, spacing: Double) throws {
        let lowest = try #require(layout.rows.map(\.minY).min())
        #expect(lowest >= layout.floor - 0.5, "A row is cut off")
        guard let next = layout.next else {
            #expect(layout.rows.count == total, "\(layout.rows.count) of \(total) rows and no page bar")
            return
        }
        #expect(next.minY >= layout.floor - 0.5, "The page bar is cut off")
        #expect(lowest >= next.maxY, "A row overlaps the page bar")
        // Another row needs its height and two gaps. The button sits up to 10 pt inside the page bar.
        #expect(lowest - next.maxY < tallest + spacing * 2 + 10, "Room for another row stays empty")
    }

    @Test(arguments: [30.0, 74, 200], [1, 2])
    func aWrongEstimateStillFillsThePage(estimate: Double, columns: Int) throws {
        for height in stride(from: 240.0, through: 900, by: 37) {
            let rows = (1...30).map { Row(id: $0, height: 85) }
            let window = Self.window(
                ResponsivePagedList(
                    items: rows,
                    estimatedRowHeight: estimate,
                    minimumColumnWidth: columns == 2 ? 200 : nil
                ) { Self.label($0) },
                width: 500,
                height: height
            )
            defer { window.close() }
            try Self.expectFilled(Self.inspect(window), total: 30, tallest: 85, spacing: 8)
        }
    }

    @Test(arguments: stride(from: 200.0, through: 640, by: 20).map { $0 })
    func aFewRowsNeedNoPageBarOnceTheyFit(height: Double) throws {
        let rows = (1...5).map { Row(id: $0, height: 85) }
        let window = Self.window(
            ResponsivePagedList(items: rows, estimatedRowHeight: 120) { Self.label($0) },
            width: 400,
            height: height
        )
        defer { window.close() }
        let layout = try Self.inspect(window)
        try Self.expectFilled(layout, total: 5, tallest: 85, spacing: 8)
        #expect((layout.next == nil) == (height >= 5 * 85 + 4 * 8))
    }

    @Test func rowLimitsStillApply() throws {
        let rows = (1...30).map { Row(id: $0, height: 40) }
        let window = Self.window(
            ResponsivePagedList(items: rows, estimatedRowHeight: 40, minimumRows: 3, maximumRows: 3) { Self.label($0) },
            width: 400,
            height: 700
        )
        defer { window.close() }
        #expect(try Self.inspect(window).rows.count == 3)
    }

    private struct ChangingList: View {
        let model: Model

        var body: some View {
            ResponsivePagedList(items: (1...30).map { Row(id: $0, height: 0) }, estimatedRowHeight: 40) { row in
                PagedListFitTests.label(Row(id: row.id, height: model.tall || model.width < 300 ? 90 : 40))
            }
            .frame(width: model.width)
        }
    }

    /// Rows that were tall in a narrow pane, or for a moment, do not leave a gap later.
    @Test func thePageFillsAgainAfterRowsShrink() throws {
        let model = Model(width: 260)
        let window = Self.window(ChangingList(model: model), width: 500, height: 600)
        defer { window.close() }
        try Self.expectFilled(Self.inspect(window), total: 30, tallest: 90, spacing: 8)
        model.width = 460
        try Self.expectFilled(Self.inspect(window), total: 30, tallest: 40, spacing: 8)
        model.tall = true
        try Self.expectFilled(Self.inspect(window), total: 30, tallest: 90, spacing: 8)
        model.tall = false
        try Self.expectFilled(Self.inspect(window), total: 30, tallest: 40, spacing: 8)
    }

    @MainActor
    private final class Record {
        var appeared: Set<Int> = []
        var stayed: Set<Int> = []
    }

    /// The first guess creates every row. Only the rows that remain count as read.
    @Test func rowsMovedToALaterPageDoNotCountAsRead() async throws {
        let record = Record()
        let window = Self.window(
            ResponsivePagedList(items: (1...8).map { Row(id: $0, height: 40) }, estimatedRowHeight: 5) { row in
                Self.label(row)
                    .onAppear { record.appeared.insert(row.id) }
                    .onStayedOnScreen { record.stayed.insert(row.id) }
            },
            width: 400,
            height: 220
        )
        defer { window.close() }
        let shown = try Self.inspect(window).rows.count
        try await Task.sleep(for: .milliseconds(900))
        #expect(record.appeared.count == 8)
        #expect(shown < 8)
        #expect(record.stayed == Set(1...shown))
    }
}
