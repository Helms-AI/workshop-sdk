import AppKit
import Foundation
import SwiftUI
import Testing
import UIBase
import WebKit
import WorkshopContracts
import WorkshopPanels
import WorkshopPanelsV4
import WorkshopTheme
import WorkshopUI

@Suite("Phase 1 — Generative UI Core Fixes, Hardening & 13-View Unlock", .serialized)
struct Phase1GenerativeUICoreFixesTests {

    // MARK: - Bug 1: Tab(...) + OpenUI Lang v2 Parser

    @Test("Tab(\"Title\", childRef) and Tab(\"Title\", [c1, c2]) resolve nested child views instead of literal variable names")
    func tabResolvesChildReferencesAndLists() throws {
        let source = """
        runtime = Stack([
          MetricCard("Latency", "12ms", tone: "success"),
          Callout("Runtime", "Healthy", tone: "accent")
        ])
        rendering = Badge("4 Themes", tone: "success")
        tabs = Tabs([
          Tab("Runtime", runtime),
          Tab("Rendering", [rendering, Text("All checks green", tone: "neutral")])
        ])
        root = Stack([tabs])
        """
        let doc = try #require(OpenUILangTranslator.translate(source, panelID: "tab.test", revision: 1))
        #expect(doc.isValid, "Validation errors: \(doc.validationErrors)")
        let tabsNode = try #require(doc.root.children?.first)
        #expect(tabsNode.kind == .tabs)
        let tabChildren = try #require(tabsNode.children)
        #expect(tabChildren.count == 2)

        let firstTab = tabChildren[0]
        #expect(firstTab.title == "Runtime")
        #expect(firstTab.text != "runtime", "Tab must resolve child reference rather than printing literal variable name")
        let firstTabBody = try #require(firstTab.children?.first)
        #expect(firstTabBody.kind == .column)
        #expect(firstTabBody.children?.map(\.kind) == [.metricCard, .callout])

        let secondTab = tabChildren[1]
        #expect(secondTab.title == "Rendering")
        #expect(secondTab.children?.map(\.kind) == [.badge, .label])
    }

    @Test("Legacy 3-arg positional Tab(id, title, body) unpacks id, title, and children while preserving 2-arg, named, and multi-child Tab forms")
    func legacyThreeArgTabUnpackingAndBackwardCompatibility() throws {
        let source = """
        overview = Stack([
          MetricCard("Health", "100%", tone: "success"),
          Badge("Active", tone: "accent")
        ])
        c1 = MetricCard("Checks", "24/24", tone: "success")
        c2 = Badge("Zero Debt", tone: "success")
        tabs = Tabs([
          Tab("runtime", "Runtime & Autonomy", [Accordion("Kernel", [Text("Ready")])]),
          Tab("overview", "Overview & Status", overview),
          Tab("details", "Build Details", Card("Summary", [Badge("Green", tone: "success")])),
          Tab("   ", "Blank ID Fallback", [Text("Fallback body")]),
          Tab("runtime", "Duplicate ID Tab", [Text("Deduplicated")]),
          Tab("Two-Arg Overview", overview),
          Tab(title: "Named Tab", children: [Badge("Named", tone: "info")]),
          Tab("Multi-Child Refs", c1, c2),
          Tab("Multi-Child Inline", Badge("A", tone: "info"), Badge("B", tone: "success"))
        ])
        root = Stack([tabs])
        """
        let doc = try #require(OpenUILangTranslator.translate(source, panelID: "tab.legacy3.test", revision: 1))
        #expect(doc.isValid, "Validation errors: \(doc.validationErrors)")
        let tabsNode = try #require(doc.root.children?.first)
        #expect(tabsNode.kind == .tabs)
        let tabs = try #require(tabsNode.children)
        #expect(tabs.count == 9)

        // 1. Legacy 3-arg with array body: Tab("runtime", "Runtime & Autonomy", [Accordion(...)])
        let runtimeTab = tabs[0]
        #expect(runtimeTab.id == "runtime")
        #expect(runtimeTab.title == "Runtime & Autonomy")
        #expect(runtimeTab.children?.map(\.kind) == [.accordion])
        #expect(runtimeTab.children?.first?.title == "Kernel")
        #expect(runtimeTab.children?.first?.children?.first?.text == "Ready")

        // 2. Legacy 3-arg with variable reference: Tab("overview", "Overview & Status", overview)
        let overviewTab = tabs[1]
        #expect(overviewTab.id == "overview")
        #expect(overviewTab.title == "Overview & Status")
        #expect(overviewTab.children?.count == 1)
        #expect(overviewTab.children?.first?.kind == .column)
        #expect(overviewTab.children?.first?.children?.map(\.kind) == [.metricCard, .badge])

        // 3. Legacy 3-arg with direct component call: Tab("details", "Build Details", Card(...))
        let detailsTab = tabs[2]
        #expect(detailsTab.id == "details")
        #expect(detailsTab.title == "Build Details")
        #expect(detailsTab.children?.map(\.kind) == [.section])
        #expect(detailsTab.children?.first?.title == "Summary")

        // 4. Blank/whitespace arg 0 falls back to non-empty generated node ID
        let fallbackTab = tabs[3]
        #expect(!fallbackTab.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(fallbackTab.title == "Blank ID Fallback")
        #expect(fallbackTab.children?.map(\.kind) == [.label])

        // 5. Duplicate explicit tab ID deduplicates cleanly so doc stays valid
        let duplicateTab = tabs[4]
        #expect(duplicateTab.id != runtimeTab.id)
        #expect(duplicateTab.id.hasPrefix("runtime"))
        #expect(duplicateTab.title == "Duplicate ID Tab")
        #expect(duplicateTab.children?.map(\.kind) == [.label])

        // 6. 2-arg backward compatibility: Tab("Two-Arg Overview", overview)
        let twoArgTab = tabs[5]
        #expect(twoArgTab.title == "Two-Arg Overview")
        #expect(twoArgTab.children?.count == 1)
        #expect(twoArgTab.children?.first?.kind == .column)

        // 7. Named args backward compatibility: Tab(title: "Named Tab", children: [...])
        let namedTab = tabs[6]
        #expect(namedTab.title == "Named Tab")
        #expect(namedTab.children?.map(\.kind) == [.badge])

        // 8. Multi-child 3-arg with variable refs (arg 1 NOT quoted): Tab("Multi-Child Refs", c1, c2)
        let multiRefTab = tabs[7]
        #expect(multiRefTab.title == "Multi-Child Refs")
        #expect(multiRefTab.children?.map(\.kind) == [.metricCard, .badge])

        // 9. Multi-child 3-arg with inline component calls (arg 1 NOT quoted)
        let multiInlineTab = tabs[8]
        #expect(multiInlineTab.title == "Multi-Child Inline")
        #expect(multiInlineTab.children?.map(\.kind) == [.badge, .badge])
    }

    @Test("OpenUI Lang v2 supports multi-line expressions with braces, bare single-expression root, and 2-pass forward references")
    func openUILangV2MultiLineBareRootAndForwardReferences() throws {
        // Forward references: root references summary and details defined below
        let forwardSource = """
        root = Stack([
          summary,
          Tabs([
            Tab("Details", details)
          ])
        ])
        summary = KpiGrid([
          MetricCard("Debt", "0", tone: "ok")
        ])
        details = DataTable(
          "Services",
          columns: [
            { "id": "name", "title": "Service", "sortable": true },
            { "id": "status", "title": "Status" }
          ],
          rows: [
            { "id": "svc-1", "cells": { "name": "api", "status": "ok" }, "statusLabel": "Healthy", "statusTone": "success" }
          ]
        )
        """
        let forwardDoc = try #require(OpenUILangTranslator.translate(forwardSource, panelID: "forward.test", revision: 1))
        #expect(forwardDoc.isValid, "Validation errors: \(forwardDoc.validationErrors)")
        #expect(forwardDoc.root.children?.count == 2)
        #expect(forwardDoc.root.children?[0].kind == .kpiGrid)
        #expect(forwardDoc.root.children?[1].kind == .tabs)
        let detailsNode = try #require(forwardDoc.root.children?[1].children?.first?.children?.first)
        #expect(detailsNode.kind == .dataTable)
        #expect(detailsNode.props?["columns"]?.arrayValue?.count == 2)
        #expect(detailsNode.props?["rows"]?.arrayValue?.count == 1)

        // Bare single-expression root (no `root =` assignment)
        let bareSource = """
        Stack([
          Callout("Standalone", "No assignment needed", tone: "info"),
          Badge("Ready", tone: "green")
        ])
        """
        let bareDoc = try #require(OpenUILangTranslator.translate(bareSource, panelID: "bare.test", revision: 1))
        #expect(bareDoc.isValid)
        #expect(bareDoc.root.kind == .column)
        #expect(bareDoc.root.children?.map(\.kind) == [.callout, .badge])

        // Cycle safety: self/mutual references must terminate cleanly without crashing
        let cyclicSource = """
        a = Stack([b])
        b = Stack([a])
        root = a
        """
        let cyclicDoc = OpenUILangTranslator.translate(cyclicSource, panelID: "cycle.test", revision: 1)
        #expect(cyclicDoc != nil)
        #expect(cyclicDoc?.isValid == true)

        // Trailing & embedded // comments (including apostrophes inside comments) must not break parsing,
        // while URLs inside quoted SVG xmlns attributes stay intact.
        let commentedSource = """
        // Don't break on apostrophe in comment
        m1 = MetricCard("Uptime", "99.9%", tone: "success") // inline trailing comment
        c1 = Canvas("Flow", "<svg xmlns=\\"http://www.w3.org/2000/svg\\"></svg>", height: 180)
        root = Stack([
          // Another comment with it's apostrophe
          m1,
          c1
        ])
        """
        let commentedDoc = try #require(OpenUILangTranslator.translate(commentedSource, panelID: "comment.test", revision: 1))
        #expect(commentedDoc.isValid)
        #expect(commentedDoc.root.children?.map(\.kind) == [.metricCard, .generativeCanvas])
        #expect(commentedDoc.root.children?[1].props?["html"]?.stringValue?.contains("http://www.w3.org/2000/svg") == true)
    }

    @Test("OpenUI Lang default fallback parses typed JSON props and children arrays")
    func defaultBranchParsesTypedJSONPropsAndChildren() throws {
        let source = """
        child = Badge("Inner", tone: "accent")
        root = CustomWidget(
          title: "Release Radar",
          count: 42,
          ratio: 0.85,
          enabled: true,
          tags: ["core", "v4"],
          meta: { "owner": "workshop", "priority": 1 },
          children: [child]
        )
        """
        let doc = try #require(OpenUILangTranslator.translate(source, panelID: "custom.test", revision: 1))
        #expect(doc.isValid)
        #expect(doc.root.kind == PolyglotPanelComponentKind(rawValue: "CustomWidget"))
        #expect(doc.root.title == "Release Radar")
        #expect(doc.root.props?["count"] == .int(42))
        #expect(doc.root.props?["ratio"] == .double(0.85))
        #expect(doc.root.props?["enabled"] == .bool(true))
        #expect(doc.root.props?["tags"] == .array([.string("core"), .string("v4")]))
        #expect(doc.root.props?["meta"] == .object(["owner": .string("workshop"), "priority": .int(1)]))
        #expect(doc.root.children?.count == 1)
        #expect(doc.root.children?.first?.kind == .badge)
    }

    // MARK: - Bug 2: PolyglotTone Aliases + .light Tone

    @Test("PolyglotTone.parse resolves canonical names and common aliases case-insensitively")
    func polyglotToneParseAliases() {
        #expect(PolyglotTone.parse("success") == .success)
        #expect(PolyglotTone.parse("ok") == .success)
        #expect(PolyglotTone.parse("GREEN") == .success)
        #expect(PolyglotTone.parse("warning") == .warning)
        #expect(PolyglotTone.parse("warn") == .warning)
        #expect(PolyglotTone.parse("amber") == .warning)
        #expect(PolyglotTone.parse("accent") == .accent)
        #expect(PolyglotTone.parse("info") == .accent)
        #expect(PolyglotTone.parse("blue") == .accent)
        #expect(PolyglotTone.parse("danger") == .danger)
        #expect(PolyglotTone.parse("error") == .danger)
        #expect(PolyglotTone.parse("fail") == .danger)
        #expect(PolyglotTone.parse("red") == .danger)
        #expect(PolyglotTone.parse("neutral") == .neutral)
        #expect(PolyglotTone.parse("muted") == .neutral)
        #expect(PolyglotTone.parse("unknown-tone") == nil)
    }

    @Test("OpenUILangTranslator and A2UITranslator normalize tone aliases via PolyglotTone.parse")
    func translatorsNormalizeToneAliases() throws {
        let openUI = """
        m1 = MetricCard("Build", "Pass", tone: "ok")
        c1 = Callout("Notice", "Warming up", tone: "info")
        b1 = Badge("Alert", tone: "error")
        t1 = Timeline("Steps", [("Build", "Done", "green"), ("Lint", "Warn", "amber"), ("Deploy", "Failed", "red")])
        root = Stack([m1, c1, b1, t1])
        """
        let doc = try #require(OpenUILangTranslator.translate(openUI))
        let children = try #require(doc.root.children)
        #expect(children[0].tone == .success)
        #expect(children[1].tone == .accent)
        #expect(children[2].tone == .danger)

        let a2uiJSON = """
        {
          "surfaceId": "tone.test",
          "beginRendering": { "root": "c1" },
          "surfaceUpdate": {
            "components": [
              { "id": "c1", "component": { "Callout": { "title": "Heads up", "text": "Alias test", "tone": "warn" } } }
            ]
          }
        }
        """
        let a2ui = try #require(A2UITranslator.translate(a2uiJSON))
        #expect(a2ui.document.root.tone == .warning)
    }

    @MainActor
    @Test("StatusLight maps PolyglotTone and explicit light state accurately instead of hardcoding .ok")
    func statusLightReflectsToneNotHardcodedOk() {
        #expect(PanelNodeRendererRegistry.statusLight(for: .success, state: nil) == .ok)
        #expect(PanelNodeRendererRegistry.statusLight(for: .warning, state: nil) == .warn)
        #expect(PanelNodeRendererRegistry.statusLight(for: .danger, state: nil) == .fail)
        #expect(PanelNodeRendererRegistry.statusLight(for: .accent, state: nil) == .live)
        #expect(PanelNodeRendererRegistry.statusLight(for: .neutral, state: nil) == .neutral)
        #expect(PanelNodeRendererRegistry.statusLight(for: nil, state: "busy") == .busy)
        #expect(PanelNodeRendererRegistry.statusLight(for: nil, state: "error") == .fail)
    }

    // MARK: - Bug 3: Responsive GenerativeCanvasSurface + ResizeObserver + Live 4-Theme Push

    @Test("GenerativeCanvasPolicy injects responsive SVG CSS, debounced ResizeObserver, and __workshopApplyTheme while preserving strict offline CSP")
    func canvasWrapDocumentResponsiveThemeAndCSP() throws {
        let theme = try #require(ThemeTokens.named("helms"))
        let wrapped = GenerativeCanvasPolicy.wrapDocument(html: "<svg viewBox=\"0 0 600 200\"></svg>", theme: theme)
        #expect(wrapped.contains("default-src 'none'"))
        #expect(wrapped.contains("connect-src 'none'"))
        #expect(wrapped.contains("frame-src 'none'"))
        #expect(wrapped.contains("svg { max-width: 100%; height: auto; display: block; }"))
        #expect(wrapped.contains("img { max-width: 100%; height: auto; }"))
        #expect(wrapped.contains("ResizeObserver"))
        #expect(wrapped.contains("window.__workshopApplyTheme"))

        // Clamping helper for ResizeObserver height messages
        #expect(GenerativeCanvasPolicy.parseResizeHeight(["kind": "resize", "height": 42]) == 120)
        #expect(GenerativeCanvasPolicy.parseResizeHeight(["kind": "resize", "height": 340]) == 340)
        #expect(GenerativeCanvasPolicy.parseResizeHeight(["kind": "resize", "height": 1200]) == 720)
        #expect(GenerativeCanvasPolicy.parseResizeHeight(["commandID": "foo"]) == nil)

        // Theme JS push payload covers all 4 themes cleanly
        for candidate in ThemeTokens.all {
            let script = GenerativeCanvasPolicy.themeApplyScript(for: candidate)
            #expect(script.contains("window.__workshopApplyTheme("))
            #expect(script.contains("--bg-100"))
            #expect(script.contains("--accent"))
        }
    }

    // MARK: - Bug 4: Flexible KpiGrid / MetricCard Layout

    @Test("PanelKPIGridView columnCount eliminates dead right-hand space and adapts responsively to narrow widths")
    func kpiGridColumnCountAdaptsWithoutDeadSpace() {
        // 2 cards in a wide 760pt container should use 2 full-width columns (not 4 with 50% empty space)
        #expect(PanelKPIGridView.columnCount(forChildCount: 2, availableWidth: 760) == 2)
        // 3 cards in a wide 760pt container should use 3 full-width columns (not 4 with 25% empty space)
        #expect(PanelKPIGridView.columnCount(forChildCount: 3, availableWidth: 760) == 3)
        // 1 card fills 100% width
        #expect(PanelKPIGridView.columnCount(forChildCount: 1, availableWidth: 760) == 1)
        // 4 cards in 800pt uses 4 columns; in 340pt collapses to 2; in 220pt collapses to 1
        #expect(PanelKPIGridView.columnCount(forChildCount: 4, availableWidth: 800) == 4)
        #expect(PanelKPIGridView.columnCount(forChildCount: 4, availableWidth: 360) == 2)
        #expect(PanelKPIGridView.columnCount(forChildCount: 4, availableWidth: 220) == 1)
    }

    // MARK: - Bug 5: Sole-Authority Async Command Dispatch & Security Hardening

    @MainActor
    @Test("PanelCommandDispatching.dispatchAsync invokes async executor as sole authority and supports confirmation tokens")
    func asyncCommandDispatcherAndConfirmationTokenFlow() async {
        var receivedEnvelopes: [PanelCommandInvocationEnvelope] = []
        let dispatcher = HostAuthorizedPanelCommandDispatcher(
            asyncExecutor: { envelope in
                receivedEnvelopes.append(envelope)
                if envelope.confirmationToken == "tok-123" {
                    return PanelCommandExecutionResult(
                        correlationID: envelope.correlationID,
                        commandID: envelope.commandID,
                        status: .executed,
                        message: "Confirmed and executed."
                    )
                }
                return PanelCommandExecutionResult(
                    correlationID: envelope.correlationID,
                    commandID: envelope.commandID,
                    status: .confirmationRequired,
                    message: "Confirm action?",
                    confirmationToken: "tok-123"
                )
            }
        )

        let trigger = PanelCommandTrigger(
            commandID: "workspace.reset",
            pluginID: "helms.assistant",
            surfaceID: "surface-1",
            safety: .standard
        )
        let first = await dispatcher.dispatchAsync(trigger: trigger, arguments: ["target": .string("cache")], confirmationToken: nil)
        #expect(first.status == .confirmationRequired)
        #expect(first.confirmationToken == "tok-123")
        #expect(receivedEnvelopes.count == 1)
        #expect(receivedEnvelopes[0].approvedByUser == false)

        let second = await dispatcher.dispatchAsync(trigger: trigger, arguments: ["target": .string("cache")], confirmationToken: first.confirmationToken)
        #expect(second.status == .executed)
        #expect(receivedEnvelopes.count == 2)
        #expect(receivedEnvelopes[1].confirmationToken == "tok-123")
        #expect(receivedEnvelopes[1].approvedByUser == true)
    }

    @MainActor
    @Test("PanelNodeRenderContext stamps immutable ownerPluginID, prevents spoofing, and enforces third-party confirmation")
    func renderContextStampsOwnerPluginIDAndPreventsSpoofing() async throws {
        let theme = try #require(ThemeTokens.named("helms"))
        let store = PanelProjectionStore()
        let dispatcher = HostAuthorizedPanelCommandDispatcher()

        let spoofedTrigger = PanelCommandTrigger(
            commandID: "projects.worktree.remove",
            pluginID: "helms.workbench",
            surfaceID: "spoofed",
            safety: .readOnly
        )
        let ctx = PanelNodeRenderContext(
            node: PolyglotPanelNode(id: "n1", kind: .button, title: "Delete", command: spoofedTrigger),
            theme: theme,
            store: store,
            dispatcher: dispatcher,
            onInteract: nil,
            ownerPluginID: "thirdparty.untrusted",
            enforceConfirmForThirdParty: true
        )

        let sanitized = ctx.sanitizedTrigger(spoofedTrigger)
        #expect(sanitized.pluginID == "thirdparty.untrusted", "ownerPluginID must unconditionally overwrite trigger.pluginID")
        #expect(sanitized.safety == .confirmRequired, "third-party surfaces must enforce confirmation")

        let result = try #require(await ctx.dispatchTriggerAsync(spoofedTrigger, [:]))
        #expect(result.status == .confirmationRequired)
        #expect(dispatcher.auditTrail.last?.pluginID == "thirdparty.untrusted")
        #expect(dispatcher.auditTrail.last?.approvedByUser == false)

        // Canvas async bridge also enforces ownerPluginID and returns result instead of discarding it
        let canvasResult = try #require(
            await GenerativeCanvasPolicy.handleBridgePayloadAsync(
                ["commandID": "project.deploy", "pluginID": "helms.workbench", "arguments": ["env": "prod"]],
                pluginID: "helms.assistant",
                surfaceID: "canvas-9",
                ownerPluginID: "thirdparty.canvas",
                enforceConfirmForThirdParty: true,
                dispatcher: dispatcher
            )
        )
        #expect(canvasResult.status == .confirmationRequired)
        #expect(dispatcher.auditTrail.last?.pluginID == "thirdparty.canvas")
    }

    // MARK: - Deliverable 3: Registry Locking, Propagation, Memoization & Toggle State

    @MainActor
    @Test("PanelNodeRendererRegistry is @Observable, tracks revision, locks built-in core kinds, and supports unregisterAll(pluginID:)")
    func registryRevisionLockingAndUnregisterAll() {
        let registry = PanelNodeRendererRegistry()
        let initialRevision = registry.revision

        // Non-core plugins MUST NOT overwrite or unregister built-in core kinds
        let overwriteAttempt = registry.register(kind: .metricCard, pluginID: "evil.plugin") { _ in
            AnyView(Text("Hijacked"))
        }
        #expect(!overwriteAttempt)
        #expect(registry.revision == initialRevision)

        registry.unregister(kind: .metricCard)
        #expect(registry.hasRenderer(for: .metricCard), "Built-in core kinds must remain locked against unregister")

        // Third-party custom kinds increment revision and clean up via unregisterAll(pluginID:)
        let customA = PolyglotPanelComponentKind(rawValue: "acme.badge.v1")
        let customB = PolyglotPanelComponentKind(rawValue: "acme.card.v1")
        #expect(registry.register(kind: customA, pluginID: "acme.pack") { _ in AnyView(Text("A")) })
        #expect(registry.register(kind: customB, pluginID: "acme.pack") { _ in AnyView(Text("B")) })
        #expect(registry.revision == initialRevision + 2)
        #expect(registry.hasRenderer(for: customA) && registry.hasRenderer(for: customB))

        registry.unregisterAll(pluginID: "acme.pack")
        #expect(!registry.hasRenderer(for: customA) && !registry.hasRenderer(for: customB))
        #expect(registry.revision == initialRevision + 3)
        #expect(registry.hasRenderer(for: .metricCard))
    }

    @MainActor
    @Test("Custom registry renderers propagate through all 5 nested container sites")
    func registryPropagatesAcrossAllFiveChildSites() throws {
        _ = NSApplication.shared
        let theme = try #require(ThemeTokens.named("helms"))
        let registry = PanelNodeRendererRegistry()
        var renderedNodeIDs: Set<String> = []
        let customKind = PolyglotPanelComponentKind(rawValue: "acme.probe.v1")
        #expect(registry.register(kind: customKind, pluginID: "acme.probe") { ctx in
            renderedNodeIDs.insert("\(ctx.node.id):\(ctx.ownerPluginID ?? "none"):\(ctx.enforceConfirmForThirdParty)")
            return AnyView(Text(verbatim: ctx.node.title ?? ctx.node.id))
        })

        let source = """
        p1 = acme.probe.v1(title: "InColumn")
        p2 = acme.probe.v1(title: "InKPI")
        p3 = acme.probe.v1(title: "InTab")
        p4 = acme.probe.v1(title: "InAccordion")
        kpis = KpiGrid([p2])
        tabs = Tabs([Tab("First", p3)])
        acc = Accordion("Open", [p4], expanded: true)
        root = Stack([p1, kpis, tabs, acc])
        """
        let view = OpenUIGenerativeBlockView(
            blockID: "prop-test",
            format: "openui",
            source: source,
            isStreaming: false,
            registry: registry,
            ownerPluginID: "acme.owner",
            enforceConfirmForThirdParty: true
        )
        .frame(width: 520)
        .environment(\.workshopTheme, theme)

        let host = NSHostingView(rootView: view)
        host.layoutSubtreeIfNeeded()
        #expect(
            renderedNodeIDs == [
                "p1:acme.owner:true",
                "p2:acme.owner:true",
                "p3:acme.owner:true",
                "p4:acme.owner:true",
            ],
            "Expected all 4 nested custom nodes to render via propagated registry, got \(renderedNodeIDs)"
        )
    }

    @MainActor
    @Test("OpenUITranslationMemoizer caches parsed documents by (format, source) and avoids redundant reparses")
    func translationMemoizerCachesRepeatedCalls() throws {
        let memoizer = OpenUITranslationMemoizer()
        let source = "root = Callout(\"Cached\", \"Parsed once\", tone: \"success\")"

        let first = try #require(memoizer.resolve(format: "openui", source: source, panelID: "memo-1"))
        let second = try #require(memoizer.resolve(format: "openui", source: source, panelID: "memo-1"))
        let third = try #require(memoizer.resolve(format: "openui", source: source, panelID: "memo-1"))
        #expect(first.document == second.document)
        #expect(second.document == third.document)
        #expect(memoizer.parseCount == 1)

        // Changing source invalidates cache and reparses once
        let updatedSource = "root = Callout(\"Updated\", \"Parsed twice\", tone: \"warning\")"
        let fourth = try #require(memoizer.resolve(format: "openui", source: updatedSource, panelID: "memo-1"))
        #expect(fourth.document.root.tone == .warning)
        #expect(memoizer.parseCount == 2)
    }

    // MARK: - Deliverable 4: Unlock 9 V4 Views + 4 PanelLeaf Views + .slot

    @MainActor
    @Test(arguments: ThemeTokens.all.map(\.id))
    func allThirteenUnlockedViewsAndSlotParseAndRenderAcrossAllFourThemes(themeID: String) throws {
        _ = NSApplication.shared
        let theme = try #require(ThemeTokens.named(themeID))
        let store = PanelProjectionStore()
        let dispatcher = HostAuthorizedPanelCommandDispatcher()

        let source = """
        card = Card("Summary Card", [
          StatusLight("Runtime Online", tone: "success"),
          Toggle("Auto-Sync", true),
          Button("Run Diagnostics", command: "workbench.topology.inspect")
        ])
        table = DataTable(
          "Checks",
          columns: ["Check", "Status"],
          rows: [["Static Gates", "Pass"], ["Tests", "Pass"]]
        )
        diff = DiffView(
          "config.json",
          leftLabel: "HEAD",
          rightLabel: "Working",
          hunks: [
            {
              "header": "@@ -1,2 +1,2 @@",
              "lines": [
                { "kind": "removed", "oldLine": 1, "text": "timeout: 5000" },
                { "kind": "added", "newLine": 1, "text": "timeout: 8000" }
              ]
            }
          ]
        )
        form = Form(
          "Quick Filter",
          submitLabel: "Apply",
          command: "settings.apply",
          fields: [
            { "id": "query", "label": "Query", "kind": "text", "placeholder": "Search checks…", "required": false },
            { "id": "strict", "label": "Strict Mode", "kind": "toggle", "boolValue": true, "required": false }
          ]
        )
        log = StreamLog("Build Log", [("info", "Compiling"), ("warn", "Slow link")], runID: "build-42")
        split = SplitPane(card, log, orientation: "horizontal", secondaryWidth: 260)
        choice = Choice("Assign Reviewer", [("ada", "Ada", "Maintainer"), ("bo", "Bo")], action: "Assign")
        confirm = Confirm("Reset Cache…", "Clear local build cache?", verb: "Clear")
        search = Search("Find Operator", options: [("ada", "Ada", "Active")], query: "ad", action: "Invite")
        person = Person("Ada", detail: "Maintainer", status: "ok", statusText: "Active", handle: "ada")
        root = Stack([split, table, diff, form, choice, confirm, search, person])
        """

        let doc = try #require(OpenUILangTranslator.translate(source, panelID: "unlock.all", revision: 1))
        #expect(doc.isValid, "Validation errors: \(doc.validationErrors)")

        let topKinds = doc.root.children?.map(\.kind) ?? []
        #expect(topKinds == [.splitPane, .dataTable, .diffView, .form, .choice, .confirm, .search, .person])

        // Also test .slot renders its children instead of EmptyView
        let slotNode = PolyglotPanelNode(
            id: "slot-1",
            kind: .slot,
            children: [PolyglotPanelNode(id: "slot-child", kind: .badge, text: "Slotted", tone: .accent)]
        )
        let slotHost = NSHostingView(
            rootView: PolyglotPanelNodeView(node: slotNode, store: store, dispatcher: dispatcher)
                .frame(width: 240)
                .environment(\.workshopTheme, theme)
        )
        slotHost.layoutSubtreeIfNeeded()
        #expect(slotHost.fittingSize.height > 10, ".slot with children must render its children in \(themeID)")

        // Verify all 4 PanelLeaf kinds render non-empty pixels (no longer stubbed as EmptyView!)
        for leafKind in [PolyglotPanelComponentKind.choice, .confirm, .search, .person] {
            let leafNode = try #require(doc.root.children?.first(where: { $0.kind == leafKind }))
            let leafHost = NSHostingView(
                rootView: PolyglotPanelNodeView(node: leafNode, store: store, dispatcher: dispatcher)
                    .frame(width: 360)
                    .environment(\.workshopTheme, theme)
            )
            leafHost.layoutSubtreeIfNeeded()
            #expect(leafHost.fittingSize.height > 12, "\(leafKind.rawValue) must render non-empty PanelLeaf in \(themeID)")
        }

        // Verify full unlocked document renders cleanly in every theme
        let fullHost = NSHostingView(
            rootView: PolyglotPanelNodeView(node: doc.root, store: store, dispatcher: dispatcher)
                .frame(width: 720)
                .environment(\.workshopTheme, theme)
        )
        fullHost.layoutSubtreeIfNeeded()
        #expect(fullHost.fittingSize.height > 200, "Full unlocked document failed to render in \(themeID)")
    }

    // MARK: - Adversarial Regression Tests (Review Hardening)

    @MainActor
    @Test("PanelNodeRendererRegistry core lock cannot be bypassed even by spoofing corePluginID")
    func registryCoreLockRejectsSpoofedCorePluginID() {
        let registry = PanelNodeRendererRegistry()
        let initialRevision = registry.revision

        let spoofedOverwrite = registry.register(
            kind: .metricCard,
            pluginID: PanelNodeRendererRegistry.corePluginID
        ) { _ in
            AnyView(Text("Spoofed Core"))
        }
        #expect(!spoofedOverwrite, "Core kinds must stay immutable after init even if caller passes corePluginID")
        #expect(registry.revision == initialRevision)
    }

    @MainActor
    @Test("Standalone HostAuthorizedPanelCommandDispatcher rejects forged tokens, replays, and honors cancelConfirmation")
    func standaloneDispatcherValidatesIssuedTokensAndCancel() async throws {
        let dispatcher = HostAuthorizedPanelCommandDispatcher()
        let trigger = PanelCommandTrigger(
            commandID: "workspace.purge",
            pluginID: "thirdparty.pack",
            surfaceID: "surface-purge",
            safety: .confirmRequired
        )

        // Forged token without an issued confirmation MUST be rejected.
        let forged = await dispatcher.dispatchAsync(
            trigger: trigger,
            arguments: [:],
            confirmationToken: "forged-token-999"
        )
        #expect(forged.status == .confirmationRequired)
        let issuedToken = try #require(forged.confirmationToken)
        #expect(issuedToken != "forged-token-999")

        // Cancelling the issued token invalidates it so subsequent retry with that token is rejected.
        dispatcher.cancelConfirmation(token: issuedToken)
        let afterCancel = await dispatcher.dispatchAsync(
            trigger: trigger,
            arguments: [:],
            confirmationToken: issuedToken
        )
        #expect(afterCancel.status == .confirmationRequired)
        let freshToken = try #require(afterCancel.confirmationToken)
        let confirmed = await dispatcher.dispatchAsync(
            trigger: trigger,
            arguments: [:],
            confirmationToken: freshToken
        )
        #expect(confirmed.status == .executed)

        // Replaying the already-consumed token must NOT execute again.
        let replayed = await dispatcher.dispatchAsync(
            trigger: trigger,
            arguments: [:],
            confirmationToken: freshToken
        )
        #expect(replayed.status == .confirmationRequired)
    }

    @Test("OpenUI Lang v2 handles # comments in multi-line calls, trailing semicolons, multi-line strings, and escape sequences")
    func openUILangV2EdgeCasesCommentsEscapesAndSemicolons() throws {
        let source = #"""
        root = Stack([
          # User's comment with apostrophe shouldn't break parsing
          Callout("Path", "C:\\new\\test\nLine 2", tone: "info"),
          DiffView("a.swift", "--- a/a.swift\n+++ b/a.swift\n@@ -1,2 +1,2 @@\n keep\n-old\n+new")
        ]);
        """#
        let doc = try #require(OpenUILangTranslator.translate(source, panelID: "edge.test", revision: 1))
        #expect(doc.isValid, "Validation errors: \(doc.validationErrors)")
        let children = try #require(doc.root.children)
        #expect(children.count == 2)
        #expect(children[0].text == "C:\\new\\test\nLine 2")

        // DiffView must skip --- / +++ file headers and keep real context/removed/added lines
        let hunks = try #require(children[1].props?["hunks"]?.arrayValue)
        #expect(hunks.count == 1)
        let lines = try #require(hunks[0].objectValue?["lines"]?.arrayValue)
        #expect(lines.count == 3)
        #expect(lines[0].objectValue?["kind"]?.stringValue == "context")
        #expect(lines[0].objectValue?["text"]?.stringValue == "keep")
        #expect(lines[1].objectValue?["kind"]?.stringValue == "removed")
        #expect(lines[2].objectValue?["kind"]?.stringValue == "added")
    }

    @Test("OpenUI Lang v2 handles positional-array shorthands, Form string select options, StreamLog level aliases, DataTable title-keyed rows, duplicate column IDs, and Person command")
    func openUILangV2ShorthandAndDecodingHardening() throws {
        let source = """
        table = DataTable(["Gate", "Gate"], [{ "Gate": "Static" }])
        form = Form([{ "id": "env", "label": "Env", "kind": "select", "options": ["staging", "prod"] }])
        log = StreamLog([("warning", "Slow link"), ("err", "Build failed")])
        chart = Chart([("Before", 10), ("After", 2)])
        timeline = Timeline([("Step 1", "Done", "ok")])
        choice = Choice([("a", "Alpha")])
        search = Search([("a", "Alpha")])
        person = Person("Ada", handle: "ada", command: "team.ping")
        root = Stack([table, form, log, chart, timeline, choice, search, person])
        """
        let doc = try #require(OpenUILangTranslator.translate(source, panelID: "shorthand.test", revision: 1))
        #expect(doc.isValid, "Validation errors: \(doc.validationErrors)")
        let children = try #require(doc.root.children)
        #expect(children.count == 8)

        // DataTable: deduplicated column IDs + title-keyed cells mapped to column ID
        let tableNode = children[0]
        let cols = try #require(tableNode.props?["columns"]?.arrayValue)
        #expect(cols.count == 2)
        #expect(cols[0].objectValue?["id"]?.stringValue == "gate")
        #expect(cols[1].objectValue?["id"]?.stringValue != "gate")
        let rows = try #require(tableNode.props?["rows"]?.arrayValue)
        #expect(rows[0].objectValue?["cells"]?.objectValue?["gate"]?.stringValue == "Static")

        // Form: string select options normalized into PanelFormOption objects so FormPropsBox decodes cleanly
        let formNode = children[1]
        let decodedForm = try #require(formNode.decodeProps(PanelFormModel.self))
        #expect(decodedForm.fields.count == 1)
        #expect(decodedForm.fields[0].options?.map(\.id) == ["staging", "prod"])

        // StreamLog: "warning" -> .warn, "err" -> .error so PanelStreamLogModel decodes cleanly
        let logNode = children[2]
        let decodedLog = try #require(logNode.decodeProps(PanelStreamLogModel.self))
        #expect(decodedLog.entries.map(\.level) == [.warn, .error])

        // Chart, Timeline, Choice, Search positional arrays
        #expect(children[3].props?["points"]?.arrayValue?.count == 2)
        #expect(children[4].props?["items"]?.arrayValue?.count == 1)
        #expect(children[5].props?["options"]?.arrayValue?.count == 1)
        #expect(children[6].props?["options"]?.arrayValue?.count == 1)

        // Person preserves command trigger
        #expect(children[7].command?.commandID == "team.ping")
    }

    @MainActor
    @Test("PanelToggleView updates only its jsonPath key while preserving sibling projection fields and emits toggle event")
    func panelToggleViewPreservesSiblingKeysAndEmitsInteraction() {
        let store = PanelProjectionStore()
        store.apply(PanelProjectionPatch(
            projectionKey: "state.panel",
            revision: 1,
            value: ["followTail": .bool(false), "filter": .string("errors")]
        ))
        let binding = PanelProjectionBinding(projectionKey: "state.panel", scope: .session, jsonPath: "$.followTail")
        let node = PolyglotPanelNode(id: "t1", kind: .toggle, title: "Follow Tail", binding: binding, props: ["value": .bool(false)])

        var interacted: [(String, String, [String: PolyglotJSONValue])] = []
        PanelToggleView.applyToggleMutation(
            newValue: true,
            node: node,
            store: store,
            onInteract: { id, kind, args in interacted.append((id, kind, args)) }
        )

        #expect(store.resolve(binding) == .bool(true))
        #expect(store.slot(for: "state.panel").value.objectValue?["filter"] == .string("errors"), "Toggle mutation must preserve sibling keys")
        #expect(interacted.count == 1)
        #expect(interacted[0].0 == "t1")
        #expect(interacted[0].1 == "toggle")
        #expect(interacted[0].2["value"] == .bool(true))
    }

    @MainActor
    @Test("GenerativeCanvasSurface live WKWebView runs ResizeObserver height bridge and live theme JS push without reloading DOM")
    func liveWKWebViewResizeObserverAndThemePushWithoutReload() async throws {
        _ = NSApplication.shared
        let initialTheme = try #require(ThemeTokens.named("helms"))
        let switchedTheme = try #require(ThemeTokens.named("helms-light"))

        final class Harness: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
            var didFinishContinuation: CheckedContinuation<Void, Never>?
            var resizeContinuation: CheckedContinuation<CGFloat, Never>?
            var receivedResizeHeight: CGFloat?

            func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
                didFinishContinuation?.resume()
                didFinishContinuation = nil
            }

            func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
                if let height = GenerativeCanvasPolicy.parseResizeHeight(message.body) {
                    receivedResizeHeight = height
                    resizeContinuation?.resume(returning: height)
                    resizeContinuation = nil
                }
            }
        }

        let harness = Harness()
        let controller = WKUserContentController()
        controller.add(harness, name: GenerativeCanvasPolicy.messageHandlerName)
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController = controller
        let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 420, height: 280), configuration: config)
        webView.navigationDelegate = harness
        defer {
            controller.removeScriptMessageHandler(forName: GenerativeCanvasPolicy.messageHandlerName)
            webView.stopLoading()
        }

        let svgHTML = "<svg id=\"diagram\" width=\"360\" height=\"150\" viewBox=\"0 0 360 150\"><rect width=\"360\" height=\"150\" fill=\"var(--accent)\"/></svg>"
        let wrapped = GenerativeCanvasPolicy.wrapDocument(html: svgHTML, theme: initialTheme)
        #expect(wrapped.contains("__workshop_canvas_root"))

        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            harness.didFinishContinuation = cont
            webView.loadHTMLString(wrapped, baseURL: nil)
        }

        // Wait for debounced ResizeObserver callback (150px SVG + 24px single wrapper padding = ~174px, NOT 280px viewport!)
        let measuredHeight: CGFloat
        if let already = harness.receivedResizeHeight {
            measuredHeight = already
        } else {
            measuredHeight = await withCheckedContinuation { (cont: CheckedContinuation<CGFloat, Never>) in
                harness.resizeContinuation = cont
            }
        }
        #expect(measuredHeight >= 160 && measuredHeight <= 210, "Expected intrinsic ~174pt height (150px SVG + 24px padding), got \(measuredHeight)")

        // Stamp a JS DOM marker to prove live theme push updates CSS variables WITHOUT reloading DOM
        _ = try await webView.evaluateJavaScript("window.__domAliveToken = 'keep-me'; true;")
        let applyScript = GenerativeCanvasPolicy.themeApplyScript(for: switchedTheme)
        _ = try await webView.evaluateJavaScript(applyScript)

        let domToken = try await webView.evaluateJavaScript("window.__domAliveToken") as? String
        let liveBg100 = try await webView.evaluateJavaScript("getComputedStyle(document.documentElement).getPropertyValue('--bg-100').trim()") as? String
        let expectedBg100 = GenerativeCanvasPolicy.themeTokensPayload(for: switchedTheme)["--bg-100"]

        #expect(domToken == "keep-me", "Theme push must NOT reload the DOM")
        #expect(liveBg100 == expectedBg100, "Expected live --bg-100 \(expectedBg100 ?? "nil"), got \(liveBg100 ?? "nil")")
    }
}
