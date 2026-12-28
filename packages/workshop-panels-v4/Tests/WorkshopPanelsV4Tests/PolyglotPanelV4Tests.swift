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

@Suite("PolyglotPanel v0.4 Contract & Reactive Store")
struct PolyglotPanelV4ContractTests {
    @Test func supportsCanonicalAndLegacyAliasAndRejectsDowngradedV4Nodes() {
        let metricNode = PolyglotPanelNode(
            id: "latency",
            kind: .metricCard,
            title: "P95 Latency",
            props: ["value": .string("42 ms")]
        )
        let canonical = PolyglotPanelDocument(
            contract: PolyglotPanelContractID.canonical,
            panelID: "ops.panel",
            revision: 1,
            root: metricNode
        )
        let alias = PolyglotPanelDocument(
            contract: PolyglotPanelContractID.legacyAlias,
            panelID: "ops.panel",
            revision: 1,
            root: metricNode
        )
        let downgraded = PolyglotPanelDocument(
            contract: "ade/panel@0.3",
            panelID: "ops.panel",
            revision: 1,
            root: metricNode
        )

        #expect(canonical.isValid)
        #expect(alias.isValid)
        #expect(!downgraded.isValid)
        #expect(downgraded.validationErrors.contains { $0.contains("requires ade/panel@0.4") })
    }

    @Test func rejectsDuplicateIDsAndOverlongFormPlaceholders() {
        let badForm = PolyglotPanelNode(
            id: "root",
            kind: .form,
            props: [
                "fields": .array([
                    .object([
                        "id": .string("f1"),
                        "label": .string("Query"),
                        "kind": .string("text"),
                        "placeholder": .string(String(repeating: "x", count: 45)),
                        "required": .bool(false),
                    ]),
                    .object([
                        "id": .string("f1"),
                        "label": .string("Duplicate"),
                        "kind": .string("text"),
                        "required": .bool(false),
                    ]),
                ])
            ]
        )
        let doc = PolyglotPanelDocument(panelID: "bad", revision: 1, root: badForm)
        #expect(!doc.isValid)
        #expect(doc.validationErrors.contains { $0.contains("duplicate field ID") })
        #expect(doc.validationErrors.contains { $0.contains("placeholder exceeds") })
    }

    @Test func formValidatorEnforcesRequiredRegexAndSelectOptions() {
        let fields: [PanelFormFieldSpec] = [
            PanelFormFieldSpec(
                id: "endpoint",
                label: "Endpoint",
                kind: .text,
                required: true,
                validationPattern: "^https://",
                validationMessage: "Must start with https://"
            ),
            PanelFormFieldSpec(
                id: "env",
                label: "Environment",
                kind: .select,
                required: true,
                options: [PanelFormOption(id: "staging", label: "Staging")]
            ),
            PanelFormFieldSpec(
                id: "confirm",
                label: "Confirm",
                kind: .toggle,
                required: true
            ),
        ]

        let missing = PanelFormValidator.validate(fields: fields, textValues: [:], boolValues: [:])
        #expect(missing["endpoint"] == "Endpoint is required.")
        #expect(missing["env"] == "Environment is required.")
        #expect(missing["confirm"] == "Confirm must be enabled.")

        let badPattern = PanelFormValidator.validate(
            fields: fields,
            textValues: ["endpoint": "http://insecure", "env": "invalid"],
            boolValues: ["confirm": true]
        )
        #expect(badPattern["endpoint"] == "Must start with https://")
        #expect(badPattern["env"] == "Environment selection is unavailable.")
        #expect(badPattern["confirm"] == nil)

        let valid = PanelFormValidator.validate(
            fields: fields,
            textValues: ["endpoint": "https://workshop.helms.ai", "env": "staging"],
            boolValues: ["confirm": true]
        )
        #expect(valid.isEmpty)
    }

    @MainActor
    @Test func projectionStoreUpdatesOnlyBoundSlotWithoutTouchingSiblings() {
        let store = PanelProjectionStore()
        let latencySlot = store.slot(for: "polyglot.metrics.latency")
        let tableSlot = store.slot(for: "polyglot.services.table")
        let binding = PanelProjectionBinding(
            projectionKey: "polyglot.metrics.latency",
            scope: .project,
            jsonPath: "$.value",
            fallbackText: "42 ms"
        )

        #expect(store.resolveText(binding, default: "fallback") == "42 ms")
        #expect(latencySlot.mutationCount == 0)
        #expect(tableSlot.mutationCount == 0)

        let changed = store.apply(PanelProjectionPatch(
            projectionKey: "polyglot.metrics.latency",
            revision: 2,
            value: ["value": .string("38 ms"), "delta": .string("-10%")]
        ))
        #expect(changed)
        #expect(store.resolveText(binding, default: "fallback") == "38 ms")
        #expect(latencySlot.mutationCount == 1)
        #expect(tableSlot.mutationCount == 0, "Sibling projection slot must remain untouched")

        // Identical patch does not trigger spurious mutation
        let duplicate = store.apply(PanelProjectionPatch(
            projectionKey: "polyglot.metrics.latency",
            revision: 3,
            value: ["value": .string("38 ms"), "delta": .string("-10%")]
        ))
        #expect(!duplicate)
        #expect(latencySlot.mutationCount == 1)

        // Stale revision is rejected
        let stale = store.apply(PanelProjectionPatch(
            projectionKey: "polyglot.metrics.latency",
            revision: 1,
            value: ["value": .string("99 ms")]
        ))
        #expect(!stale)
        #expect(store.resolveText(binding, default: "fallback") == "38 ms")
    }

    @MainActor
    @Test func commandDispatcherEnforcesConfirmRequiredAndAuditTrail() {
        let dispatcher = HostAuthorizedPanelCommandDispatcher()
        let confirmTrigger = PanelCommandTrigger(
            commandID: "polyglot.service.restart",
            pluginID: "ref.polyglot-panel",
            surfaceID: "ref.polyglot.workbench",
            safety: .confirmRequired
        )

        let blocked = dispatcher.dispatch(
            trigger: confirmTrigger,
            arguments: ["serviceID": .string("svc-api")],
            approvedByUser: false
        )
        #expect(blocked.status == .confirmationRequired)
        #expect(dispatcher.auditTrail.count == 1)
        #expect(dispatcher.auditTrail[0].correlationID == blocked.correlationID)

        let executed = dispatcher.dispatch(
            trigger: confirmTrigger,
            arguments: ["serviceID": .string("svc-api")],
            approvedByUser: true
        )
        #expect(executed.status == .executed)
        #expect(dispatcher.auditTrail.count == 2)
        #expect(dispatcher.auditTrail[1].approvedByUser == true)
    }
}

@MainActor
@Suite("PolyglotPanel v0.4 Native Renderers")
struct PolyglotPanelV4RendererTests {

    @Test(arguments: ThemeTokens.all.map(\.id))
    func allSixV4ComponentsConformToInspectableComponentAndRenderInEveryTheme(themeID: String) throws {
        let theme = try #require(ThemeTokens.all.first { $0.id == themeID })
        let store = PanelProjectionStore()

        let metric = PanelMetricCardView(
            nodeID: "m1",
            model: PanelMetricCardModel(
                label: "P95 Latency",
                value: "42 ms",
                delta: "-6%",
                trend: .down,
                tone: .success,
                categoryTag: "Runtime",
                detail: "Environment: staging",
                actionLabel: "Inspect"
            ),
            command: PanelCommandTrigger(commandID: "cmd.inspect", pluginID: "p", surfaceID: "s", safety: .readOnly),
            store: store
        )
        #expect(metric.componentDescriptor.atomicLevel == .molecule)

        let table = PanelDataTableView(
            nodeID: "t1",
            model: PanelDataTableModel(
                title: "Services",
                columns: [
                    PanelDataTableColumnSpec(id: "name", title: "Service", minWidth: 140, priority: 3, sortable: true),
                    PanelDataTableColumnSpec(id: "status", title: "Status", minWidth: 100, priority: 2, sortable: true),
                ],
                rows: [
                    PanelDataTableRowData(
                        id: "svc-1",
                        cells: ["name": .string("api-gateway"), "status": .string("Healthy")],
                        statusLabel: "Healthy",
                        statusTone: .success,
                        categoryTag: "Core"
                    )
                ],
                selectedRowID: "svc-1"
            ),
            store: store
        )
        #expect(table.componentDescriptor.atomicLevel == .organism)

        let split = PanelSplitPaneView(
            nodeID: "sp1",
            model: PanelSplitPaneModel(orientation: .horizontal, secondaryWidth: 280, minSecondaryWidth: 220, maxSecondaryWidth: 420, mainMinWidth: 360),
            primary: { Text("Primary") },
            secondary: { Text("Secondary") }
        )
        #expect(split.componentDescriptor.atomicLevel == .template)

        let diff = PanelDiffView(
            nodeID: "d1",
            model: PanelDiffViewModel(
                title: "Config Patch",
                filePath: "config/runtime.json",
                leftLabel: "HEAD",
                rightLabel: "Proposed",
                hunks: [
                    PanelDiffHunk(
                        header: "@@ -1,2 +1,2 @@",
                        lines: [
                            PanelDiffLine(kind: .removed, oldLine: 1, text: "  \"timeoutMs\": 5000"),
                            PanelDiffLine(kind: .added, newLine: 1, text: "  \"timeoutMs\": 8000"),
                        ]
                    )
                ]
            )
        )
        #expect(diff.componentDescriptor.atomicLevel == .organism)

        let form = PanelFormView(
            nodeID: "f1",
            model: PanelFormModel(
                title: "Filter Rules",
                submitLabel: "Apply Filter",
                fields: [
                    PanelFormFieldSpec(id: "query", label: "Query", kind: .text, value: "api", placeholder: "Filter services…", required: true),
                    PanelFormFieldSpec(id: "env", label: "Environment", kind: .select, value: "staging", required: true, options: [PanelFormOption(id: "staging", label: "Staging")]),
                    PanelFormFieldSpec(id: "follow", label: "Follow Tail", kind: .toggle, boolValue: true, required: false),
                ]
            )
        )
        #expect(form.componentDescriptor.atomicLevel == .organism)

        let log = PanelStreamLogView(
            nodeID: "l1",
            model: PanelStreamLogModel(
                title: "Runtime Stream",
                runID: "run-1",
                entries: [
                    PanelStreamLogEntry(seq: 1, timestamp: "12:00:01", level: .info, text: "Connected."),
                    PanelStreamLogEntry(seq: 2, timestamp: "12:00:02", level: .warn, text: "High latency spike."),
                ]
            ),
            store: store
        )
        #expect(log.componentDescriptor.atomicLevel == .organism)

        let views: [(String, AnyView, CGSize)] = [
            ("MetricCard", AnyView(metric), CGSize(width: 320, height: 140)),
            ("DataTable", AnyView(table), CGSize(width: 480, height: 220)),
            ("SplitPane", AnyView(split), CGSize(width: 820, height: 320)),
            ("DiffView", AnyView(diff), CGSize(width: 420, height: 180)),
            ("Form", AnyView(form), CGSize(width: 360, height: 260)),
            ("StreamLog", AnyView(log), CGSize(width: 420, height: 180)),
        ]

        for (label, view, size) in views {
            let renderer = ImageRenderer(
                content: view
                    .frame(width: size.width, height: size.height)
                    .environment(\.workshopTheme, theme)
            )
            renderer.scale = 1
            let image = try #require(renderer.cgImage, "\(label) failed to render in \(themeID)")
            #expect(image.width > 0 && image.height > 0)
        }
    }

    @Test func declarativeDocumentRendersNativelyAcrossAllFourThemesWithLiveProjectionUpdate() throws {
        let document = PolyglotPanelDocument(
            panelID: "ref.polyglot.workbench",
            title: "Polyglot Workbench",
            subtitle: "In-memory v0.4 document",
            revision: 1,
            root: PolyglotPanelNode(
                id: "root",
                kind: .column,
                children: [
                    PolyglotPanelNode(
                        id: "latency-metric",
                        kind: .metricCard,
                        title: "Latency",
                        binding: PanelProjectionBinding(
                            projectionKey: "polyglot.metrics.latency",
                            scope: .project,
                            jsonPath: "$.value"
                        ),
                        props: [
                            "label": .string("Latency"),
                            "value": .string("42 ms"),
                            "tone": .string("success"),
                        ]
                    )
                ]
            )
        )

        #expect(document.contract == PolyglotPanelContractID.canonical)
        #expect(document.isValid, "Document errors: \(document.validationErrors)")

        let patches = [
            PanelProjectionPatch(
                projectionKey: "polyglot.metrics.latency",
                revision: 2,
                value: ["value": .string("64 ms")]
            )
        ]

        let store = PanelProjectionStore()
        store.apply(patches)

        let latencyBinding = PanelProjectionBinding(
            projectionKey: "polyglot.metrics.latency",
            scope: .project,
            jsonPath: "$.value"
        )
        #expect(store.resolveText(latencyBinding, default: "42 ms") == "64 ms")

        let dispatcher = HostAuthorizedPanelCommandDispatcher()
        let trigger = PanelCommandTrigger(
            commandID: "polyglot.applyFilter",
            pluginID: "ref.polyglot",
            surfaceID: "ref.polyglot.workbench",
            safety: .confirmRequired
        )
        let result = dispatcher.dispatch(
            trigger: trigger,
            arguments: ["env": .string("prod")],
            approvedByUser: true
        )
        #expect(result.status == .executed)
        #expect(dispatcher.auditTrail.count == 1)

        // Render the declarative document natively across all 4 themes!
        for theme in ThemeTokens.all {
            let renderer = ImageRenderer(
                content: PolyglotPanelRenderer(
                    document: document,
                    store: store,
                    dispatcher: dispatcher
                )
                .frame(width: 960, height: 680)
                .environment(\.workshopTheme, theme)
            )
            renderer.scale = 1
            let image = try #require(renderer.cgImage, "PolyglotPanelRenderer failed in \(theme.id)")
            #expect(image.width == 960 && image.height == 680)
        }
    }
}
