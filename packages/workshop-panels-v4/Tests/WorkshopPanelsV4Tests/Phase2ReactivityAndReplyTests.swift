import AppKit
import Foundation
import SwiftUI
import Testing
import UIBase
import WorkshopContracts
import WorkshopPanelsV4
import WorkshopTheme
import WorkshopUI

@Suite("Phase 2 — Live Reactivity, Closed-Loop Replies & Canvas Bridge")
struct Phase2ReactivityAndReplyTests {

    // MARK: - 1. Layered PanelProjectionStore & Environment

    @Test("Layered PanelProjectionStore reads live parent host slots without mutating parent on local writes")
    @MainActor
    func layeredProjectionStoreReadsParentAndIsolatesLocalWrites() throws {
        let hostStore = PanelProjectionStore()
        hostStore.apply(PanelProjectionPatch(
            projectionKey: "workshop.active-project",
            revision: 1,
            value: ["projectName": .string("Workshop"), "activeBranch": .string("develop")]
        ))
        hostStore.apply(PanelProjectionPatch(
            projectionKey: "workshop.monitoring.health",
            revision: 1,
            value: ["state": .string("healthy"), "openFatalCount": .int(0)]
        ))

        let localStore = PanelProjectionStore(parent: hostStore)

        // Reads host projections from parent read-only.
        let projectBinding = PanelProjectionBinding(
            projectionKey: "workshop.active-project",
            scope: .global,
            jsonPath: "$.projectName"
        )
        let monitoringBinding = PanelProjectionBinding(
            projectionKey: "workshop.monitoring.health",
            scope: .global,
            jsonPath: "$.state"
        )
        #expect(localStore.resolveText(projectBinding, default: "") == "Workshop")
        #expect(localStore.resolveText(monitoringBinding, default: "") == "healthy")

        // Live parent mutations flow through immediately to the child store.
        hostStore.apply(PanelProjectionPatch(
            projectionKey: "workshop.monitoring.health",
            revision: 2,
            value: ["state": .string("degraded"), "openFatalCount": .int(2)]
        ))
        #expect(localStore.resolveText(monitoringBinding, default: "") == "degraded")

        // Writes to $state.* and a2ui.* stay strictly in local overlay and never touch parent.
        #expect(localStore.updateLocalState(["filter": .string("failing"), "showPassed": .bool(false)]))
        let localFilterBinding = PanelProjectionBinding(
            projectionKey: "$state",
            scope: .session,
            jsonPath: "$.filter"
        )
        #expect(localStore.resolveText(localFilterBinding, default: "") == "failing")
        #expect(hostStore.resolve(localFilterBinding) == nil)

        localStore.apply(PanelProjectionPatch(
            projectionKey: "a2ui.card-1",
            revision: 1,
            value: ["status": .string("draft")]
        ))
        let a2uiBinding = PanelProjectionBinding(
            projectionKey: "a2ui.card-1",
            scope: .session,
            jsonPath: "$.status"
        )
        #expect(localStore.resolveText(a2uiBinding, default: "") == "draft")
        #expect(hostStore.resolve(a2uiBinding) == nil)

        // Attempting to write to a host read-only key via child store must NOT mutate parent.
        let mutatedHost = localStore.apply(PanelProjectionPatch(
            projectionKey: "workshop.active-project",
            revision: 99,
            value: ["projectName": .string("Spoofed")]
        ))
        #expect(mutatedHost == false)
        #expect(hostStore.resolveText(projectBinding, default: "") == "Workshop")
        #expect(localStore.resolveText(projectBinding, default: "") == "Workshop")
    }

    @Test("EnvironmentValues exposes panelProjectionStore, panelReplyDispatcher, and panelReplySourceThreadID")
    @MainActor
    func environmentEntriesExistAndInherit() {
        let hostStore = PanelProjectionStore()
        let replyDispatcher = HostPanelReplyDispatcher()
        var env = EnvironmentValues()
        #expect(env.panelProjectionStore == nil)
        #expect(env.panelReplyDispatcher == nil)
        #expect(env.panelReplySourceThreadID == nil)

        env.panelProjectionStore = hostStore
        env.panelReplyDispatcher = replyDispatcher
        env.panelReplySourceThreadID = "thread-42"

        #expect(env.panelProjectionStore === hostStore)
        #expect(env.panelReplyDispatcher === replyDispatcher)
        #expect(env.panelReplySourceThreadID == "thread-42")
    }

    // MARK: - 2. OpenUI Lang $state.* / $workshop.* Bindings & command:/reply: Actions

    @Test("OpenUILangTranslator parses $state.* and multi-dot $workshop.* projection bindings accurately")
    func openUILangParsesStateAndCanonicalWorkshopBindings() throws {
        let monitoringBinding = try #require(
            OpenUILangTranslator.parseBindingExpression("$workshop.monitoring.health.state")
        )
        #expect(monitoringBinding.projectionKey == "workshop.monitoring.health")
        #expect(monitoringBinding.jsonPath == "$.state")

        let reviewBinding = try #require(
            OpenUILangTranslator.parseBindingExpression("$workshop.ade.review.status.pendingHunks")
        )
        #expect(reviewBinding.projectionKey == "workshop.ade.review.status")
        #expect(reviewBinding.jsonPath == "$.pendingHunks")

        let stateBinding = try #require(
            OpenUILangTranslator.parseBindingExpression("$state.filterQuery")
        )
        #expect(stateBinding.projectionKey == "$state")
        #expect(stateBinding.jsonPath == "$.filterQuery")

        let source = """
        m1 = MetricCard("Monitoring", "$workshop.monitoring.health.state", tone: "success")
        m2 = MetricCard("Pending Hunks", bind: "$workshop.ade.review.status.pendingHunks", tone: "warning")
        t1 = Toggle("Show Passed", bind: "$state.showPassed")
        l1 = Label(bind: "$workshop.active-project.projectName")
        b1 = Badge(bind: "$workshop.security.posture.allProtected", tone: "accent")
        root = Stack([m1, m2, t1, l1, b1])
        """
        let doc = try #require(OpenUILangTranslator.translate(source, panelID: "bindings.test", revision: 1))
        #expect(doc.isValid, "Validation errors: \(doc.validationErrors)")
        let children = try #require(doc.root.children)
        #expect(children.count == 5)
        #expect(children[0].binding?.projectionKey == "workshop.monitoring.health")
        #expect(children[0].binding?.jsonPath == "$.state")
        #expect(children[1].binding?.projectionKey == "workshop.ade.review.status")
        #expect(children[1].binding?.jsonPath == "$.pendingHunks")
        #expect(children[2].binding?.projectionKey == "$state")
        #expect(children[2].binding?.jsonPath == "$.showPassed")
        #expect(children[3].binding?.projectionKey == "workshop.active-project")
        #expect(children[3].binding?.jsonPath == "$.projectName")
        #expect(children[4].binding?.projectionKey == "workshop.security.posture")
        #expect(children[4].binding?.jsonPath == "$.allProtected")
    }

    @Test("OpenUILangTranslator parses reply: and command: in ActionBar, Form, and Button")
    func openUILangParsesReplyAndCommandActions() throws {
        let source = """
        bar = ActionBar([
          ("Apply Triage", reply: "apply-triage", { "priority": "high" }),
          ("Open Threads", command: "threads.list")
        ])
        btn = Button("Approve Plan", reply: "approve-plan", payload: { "step": 2 })
        form = Form(
          "Triage Note",
          fields: [
            { "id": "owner", "label": "Owner", "kind": "text", "placeholder": "Name…" }
          ],
          submitLabel: "Send to Assistant",
          onReply: "submit-triage"
        )
        root = Stack([bar, btn, form])
        """
        let doc = try #require(OpenUILangTranslator.translate(source, panelID: "reply.syntax", revision: 1))
        #expect(doc.isValid, "Validation errors: \(doc.validationErrors)")
        let children = try #require(doc.root.children)
        #expect(children.count == 3)

        let actions = try #require(children[0].props?["actions"]?.arrayValue)
        #expect(actions.count == 2)
        #expect(actions[0].objectValue?["replyActionID"]?.stringValue == "apply-triage")
        #expect(actions[0].objectValue?["arguments"]?.objectValue?["priority"]?.stringValue == "high")
        #expect(actions[0].objectValue?["commandID"] == nil)
        #expect(actions[1].objectValue?["commandID"]?.stringValue == "threads.list")
        #expect(actions[1].objectValue?["replyActionID"] == nil)

        #expect(children[1].props?["replyActionID"]?.stringValue == "approve-plan")
        #expect(children[1].props?["replyPayload"]?.objectValue?["step"]?.intValue == 2)

        #expect(children[2].props?["replyActionID"]?.stringValue == "submit-triage")
    }

    // MARK: - 3. Closed-Loop PanelReplyDispatching (@helms-ai/panel-reply@1)

    @Test("HostPanelReplyDispatcher records structured replies and formats human + payload summaries")
    @MainActor
    func hostPanelReplyDispatcherRecordsAndFormatsReplies() async {
        var received: [PanelStructuredReply] = []
        let dispatcher = HostPanelReplyDispatcher { reply in
            received.append(reply)
            return PanelReplyDeliveryResult(
                correlationID: "reply-1",
                status: .sent,
                message: "Sent '\(reply.label)' to assistant."
            )
        }

        let reply = PanelStructuredReply(
            surfaceID: "openui.triage",
            blockID: "blk-1",
            sourceThreadID: "thread-9",
            actionID: "apply-triage",
            label: "Apply Triage",
            payload: ["priority": .string("high"), "count": .int(3)],
            summaryMarkdown: "Apply triage (priority: high, 3 items)"
        )
        let result = await dispatcher.dispatchReply(reply)
        #expect(result.status == .sent)
        #expect(received == [reply])
        #expect(dispatcher.auditTrail == [reply])
        #expect(dispatcher.lastResult == result)
        #expect(PanelReplyContractID.canonical == "@helms-ai/panel-reply@1")

        let formatted = reply.formattedUserMessage()
        #expect(formatted.contains("Apply triage (priority: high, 3 items)"))
        #expect(formatted.contains("apply-triage"))
    }

    @Test("PanelToggleView updates local $state overlay without mutating parent host store")
    @MainActor
    func toggleWritesLocalStateOverlayOnly() {
        let hostStore = PanelProjectionStore()
        hostStore.apply(PanelProjectionPatch(
            projectionKey: "workshop.settings",
            revision: 1,
            value: ["selectedThemeID": .string("helms-default")]
        ))
        let localStore = PanelProjectionStore(parent: hostStore)
        let toggleNode = PolyglotPanelNode(
            id: "toggle-1",
            kind: .toggle,
            title: "Show Passing",
            binding: PanelProjectionBinding(projectionKey: "$state", scope: .session, jsonPath: "$.showPassing"),
            props: ["value": .bool(false)]
        )

        PanelToggleView.applyToggleMutation(
            newValue: true,
            node: toggleNode,
            store: localStore,
            onInteract: nil
        )

        #expect(localStore.resolve(PanelProjectionBinding(projectionKey: "$state", scope: .session, jsonPath: "$.showPassing"))?.boolValue == true)
        #expect(hostStore.resolve(PanelProjectionBinding(projectionKey: "$state", scope: .session, jsonPath: "$.showPassing")) == nil)
    }

    @Test("OpenUIGenerativeBlockView renders cleanly across all 4 themes with inherited projection store and reply dispatcher")
    @MainActor
    func openUIGenerativeBlockInheritsEnvironmentStores() throws {
        _ = NSApplication.shared
        let hostStore = PanelProjectionStore()
        hostStore.apply(PanelProjectionPatch(
            projectionKey: "workshop.active-project",
            revision: 1,
            value: ["projectName": .string("Workshop")]
        ))
        let replyDispatcher = HostPanelReplyDispatcher()
        let source = """
        k1 = MetricCard("Project", "$workshop.active-project.projectName", tone: "accent")
        bar = ActionBar([("Confirm", reply: "confirm-project")])
        root = Stack([k1, bar])
        """

        for theme in ThemeTokens.all {
            let view = OpenUIGenerativeBlockView(
                blockID: "env-inherit-\(theme.id)",
                format: "openui",
                source: source
            )
            .environment(\.workshopTheme, theme)
            .environment(\.panelProjectionStore, hostStore)
            .environment(\.panelReplyDispatcher, replyDispatcher)
            .environment(\.panelReplySourceThreadID, "thread-1")
            .frame(width: 440, height: 220)

            let host = NSHostingView(rootView: view)
            host.frame = NSRect(x: 0, y: 0, width: 440, height: 220)
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            #expect(bitmap.pixelsWide >= 440 && bitmap.pixelsHigh >= 220)
        }
    }

    // MARK: - 4. GenerativeCanvas window.workshopReply & window.workshopState

    @Test("GenerativeCanvasPolicy injects window.workshopReply and window.workshopState while preserving strict offline CSP")
    @MainActor
    func canvasPolicyInjectsReplyAndStateBridgesUnderStrictOfflineCSP() async throws {
        let wrapped = GenerativeCanvasPolicy.wrapDocument(
            html: "<svg viewBox=\"0 0 200 100\"><rect width=\"200\" height=\"100\"/></svg>",
            theme: .helms
        )
        #expect(wrapped.contains("window.workshopReply"))
        #expect(wrapped.contains("window.workshopState"))
        #expect(wrapped.contains("connect-src 'none'"))
        #expect(wrapped.contains("frame-src 'none'"))
        #expect(GenerativeCanvasPolicy.validate(html: "<script>fetch('https://example.com')</script>") != .allowed)

        // Reply payload parsing + async dispatch
        var capturedReply: PanelStructuredReply?
        let replyDispatcher = HostPanelReplyDispatcher { reply in
            capturedReply = reply
            return PanelReplyDeliveryResult(correlationID: "c1", status: .sent, message: "Sent")
        }
        let replyBody: [String: Any] = [
            "kind": "reply",
            "actionID": "inspect-node",
            "label": "Inspect Node A",
            "payload": ["nodeID": "svc-api", "zoom": 2],
        ]
        // Must NOT be treated as a UI command payload
        #expect(GenerativeCanvasPolicy.parseCommandPayload(replyBody, pluginID: "helms.assistant", surfaceID: "c1") == nil)

        let result = await GenerativeCanvasPolicy.handleReplyPayloadAsync(
            replyBody,
            surfaceID: "canvas-arch",
            blockID: "blk-9",
            sourceThreadID: "thread-7",
            replyDispatcher: replyDispatcher
        )
        #expect(result?.status == .sent)
        let reply = try #require(capturedReply)
        #expect(reply.surfaceID == "canvas-arch")
        #expect(reply.blockID == "blk-9")
        #expect(reply.sourceThreadID == "thread-7")
        #expect(reply.actionID == "inspect-node")
        #expect(reply.label == "Inspect Node A")
        #expect(reply.payload["nodeID"]?.stringValue == "svc-api")
        #expect(reply.payload["zoom"]?.intValue == 2)

        // State patch payload writes strictly into local overlay without mutating parent
        let hostStore = PanelProjectionStore()
        hostStore.apply(PanelProjectionPatch(
            projectionKey: "workshop.active-project",
            revision: 1,
            value: ["projectName": .string("Workshop")]
        ))
        let localStore = PanelProjectionStore(parent: hostStore)
        let stateBody: [String: Any] = [
            "kind": "state",
            "patch": ["selectedNode": "svc-api", "expanded": true],
        ]
        #expect(GenerativeCanvasPolicy.parseCommandPayload(stateBody, pluginID: "helms.assistant", surfaceID: "c1") == nil)
        #expect(GenerativeCanvasPolicy.handleStatePatchPayload(stateBody, store: localStore) == true)
        #expect(localStore.resolveText(PanelProjectionBinding(projectionKey: "$state", scope: .session, jsonPath: "$.selectedNode"), default: "") == "svc-api")
        #expect(localStore.resolve(PanelProjectionBinding(projectionKey: "$state", scope: .session, jsonPath: "$.expanded"))?.boolValue == true)
        #expect(hostStore.resolve(PanelProjectionBinding(projectionKey: "$state", scope: .session, jsonPath: "$.selectedNode")) == nil)
    }
}
