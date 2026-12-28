import AppKit
import CoreGraphics
import Testing
import UIBase
import WebKit
@testable import WorkshopPanelsV4
import WorkshopTheme

/// Rich blocks in a scrolling transcript keep one height, so the reader's place does not move.
@Suite("Inline transcript block stability")
struct InlineTranscriptStabilityTests {
    private let sizing = PanelDataTableInlineSizing(rowHeight: 36, headerHeight: 29, hairline: 1, footerHeight: 40, maximumRows: 8)

    /// The rows that `DataTable` shows in a given height, with the same arithmetic it uses.
    private func shownRows(rows: Int, height: Double) -> (shown: Int, paginates: Bool) {
        let body = max(0, height - sizing.headerHeight)
        let withoutFooter = PagedSlice<Int>.fittedRowCount(
            availableHeight: body, rowHeight: sizing.rowHeight, spacing: 0, footerHeight: 0, minimumRows: 1)
        let paginates = rows > withoutFooter
        let fitted = paginates
            ? PagedSlice<Int>.fittedRowCount(
                availableHeight: body, rowHeight: sizing.rowHeight, spacing: 0, footerHeight: sizing.footerHeight, minimumRows: 1)
            : withoutFooter
        return (min(rows, fitted), paginates)
    }

    @Test("A short table shows every row without a page bar", arguments: [1, 3, 8])
    func shortTable(rows: Int) {
        let result = shownRows(rows: rows, height: sizing.idealHeight(rowCount: rows))
        #expect(result.shown == rows)
        #expect(!result.paginates)
    }

    @Test("A long table shows a full first page and a page bar", arguments: [10, 40, 200])
    func longTable(rows: Int) {
        let result = shownRows(rows: rows, height: sizing.idealHeight(rowCount: rows))
        #expect(result.shown == sizing.maximumRows)
        #expect(result.paginates)
    }

    @Test("A long table keeps one height whatever its length")
    func longTableHeightIsFixed() {
        #expect(sizing.idealHeight(rowCount: 10) == sizing.idealHeight(rowCount: 400))
    }

    @Test("An empty table keeps room for its message")
    func emptyTable() {
        #expect(sizing.idealHeight(rowCount: 0) >= sizing.headerHeight + sizing.rowHeight * 2)
    }

    @Test("A canvas that fits its frame hands vertical scrolling to the transcript")
    func canvasForwardsWheel() {
        #expect(GenerativeCanvasWheelPolicy.forwardsToTranscript(contentHeight: 400, deltaX: 0, deltaY: -12))
        #expect(GenerativeCanvasWheelPolicy.forwardsToTranscript(contentHeight: GenerativeCanvasPolicy.maxHeight, deltaX: 1, deltaY: 8))
    }

    @Test("A canvas keeps the wheel when its own content scrolls, or the move is sideways")
    func canvasKeepsWheel() {
        #expect(!GenerativeCanvasWheelPolicy.forwardsToTranscript(contentHeight: GenerativeCanvasPolicy.maxHeight + 200, deltaX: 0, deltaY: -12))
        #expect(!GenerativeCanvasWheelPolicy.forwardsToTranscript(contentHeight: 300, deltaX: -14, deltaY: 2))
    }

    @Test("The resize message gives the unclamped content height")
    func rawResizeHeight() {
        #expect(GenerativeCanvasPolicy.parseRawResizeHeight(["kind": "resize", "height": 1500]) == 1500)
        #expect(GenerativeCanvasPolicy.parseRawResizeHeight(["kind": "resize", "height": 1500]) != GenerativeCanvasPolicy.parseResizeHeight(["kind": "resize", "height": 1500]))
        #expect(GenerativeCanvasPolicy.parseRawResizeHeight(["kind": "patch"]) == nil)
    }

    @MainActor
    private final class WheelSpyResponder: NSResponder {
        var receivedCount = 0
        override func scrollWheel(with event: NSEvent) {
            receivedCount += 1
        }
    }

    @Test("TranscriptCanvasWebView forwards vertical wheel when content fits and keeps wheel when content overflows")
    @MainActor
    func transcriptCanvasWebViewWheelForwarding() throws {
        let spy = WheelSpyResponder()
        let webView = TranscriptCanvasWebView(frame: NSRect(x: 0, y: 0, width: 400, height: 300), configuration: WKWebViewConfiguration())
        webView.nextResponder = spy

        let coordinator = SandboxedCanvasWebViewRepresentable.Coordinator(
            theme: ThemeTokens.helms,
            surfaceID: "wheel-test",
            blockID: nil,
            sourceThreadID: nil,
            pluginID: "test",
            ownerPluginID: nil,
            enforceConfirmForThirdParty: false,
            dispatcher: nil,
            replyDispatcher: nil,
            projectionStore: PanelProjectionStore(),
            onSnapshotCaptured: { _ in },
            onResize: { _ in },
            onCommandResult: { _, _, _ in },
            onReplyResult: { _, _ in }
        )

        let cgVertical = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: -12, wheel2: 0, wheel3: 0))
        let verticalEvent = try #require(NSEvent(cgEvent: cgVertical))

        // Unattached coordinator defaults contentHeight to 0 (<= maxHeight) -> forwards to nextResponder
        webView.scrollWheel(with: verticalEvent)
        #expect(spy.receivedCount == 1)

        // Attached coordinator with overflowing contentHeight (> maxHeight) -> keeps wheel in webView
        webView.coordinator = coordinator
        coordinator.contentHeight = GenerativeCanvasPolicy.maxHeight + 250
        webView.scrollWheel(with: verticalEvent)
        #expect(spy.receivedCount == 1)
    }
}
