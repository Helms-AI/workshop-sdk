import Foundation
import SwiftUI
import Testing
import WorkshopTheme
@testable import WorkshopPanelsV4

@Suite("GenerativeCanvas Streaming Stability & W3C SVG Namespace Policy")
struct GenerativeCanvasStreamingStabilityTests {
    @Test("Streaming canvas defers WKWebView mount, locks height constant, and never collapses measured height across HTML updates")
    func streamingDeferralAndHeightStability() {
        #expect(GenerativeCanvasHeightState.shouldMountWebView(isMountedInViewport: true, isStreaming: true) == false)
        #expect(GenerativeCanvasHeightState.shouldMountWebView(isMountedInViewport: false, isStreaming: false) == false)
        #expect(GenerativeCanvasHeightState.shouldMountWebView(isMountedInViewport: true, isStreaming: false) == true)

        var state = GenerativeCanvasHeightState(preferredHeight: 280)
        #expect(state.activeHeight == 280)

        // First ResizeObserver measurement after stream completion settles at 640pt.
        #expect(state.applyMeasuredHeight(640) == true)
        #expect(state.activeHeight == 640)

        // Sub-threshold (< 4pt) jitter from WebKit layout rounding is ignored.
        #expect(state.applyMeasuredHeight(642) == false)
        #expect(state.applyMeasuredHeight(638) == false)
        #expect(state.activeHeight == 640)

        // HTML updates MUST NOT collapse measuredHeight back to preferredHeight (280pt).
        state.noteHTMLChanged()
        #expect(state.activeHeight == 640)

        // Genuine >= 4pt layout change still updates cleanly and respects clamped bounds.
        #expect(state.applyMeasuredHeight(680) == true)
        #expect(state.activeHeight == 680)
        #expect(state.applyMeasuredHeight(1200) == true)
        #expect(state.activeHeight == GenerativeCanvasPolicy.maxHeight)
    }

    @Test("GenerativeCanvasSurfaceView accepts isStreaming and renders stable streaming placeholder across all 4 themes")
    @MainActor
    func streamingCanvasViewRendersStablePlaceholder() {
        for theme in ThemeTokens.all {
            let streamingCanvas = GenerativeCanvasSurfaceView(
                surfaceID: "stream-sim-\(theme.id)",
                title: "Interactive Canvas",
                html: "<style>.card { padding: 12px; }</style><div>partial...",
                preferredHeight: 280,
                isStreaming: true
            )
            let hosted = streamingCanvas
                .environment(\.workshopTheme, theme)
                .frame(width: 640)
            let renderer = ImageRenderer(content: hosted)
            renderer.scale = 1
            #expect(renderer.nsImage != nil)
        }
    }

    @Test("OpenUIGenerativeBlockView forwards isStreaming to canvas without rejecting empty partial payload")
    @MainActor
    func openUICanvasStreamingForwarding() {
        let streamingBlock = OpenUIGenerativeBlockView(
            blockID: "canvas-stream-1",
            format: "canvas",
            source: "   ",
            isStreaming: true
        )
        let renderer = ImageRenderer(
            content: streamingBlock
                .environment(\.workshopTheme, ThemeTokens.helms)
                .frame(width: 640)
        )
        renderer.scale = 1
        #expect(renderer.nsImage != nil)
    }

    @Test("GenerativeCanvasPolicy allows exact W3C SVG/XLink/XHTML namespace URIs in offline scripts while denying real URLs")
    func w3cNamespaceURIsInOfflineScripts() {
        let validDOMScript = """
        <svg id="stage" viewBox="0 0 320 120"></svg>
        <script>
          const NS = "http://www.w3.org/2000/svg";
          const XLINK = 'http://www.w3.org/1999/xlink';
          const rect = document.createElementNS(NS, "rect");
          rect.setAttribute("width", "100");
        </script>
        """
        #expect(GenerativeCanvasPolicy.validate(html: validDOMScript) == .allowed)

        // Trailing path/query or any other http/https URL MUST still be denied fail-closed.
        let evilSubpath = #"<script>const u = "http://www.w3.org/2000/svg/evil";</script>"#
        #expect(GenerativeCanvasPolicy.validate(html: evilSubpath) != .allowed)

        let evilExternal = #"<script>const u = "https://example.com/payload.js";</script>"#
        #expect(GenerativeCanvasPolicy.validate(html: evilExternal) != .allowed)

        let evilFetch = #"<script>fetch("http://www.w3.org/2000/svg")</script>"#
        #expect(GenerativeCanvasPolicy.validate(html: evilFetch) != .allowed)
    }
}
