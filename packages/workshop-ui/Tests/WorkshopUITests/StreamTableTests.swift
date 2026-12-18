import AppKit
import SwiftUI
import Testing
import UIBase
import WorkshopTheme
@testable import WorkshopUI

struct StreamTableTests {
    @Test func readsHeaderAlignmentAndRows() {
        let table = StreamTable("| Name | Count | State |\n|:--|--:|:-:|\n| a | 1 | ok |\n| b | 22 | — |")
        #expect(table.header == ["Name", "Count", "State"])
        #expect(table.alignments == [.leading, .trailing, .center])
        #expect(table.rows == [["a", "1", "ok"], ["b", "22", "—"]])
        #expect(table.columnCount == 3)
    }

    @Test func firstRowIsTheHeaderEvenWithoutADelimiterRow() {
        let table = StreamTable("| Tests | Failures |\n| 42 | 0 |")
        #expect(table.header == ["Tests", "Failures"])
        #expect(table.alignments == [.leading, .leading])
        #expect(table.rows == [["42", "0"]])
    }

    @Test func aSingleRowHasNoHeader() {
        let table = StreamTable("| a | b |")
        #expect(table.header.isEmpty)
        #expect(table.rows == [["a", "b"]])
        #expect(table.columnCount == 2)
    }

    @Test func aHeaderMayStandAloneAboveItsDelimiterRow() {
        let table = StreamTable("| a | b |\n|---|:---:|")
        #expect(table.header == ["a", "b"])
        #expect(table.alignments == [.leading, .center])
        #expect(table.rows.isEmpty)
    }

    @Test func raggedRowsArePaddedToTheWidestRow() {
        let table = StreamTable("| a | b |\n|--|--:|\n| 1 |\n| 1 | 2 | 3 |")
        #expect(table.columnCount == 3)
        #expect(table.header == ["a", "b", ""])
        #expect(table.alignments == [.leading, .trailing, .leading])
        #expect(table.rows == [["1", "", ""], ["1", "2", "3"]])
    }

    @Test func emptyTextAndEmptyRowsGiveNoColumns() {
        #expect(StreamTable("").columnCount == 0)
        #expect(StreamTable("|\n|").rows.isEmpty)
        #expect(StreamTable("|\n| a |").rows == [["a"]])
    }

    @Test func splitsCellsOnUnescapedPipes() {
        #expect(StreamTable.cells(in: "| a \\| b | c |") == ["a | b", "c"])
        #expect(StreamTable.cells(in: "  | a | b") == ["a", "b"])
        #expect(StreamTable.cells(in: "|| x |") == ["", "x"])
        #expect(StreamTable.cells(in: "| a | |") == ["a", ""])
        #expect(StreamTable.cells(in: "|").isEmpty)
        #expect(StreamTable.cells(in: "| path\\to | é 🚀 |") == ["path\\to", "é 🚀"])
    }

    @Test func onlyADelimiterRowSetsAlignment() {
        #expect(StreamTable.alignments(in: ["---", ":-", "-:", ":-:"]) == [.leading, .leading, .trailing, .center])
        #expect(StreamTable.alignments(in: ["---", "a"]) == nil)
        #expect(StreamTable.alignments(in: [":"]) == nil)
        #expect(StreamTable.alignments(in: ["::"]) == nil)
        #expect(StreamTable.alignments(in: [""]) == nil)
        #expect(StreamTable.alignments(in: []) == nil)
        // A delimiter row that is not the second row is data.
        #expect(StreamTable("| a |\n| b |\n|---|").rows == [["b"], ["---"]])
    }

    @Test func columnsOfShortCellsAreCompact() {
        let table = StreamTable("| # | Reason |\n|--|--|\n| 1 | Keep the divider visible when the pane shrinks |")
        #expect(table.compactColumns == [true, false])
        let longest = String(repeating: "x", count: StreamTable.compactLimit)
        #expect(StreamTable("| \(longest) |").compactColumns == [true])
        #expect(StreamTable("| \(longest)x |").compactColumns == [false])
        // One long cell anywhere in the column is enough.
        #expect(StreamTable("| a | b |\n|--|--|\n| \(longest)x | 1 |").compactColumns == [false, true])
        #expect(StreamTable("").compactColumns.isEmpty)
    }

    @Test func summaryCountsColumnsAndRows() {
        #expect(StreamTable("| a | b |\n|--|--|\n| 1 | 2 |\n| 3 | 4 |").summary == "Table, 2 columns, 2 rows")
        #expect(StreamTable("| a |\n| 1 |").summary == "Table, 1 column, 1 row")
        #expect(StreamTable("| a | b |\n|--|--|").summary == "Table, 2 columns, 0 rows")
    }

    @Test func cellFramesFollowTheFit() {
        let widths = StreamTableWrapWidths(minimum: 100, scrolled: 200)
        for fit in StreamTableFit.allCases {
            #expect(StreamTableCellFrame.resolve(fit: fit, isCompact: true, widths: widths) == .oneLine)
        }
        #expect(StreamTableCellFrame.resolve(fit: .natural, isCompact: false, widths: widths) == .oneLine)
        #expect(StreamTableCellFrame.resolve(fit: .wrapped, isCompact: false, widths: widths)
            == StreamTableCellFrame(wraps: true, minimum: 100, ideal: 100, maximum: .infinity))
        #expect(StreamTableCellFrame.resolve(fit: .scrolled, isCompact: false, widths: widths)
            == StreamTableCellFrame(wraps: true, minimum: 200, ideal: 200, maximum: 200))
        #expect(!StreamTableCellFrame.oneLine.wraps)
    }

    @Test func alignmentsMapToFrameAndTextAlignment() {
        #expect(StreamTableAlignment.leading.frame == .leading)
        #expect(StreamTableAlignment.center.frame == .center)
        #expect(StreamTableAlignment.trailing.frame == .trailing)
        #expect(StreamTableAlignment.leading.text == .leading)
        #expect(StreamTableAlignment.center.text == .center)
        #expect(StreamTableAlignment.trailing.text == .trailing)
    }
}

/// Renders the upgraded reply blocks in every theme and checks their grounds, rules and states.
@MainActor
struct StreamBlockViewTests {
    private static let table = "| Suite | Tests | Result |\n|:--|--:|:-:|\n| ADEKitUI | 92 | **pass** |\n| Runtime | 14 | pass |"
    private static let longLine = "let summary = " + Array(repeating: "\"tag path level\"", count: 12).joined(separator: " + ")

    @Test(arguments: ThemeTokens.all.map(\.id))
    func tableDrawsAHeaderBandRulesAndBodyOnThemeGrounds(themeID: String) throws {
        let theme = try #require(ThemeTokens.named(themeID))
        let bitmap = try RenderSupport.bitmap(StreamTableBlock(rows: Self.table), theme: theme)
        let inset = Int(theme.space.s1)
        #expect(RenderSupport.matches(bitmap.colorAt(x: 0, y: 0), theme.colors.line200))
        #expect(RenderSupport.matches(bitmap.colorAt(x: inset, y: inset), theme.colors.bg300))
        #expect(RenderSupport.matches(bitmap.colorAt(x: inset, y: bitmap.pixelsHigh - 1 - inset), theme.colors.bg000))
        // Header, two body rows, and a rule under the header and between the rows.
        let rules = RenderSupport.rows(in: bitmap, x: inset, matching: theme.colors.line200)
        #expect(rules.count == 2)
    }

    @Test func tableHugsItsContentAndWrapsLongCells() throws {
        let short = try RenderSupport.bitmap(StreamTableBlock(rows: "| a | b |\n|--|--|\n| 1 | 2 |"), theme: .helms)
        #expect(RenderSupport.isClear(short.colorAt(x: short.pixelsWide - 1, y: 4)))
        #expect(!RenderSupport.isClear(short.colorAt(x: 4, y: 4)))
        let prose = String(repeating: "Siblings never match by prefix. ", count: 8)
        let long = try RenderSupport.bitmap(StreamTableBlock(rows: "| Rule | Why |\n|--|--|\n| Paths | \(prose)|"), theme: .helms)
        #expect(long.pixelsWide == 440)
        #expect(long.pixelsHigh > short.pixelsHigh * 2)
        #expect(RenderSupport.matches(long.colorAt(x: long.pixelsWide - 1, y: 4), ThemeTokens.helms.colors.line200))
    }

    /// Six columns, three of them long: too many to wrap readably in a reply, so the table scrolls.
    private static let wideTable = """
        | # | File | Change | Reason | Owner | Status |
        |--:|--|--|--|--|:-:|
        | 1 | Sample/Sources/Templates/ResizableSplitView.swift | Update the divider view | Keep the divider visible when the pane shrinks | sdk | done |
        """

    @Test func aTableTooWideToWrapScrollsAtASetColumnWidth() throws {
        let table = StreamTable(Self.wideTable)
        #expect(table.compactColumns == [true, false, false, false, true, true])
        let natural = try RenderSupport.bitmap(StreamTableGrid(table: table, fit: .natural), theme: .helms, width: nil)
        let scrolled = try RenderSupport.bitmap(StreamTableGrid(table: table, fit: .scrolled), theme: .helms, width: nil)
        #expect(scrolled.pixelsWide > 440)
        #expect(natural.pixelsWide > scrolled.pixelsWide)
        #expect(scrolled.pixelsHigh > natural.pixelsHigh)
        // The block picks the scrolling fit: it is as tall as that grid and no wider than the reply.
        let block = try RenderSupport.bitmap(StreamTableBlock(rows: Self.wideTable), theme: .helms)
        #expect(block.pixelsWide == 440)
        #expect(block.pixelsHigh == scrolled.pixelsHigh)
    }

    @Test func aWrappedTableFillsTheReplyAndKeepsShortColumnsOnOneLine() throws {
        let rows = "| Suite | Tests |\n|:--|--:|\n| " + String(repeating: "Identity plugin ", count: 8) + "| 1204 |"
        let table = StreamTable(rows)
        let wrapped = try RenderSupport.bitmap(StreamTableGrid(table: table, fit: .wrapped), theme: .ink)
        let block = try RenderSupport.bitmap(StreamTableBlock(rows: rows), theme: .ink)
        #expect(wrapped.pixelsWide == 440)
        #expect(block.tiffRepresentation == wrapped.tiffRepresentation)
        let natural = try RenderSupport.bitmap(StreamTableGrid(table: table, fit: .natural), theme: .ink, width: nil)
        #expect(natural.pixelsWide > 440)
        #expect(wrapped.pixelsHigh > natural.pixelsHigh)
    }

    @Test func tableWithNoColumnsDrawsNothing() throws {
        let renderer = ImageRenderer(content: StreamTableBlock(rows: "").frame(width: 440))
        #expect(renderer.cgImage == nil || (renderer.cgImage?.height ?? 0) <= 1)
    }

    @Test func tablesCompareByTheirRows() {
        #expect(StreamTableBlock(rows: "| a |") == StreamTableBlock(rows: "| a |"))
        #expect(StreamTableBlock(rows: "| a |") != StreamTableBlock(rows: "| b |"))
    }

    @Test(arguments: ThemeTokens.all.map(\.id))
    func codeBlockDrawsOnTheCodeGroundInEveryTheme(themeID: String) throws {
        let theme = try #require(ThemeTokens.named(themeID))
        let block = StreamCodeBlock(language: "swift", code: "let n = 42 // answer", clipboard: DiscardingClipboard())
        let bitmap = try RenderSupport.bitmap(block, theme: theme)
        let inset = Int(theme.space.s1)
        #expect(RenderSupport.matches(bitmap.colorAt(x: 0, y: 0), theme.colors.line200))
        #expect(RenderSupport.matches(bitmap.colorAt(x: inset, y: bitmap.pixelsHigh - 1 - inset), theme.colors.bg000))
        #expect(RenderSupport.inked(bitmap, ground: theme.colors.bg000) > 0)
    }

    @Test func wrappingACodeBlockGrowsItInsteadOfScrolling() throws {
        let clipboard = DiscardingClipboard()
        let scrolls = try RenderSupport.bitmap(
            StreamCodeBlock(language: "swift", code: Self.longLine, clipboard: clipboard), theme: .helms)
        let wraps = try RenderSupport.bitmap(
            StreamCodeBlock(language: "swift", code: Self.longLine, clipboard: clipboard, wraps: true), theme: .helms)
        #expect(wraps.pixelsWide == scrolls.pixelsWide)
        #expect(wraps.pixelsHigh > scrolls.pixelsHigh)
    }

    @Test func codeTextComparesByCodeLanguageAndWrap() {
        let text = StreamCodeText(code: "a", language: "swift", wraps: false)
        #expect(text == StreamCodeText(code: "a", language: "swift", wraps: false))
        #expect(text != StreamCodeText(code: "b", language: "swift", wraps: false))
        #expect(text != StreamCodeText(code: "a", language: "", wraps: false))
        #expect(text != StreamCodeText(code: "a", language: "swift", wraps: true))
    }

    @Test func codeChromeNamesTheLanguageOrFallsBackToCode() {
        #expect(StreamCodeChrome.title(language: "swift") == "swift")
        #expect(StreamCodeChrome.title(language: "") == "Code")
        #expect(StreamCodeChrome.label(language: "swift") == "Code, swift")
        #expect(StreamCodeChrome.label(language: "") == "Code")
        #expect(StreamCodeChrome.writingLabel(language: "swift") == "Writing code, swift")
        #expect(StreamCodeChrome.writingLabel(language: "") == "Writing code")
        #expect(StreamCodeChrome.wrapTitle(wraps: false) == "Wrap")
        #expect(StreamCodeChrome.wrapTitle(wraps: true) == "Unwrap")
    }

    @Test(arguments: ThemeTokens.all.map(\.id))
    func skeletonKeepsTheCodeChromeInEveryTheme(themeID: String) throws {
        let theme = try #require(ThemeTokens.named(themeID))
        let named = try RenderSupport.bitmap(StreamCodeSkeleton(language: "swift"), theme: theme)
        let unnamed = try RenderSupport.bitmap(StreamCodeSkeleton(language: ""), theme: theme)
        let inset = Int(theme.space.s1)
        #expect(RenderSupport.matches(named.colorAt(x: 0, y: 0), theme.colors.line200))
        #expect(RenderSupport.matches(named.colorAt(x: inset, y: named.pixelsHigh - 1 - inset), theme.colors.bg000))
        #expect(named.pixelsHigh == unnamed.pixelsHigh)
        #expect(named.tiffRepresentation != unnamed.tiffRepresentation)
        // The skeleton is taller than its header alone, so a finished block grows less when it replaces it.
        #expect(Double(named.pixelsHigh) > theme.size.controlSm * 2)
    }

    @Test(arguments: ThemeTokens.all.map(\.id))
    func skeletonShimmerMovesWithoutChangingSize(themeID: String) throws {
        let theme = try #require(ThemeTokens.named(themeID))
        let still = try RenderSupport.bitmap(StreamCodeSkeletonBars(progress: nil), theme: theme)
        let early = try RenderSupport.bitmap(StreamCodeSkeletonBars(progress: 0.3), theme: theme)
        let late = try RenderSupport.bitmap(StreamCodeSkeletonBars(progress: 0.7), theme: theme)
        #expect(still.pixelsHigh == early.pixelsHigh && early.pixelsHigh == late.pixelsHigh)
        #expect(still.tiffRepresentation != early.tiffRepresentation)
        #expect(early.tiffRepresentation != late.tiffRepresentation)
        // Bars sit on a clear ground, so the still skeleton shows only the bar colour.
        #expect(RenderSupport.matches(still.colorAt(x: 1, y: 1), theme.colors.bg300))
    }

    @Test func aStreamingCodeBlockShowsItsLanguageBeforeItCloses() throws {
        let open = "Here:\n```swift\nlet a = 1"
        let named = try RenderSupport.bitmap(StreamingReply(text: open, phase: .streaming, motion: .still), theme: .helms)
        let unnamed = try RenderSupport.bitmap(
            StreamingReply(text: "Here:\n```\nlet a = 1", phase: .streaming, motion: .still), theme: .helms)
        #expect(named.pixelsHigh == unnamed.pixelsHigh)
        #expect(named.tiffRepresentation != unnamed.tiffRepresentation)
    }
}

/// Offscreen rendering shared by the reply block tests.
@MainActor
enum RenderSupport {
    /// - Parameter width: The width the view is offered, or nil to draw it at its own size.
    static func bitmap(_ view: some View, theme: ThemeTokens, width: Double? = 440) throws -> NSBitmapImageRep {
        let themed = view.environment(\.adeTheme, theme)
        let renderer = ImageRenderer(content: Group {
            if let width {
                themed.frame(width: width, alignment: .leading)
            } else {
                themed.fixedSize()
            }
        })
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return NSBitmapImageRep(cgImage: image)
    }

    /// The colour a theme role becomes after ImageRenderer's colour management, from a rendered swatch.
    static func reference(_ expected: ThemeColor) -> NSColor? {
        let renderer = ImageRenderer(content: Rectangle().fill(expected.color).frame(width: 2, height: 2))
        renderer.scale = 1
        return renderer.cgImage.flatMap { NSBitmapImageRep(cgImage: $0).colorAt(x: 0, y: 0) }?.usingColorSpace(.sRGB)
    }

    static func matches(_ color: NSColor?, _ expected: ThemeColor) -> Bool {
        guard let color = color?.usingColorSpace(.sRGB), let target = reference(expected) else { return false }
        return same(color, target)
    }

    /// Whether nothing was drawn at a pixel.
    static func isClear(_ color: NSColor?) -> Bool {
        guard let color else { return false }
        return color.alphaComponent < 0.02
    }

    private static func same(_ color: NSColor, _ target: NSColor) -> Bool {
        let tolerance = 0.02
        return abs(color.redComponent - target.redComponent) < tolerance
            && abs(color.greenComponent - target.greenComponent) < tolerance
            && abs(color.blueComponent - target.blueComponent) < tolerance
            && abs(color.alphaComponent - target.alphaComponent) < tolerance
    }

    /// How many sampled pixels differ from the ground, so an empty render fails.
    static func inked(_ bitmap: NSBitmapImageRep, ground: ThemeColor) -> Int {
        guard let target = reference(ground) else { return 0 }
        var count = 0
        for y in stride(from: 0, to: bitmap.pixelsHigh, by: 2) {
            for x in stride(from: 0, to: bitmap.pixelsWide, by: 2) {
                if let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), !same(color, target) { count += 1 }
            }
        }
        return count
    }

    /// The inner rows of the column at `x` drawn in `role`: the rules between a table's rows.
    static func rows(in bitmap: NSBitmapImageRep, x: Int, matching role: ThemeColor) -> [Int] {
        guard let target = reference(role) else { return [] }
        return (1..<(bitmap.pixelsHigh - 1)).filter { y in
            guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return false }
            return same(color, target)
        }
    }
}
