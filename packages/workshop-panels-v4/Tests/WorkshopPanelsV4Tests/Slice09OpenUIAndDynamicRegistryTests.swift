import AppKit
import Foundation
import SwiftUI
import Testing
import UIBase
import WorkshopContracts
import WorkshopPanels
import WorkshopPanelsV4
import WorkshopTheme
import WorkshopUI

@Suite("Slice 09 — Open PolyglotPanelComponentKind, Dynamic Registry & Streaming OpenUI / A2UI")
struct Slice09OpenUIAndDynamicRegistryTests {
    @Test("PolyglotPanelComponentKind is open, string-backed, and Codable for built-in and custom third-party kinds")
    func openComponentKindRoundTripsBuiltInAndCustomKinds() throws {
        let kinds: [PolyglotPanelComponentKind] = [
            .column, .metricCard, .dataTable,
            .chart, .kpiGrid, .tabs, .accordion, .callout, .timeline, .actionBar,
            PolyglotPanelComponentKind(rawValue: "thirdparty.kanban.board"),
        ]
        for kind in kinds {
            let encoded = try JSONEncoder().encode(kind)
            let decoded = try JSONDecoder().decode(PolyglotPanelComponentKind.self, from: encoded)
            #expect(decoded == kind)
        }
        #expect(PolyglotPanelComponentKind.chart.rawValue == "chart")
        #expect(PolyglotPanelComponentKind.kpiGrid.rawValue == "kpiGrid")
        #expect(PolyglotPanelComponentKind.actionBar.rawValue == "actionBar")
    }

    @MainActor
    @Test("PanelNodeRendererRegistry resolves all built-in + OpenUI kinds and supports dynamic custom registration")
    func dynamicPanelNodeRendererRegistry() {
        let registry = PanelNodeRendererRegistry()
        for kind in [
            PolyglotPanelComponentKind.column, .row, .section, .metricCard, .dataTable,
            .chart, .kpiGrid, .tabs, .accordion, .callout, .timeline, .actionBar,
        ] {
            #expect(registry.hasRenderer(for: kind), "Missing built-in renderer for \(kind.rawValue)")
        }

        let customKind = PolyglotPanelComponentKind(rawValue: "plugin.sparkline.v1")
        #expect(!registry.hasRenderer(for: customKind))
        registry.register(kind: customKind, pluginID: "plugin.sparkline") { ctx in
            AnyView(Text(verbatim: ctx.node.title ?? "custom"))
        }
        #expect(registry.hasRenderer(for: customKind))
        #expect(registry.registeredKinds.contains(customKind))
    }

    @MainActor
    @Test(arguments: ThemeTokens.all.map(\.id))
    func newOpenUIComponentsRenderAcrossAllFourThemes(themeID: String) throws {
        _ = NSApplication.shared
        let theme = try #require(ThemeTokens.named(themeID))
        let store = PanelProjectionStore()
        let dispatcher = HostAuthorizedPanelCommandDispatcher()

        let doc = PolyglotPanelDocument(
            panelID: "openui.showcase",
            title: "Build Overview",
            revision: 1,
            root: PolyglotPanelNode(
                id: "root",
                kind: .column,
                children: [
                    PolyglotPanelNode(
                        id: "kpis",
                        kind: .kpiGrid,
                        children: [
                            PolyglotPanelNode(id: "k1", kind: .metricCard, title: "Debt", props: ["value": .string("42"), "delta": .string("-9"), "trend": .string("down")]),
                            PolyglotPanelNode(id: "k2", kind: .metricCard, title: "Tests", props: ["value": .string("191/191")]),
                        ]
                    ),
                    PolyglotPanelNode(
                        id: "chart",
                        kind: .chart,
                        title: "Burn-Down",
                        props: [
                            "points": .array([
                                .object(["label": .string("S1"), "value": .double(137)]),
                                .object(["label": .string("S6"), "value": .double(91)]),
                                .object(["label": .string("S9"), "value": .double(42)]),
                            ])
                        ]
                    ),
                    PolyglotPanelNode(
                        id: "callout",
                        kind: .callout,
                        title: "CI Green",
                        text: "All verification checks passed.",
                        tone: .success
                    ),
                    PolyglotPanelNode(
                        id: "tabs",
                        kind: .tabs,
                        children: [
                            PolyglotPanelNode(id: "t1", kind: .label, title: "Summary", text: "Summary body"),
                            PolyglotPanelNode(id: "t2", kind: .label, title: "Details", text: "Details body"),
                        ]
                    ),
                    PolyglotPanelNode(
                        id: "accordion",
                        kind: .accordion,
                        title: "Diagnostics",
                        children: [
                            PolyglotPanelNode(id: "a1", kind: .label, text: "Zero warnings"),
                        ]
                    ),
                    PolyglotPanelNode(
                        id: "timeline",
                        kind: .timeline,
                        title: "Milestones",
                        props: [
                            "items": .array([
                                .object(["title": .string("Strike 1"), "detail": .string("Merged"), "tone": .string("success")]),
                                .object(["title": .string("Strike 4"), "detail": .string("In progress"), "tone": .string("accent")]),
                            ])
                        ]
                    ),
                    PolyglotPanelNode(
                        id: "actions",
                        kind: .actionBar,
                        props: [
                            "actions": .array([
                                .object(["id": .string("ship"), "label": .string("Ship"), "primary": .bool(true), "commandID": .string("release.ship")]),
                                .object(["id": .string("inspect"), "label": .string("Inspect"), "primary": .bool(false), "commandID": .string("release.inspect")]),
                            ])
                        ]
                    ),
                ]
            )
        )
        #expect(doc.isValid)

        let host = NSHostingView(
            rootView: PolyglotPanelNodeView(node: doc.root, store: store, dispatcher: dispatcher)
                .frame(width: 560)
                .environment(\.workshopTheme, theme)
        )
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.height > 40)
    }

    @Test("OpenUILangTranslator streams incremental chunks and converges to a valid PolyglotPanelDocument")
    func openUILangStreamingTranslation() throws {
        let fullSource = """
        kpis = KPIGrid([MetricCard("Debt", "42", delta: "-9", tone: "success"), MetricCard("Latency", "12ms")])
        trend = Chart("Burn-Down", [("S1", 137), ("S5", 94), ("S9", 42)])
        note = Callout("Healthy", "Streaming OpenUI works natively.", tone: "success")
        root = Stack([kpis, trend, note])
        """

        // Incremental prefix streaming must produce valid partial documents without failing on incomplete lines.
        let halfIndex = fullSource.index(fullSource.startIndex, offsetBy: fullSource.count / 2)
        let partial = OpenUILangTranslator.translate(String(fullSource[..<halfIndex]), panelID: "live.panel", revision: 1)
        #expect(partial != nil)
        #expect(partial?.isValid == true)

        let complete = try #require(OpenUILangTranslator.translate(fullSource, panelID: "live.panel", revision: 2))
        #expect(complete.isValid)
        #expect(complete.root.kind == .column)
        let children = complete.root.children ?? []
        #expect(children.map(\.kind) == [.kpiGrid, .chart, .callout])
        #expect(children.first?.children?.count == 2)
    }

    @MainActor
    @Test("A2UITranslator translates surfaceUpdate + dataModelUpdate + beginRendering into PolyglotPanelDocument and projection patches")
    func a2uiTranslation() throws {
        let a2uiJSON = """
        {
          "surfaceId": "build.status",
          "beginRendering": { "root": "main" },
          "dataModelUpdate": {
            "contents": { "latency": "38 ms", "delta": "-10%" }
          },
          "surfaceUpdate": {
            "components": [
              { "id": "main", "component": { "Column": { "children": ["m1", "c1"] } } },
              { "id": "m1", "component": { "MetricCard": { "label": "P95", "value": "42 ms", "bind": "$.latency" } } },
              { "id": "c1", "component": { "Callout": { "title": "Status", "text": "Synced", "tone": "success" } } }
            ]
          }
        }
        """
        let translated = try #require(A2UITranslator.translate(a2uiJSON, revision: 1))
        #expect(translated.document.isValid)
        #expect(translated.document.panelID == "build.status")
        #expect(translated.document.root.id == "main")
        #expect(translated.document.root.children?.map(\.kind) == [.metricCard, .callout])
        #expect(!translated.patches.isEmpty)

        let store = PanelProjectionStore()
        for patch in translated.patches {
            store.apply(patch)
        }
        let binding = try #require(translated.document.root.children?.first?.binding)
        #expect(store.resolveText(binding, default: "42 ms") == "38 ms")
    }

    @Test("OpenUIFenceExtractor splits prose and fenced openui/a2ui blocks including live incomplete fences")
    func openUIFenceExtraction() {
        let markdown = """
        Here is your summary:

        ```openui
        note = Callout("Done", "All green", tone: "success")
        root = Stack([note])
        ```

        Next steps below.
        """
        let segments = OpenUIFenceExtractor.extract(from: markdown)
        #expect(segments.count == 3)
        if case .markdown(let lead) = segments[0] {
            #expect(lead.contains("Here is your summary:"))
        } else {
            Issue.record("Expected leading markdown segment")
        }
        if case .generativeUI(let format, let source, let isClosed) = segments[1] {
            #expect(format == "openui")
            #expect(source.contains("Callout"))
            #expect(isClosed)
        } else {
            Issue.record("Expected openui segment")
        }
        if case .markdown(let trail) = segments[2] {
            #expect(trail.contains("Next steps below."))
        } else {
            Issue.record("Expected trailing markdown segment")
        }

        // Unclosed live streaming fence still extracts cleanly
        let streaming = "Intro\n```openui\nnote = Callout(\"Live\", \"Streaming\")"
        let liveSegments = OpenUIFenceExtractor.extract(from: streaming)
        #expect(liveSegments.count == 2)
        if case .generativeUI(let format, _, let isClosed) = liveSegments[1] {
            #expect(format == "openui")
            #expect(!isClosed)
        } else {
            Issue.record("Expected live openui segment")
        }
    }
}
