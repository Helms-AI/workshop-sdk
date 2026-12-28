import AppKit
import Foundation
import SwiftUI
import Testing
import UIBase
import WorkshopPanelsV4
import WorkshopTheme

@Suite("Slice 10 — Tier-2 Lazy Sandboxed Generative Canvas (@helms-ai/generative-canvas@1)")
struct Slice10GenerativeCanvasTests {
    @Test("GenerativeCanvasPolicy permits standard inline SVG namespaces while denying network URLs, obfuscated APIs, and oversized payloads")
    func policyRejectsUnsafeHTML() {
        #expect(GenerativeCanvasPolicy.contractID == "@helms-ai/generative-canvas@1")
        #expect(GenerativeCanvasPolicy.validate(html: "<svg></svg>") == .allowed)
        #expect(GenerativeCanvasPolicy.validate(html: #"<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 100 40"><rect width="100" height="40"/></svg>"#) == .allowed)
        #expect(GenerativeCanvasPolicy.validate(html: "   ") != .allowed)
        #expect(GenerativeCanvasPolicy.validate(html: "<img src=\"https://example.com/a.png\"/>") != .allowed)
        #expect(GenerativeCanvasPolicy.validate(html: "<script>fetch('/api')</script>") != .allowed)
        #expect(GenerativeCanvasPolicy.validate(html: "<script>fetch ('/api')</script>") != .allowed)
        #expect(GenerativeCanvasPolicy.validate(html: "<script>window[\"fetch\"]('/api')</script>") != .allowed)
        #expect(GenerativeCanvasPolicy.validate(html: "<meta http-equiv=\"refresh\" content=\"0;url=/x\">") != .allowed)
        #expect(GenerativeCanvasPolicy.validate(html: "<script>new XMLHttpRequest()</script>") != .allowed)
        #expect(GenerativeCanvasPolicy.validate(html: String(repeating: "x", count: 262_145)) != .allowed)
    }

    @Test("OpenUIFenceExtractor & OpenUILangTranslator support panel-v4, canvas fences, and GenerativeCanvas() syntax")
    func openUISupportsCanvasAndPanelV4() {
        let md = "Before\n```canvas\n<svg xmlns=\"http://www.w3.org/2000/svg\"></svg>\n```\nAfter"
        #expect(OpenUIFenceExtractor.containsFence(md))
        let segments = OpenUIFenceExtractor.extract(from: md)
        #expect(segments.count == 3)
        if case .generativeUI(let format, let source, let closed) = segments[1] {
            #expect(format == "canvas")
            #expect(source.contains("http://www.w3.org/2000/svg"))
            #expect(closed == true)
        } else {
            Issue.record("Expected canvas generativeUI segment")
        }

        let translated = OpenUILangTranslator.translate("root = GenerativeCanvas(\"Arch\", \"<svg></svg>\", height: 220)")
        #expect(translated?.root.kind == .generativeCanvas)
        #expect(translated?.root.props?["html"]?.stringValue == "<svg></svg>")
        #expect(translated?.root.props?["height"]?.doubleValue == 220)
    }

    @MainActor
    @Test("OpenUIGenerativeBlockView inherits @Environment(\\.panelCommandDispatcher) when explicit dispatcher is nil")
    func openUIBlockInheritsEnvironmentCommandDispatcher() throws {
        _ = NSApplication.shared
        let theme = try #require(ThemeTokens.named("helms"))
        let dispatcher = HostAuthorizedPanelCommandDispatcher()
        let view = OpenUIGenerativeBlockView(
            blockID: "env-disp-1",
            format: "openui",
            source: "root = ActionBar([(\"Run\", \"check.run\")])",
            isStreaming: false,
            dispatcher: nil
        )
        .environment(\.workshopTheme, theme)
        .environment(\.panelCommandDispatcher, dispatcher)
        let host = NSHostingView(rootView: view.frame(width: 400))
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.height > 10)
    }

    @Test("Wrapped canvas document enforces strict offline CSP and injects active theme CSS tokens")
    func wrappedDocumentContainsCSPAndThemeTokens() throws {
        let theme = try #require(ThemeTokens.named("helms"))
        let doc = GenerativeCanvasPolicy.wrapDocument(html: "<div id=\"viz\">OK</div>", theme: theme)
        #expect(doc.contains("Content-Security-Policy"))
        #expect(doc.contains("default-src 'none'"))
        #expect(doc.contains("connect-src 'none'"))
        #expect(doc.contains("--bg-100:"))
        #expect(doc.contains("--accent:"))
        #expect(doc.contains("window.workshopDispatch"))
    }

    @MainActor
    @Test("Canvas bridge routes postMessage through HostAuthorizedPanelCommandDispatcher requiring confirmation")
    func bridgeEnforcesHostAuthorizedCommandDispatch() throws {
        let dispatcher = HostAuthorizedPanelCommandDispatcher()
        let result = try #require(
            GenerativeCanvasPolicy.handleBridgePayload(
                ["commandID": "project.deploy", "arguments": ["env": "staging"]],
                pluginID: "helms.assistant",
                surfaceID: "canvas-1",
                dispatcher: dispatcher
            )
        )
        #expect(result.status == .confirmationRequired)
        #expect(dispatcher.auditTrail.count == 1)
        #expect(dispatcher.auditTrail.first?.commandID == "project.deploy")
    }

    @MainActor
    @Test(arguments: ThemeTokens.all.map(\.id))
    func canvasSurfaceRendersFallbackPosterAndValidSurfaceAcrossAllFourThemes(themeID: String) throws {
        _ = NSApplication.shared
        let theme = try #require(ThemeTokens.named(themeID))
        let blocked = NSHostingView(
            rootView: GenerativeCanvasSurfaceView(
                surfaceID: "blocked-1",
                title: "Blocked Diagram",
                html: "<script src=\"https://evil.example/a.js\"></script>"
            )
            .frame(width: 480)
            .environment(\.workshopTheme, theme)
        )
        blocked.layoutSubtreeIfNeeded()
        #expect(blocked.fittingSize.height > 40)

        let allowed = NSHostingView(
            rootView: GenerativeCanvasSurfaceView(
                surfaceID: "ok-1",
                title: "Flow Diagram",
                html: "<svg width=\"200\" height=\"80\"><rect width=\"200\" height=\"80\" fill=\"var(--accent)\"/></svg>",
                preferredHeight: 160
            )
            .frame(width: 480)
            .environment(\.workshopTheme, theme)
        )
        allowed.layoutSubtreeIfNeeded()
        #expect(allowed.fittingSize.height > 100)
    }
}
