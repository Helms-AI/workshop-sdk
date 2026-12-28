import AppKit
import Foundation
import Observation
import SwiftUI
import Testing
import UIBase
import WorkshopContracts
import WorkshopPanels
import WorkshopTheme
import WorkshopUI
@testable import WorkshopPanelsV4

// MARK: - Headless SwiftUI / AppKit Test Harness

@MainActor
@Observable
private final class ToggleDriver {
    var unboundValue = false
}

private struct ToggleObserverHost: View {
    let driver: ToggleDriver
    let store: PanelProjectionStore
    let onDispatchAsync: @MainActor (PanelCommandTrigger, [String: PolyglotJSONValue], String?) async -> PanelCommandExecutionResult?
    let onCancel: @MainActor (String) -> Void

    var body: some View {
        VStack {
            PanelToggleView(
                node: PolyglotPanelNode(
                    id: "tog-bound",
                    kind: .toggle,
                    binding: PanelProjectionBinding(projectionKey: "$state", jsonPath: "$.liveFlag"),
                    command: PanelCommandTrigger(commandID: "tog.cmd", pluginID: "p", surfaceID: "s", safety: .confirmRequired)
                ),
                store: store,
                onDispatchAsync: onDispatchAsync,
                onCancelConfirmation: onCancel
            )
            PanelToggleView(
                node: PolyglotPanelNode(
                    id: "tog-unbound",
                    kind: .toggle,
                    title: "Unbound Toggle",
                    props: ["value": .bool(driver.unboundValue)]
                ),
                store: store
            )
        }
    }
}

@MainActor
private enum PolyglotTestHarness {
    @MainActor
    struct Mounted<Content: View> {
        let window: NSWindow
        let host: NSHostingView<Content>

        func flush(turns: Int = 6) async {
            for _ in 0..<turns {
                await Task.yield()
                try? await Task.sleep(for: .milliseconds(12))
                host.layoutSubtreeIfNeeded()
                host.displayIfNeeded()
            }
        }

        func close() {
            window.close()
        }
    }

    static func mount<V: View>(
        _ view: V,
        size: CGSize = CGSize(width: 640, height: 480),
        theme: ThemeTokens = .helms,
        reduceMotion: Bool = false
    ) -> Mounted<some View> {
        _ = NSApplication.shared
        let root = view
            .frame(width: size.width, height: size.height)
            .environment(\.workshopTheme, theme)
            .environment(\.accessibilityEnabled, true)
        let host = NSHostingView(rootView: root)
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        _ = reduceMotion
        return Mounted(window: window, host: host)
    }

    static func allAccessibilityNodes(in root: AnyObject) -> [AnyObject] {
        var result: [AnyObject] = []
        var visited = Set<ObjectIdentifier>()
        func walk(_ node: AnyObject) {
            let id = ObjectIdentifier(node)
            guard !visited.contains(id) else { return }
            visited.insert(id)
            result.append(node)
            for child in node.accessibilityChildren?() ?? [] {
                walk(child as AnyObject)
            }
            for child in node.accessibilityVisibleChildren?() ?? [] {
                walk(child as AnyObject)
            }
            for child in node.accessibilityChildrenInNavigationOrder?() ?? [] {
                walk(child as AnyObject)
            }
            for child in node.accessibilityContents?() ?? [] {
                walk(child as AnyObject)
            }
            if let scroll = node as? NSScrollView, let doc = scroll.documentView {
                walk(doc)
            }
            if let view = node as? NSView {
                for subview in view.subviews {
                    walk(subview)
                }
            }
        }
        walk(root)
        return result
    }

    static func findAccessibilityNode(
        in root: AnyObject,
        matching predicate: (AnyObject) -> Bool
    ) -> AnyObject? {
        allAccessibilityNodes(in: root).first(where: predicate)
    }

    static func accessibilityText(of node: AnyObject) -> String? {
        if let label = node.accessibilityLabel?(), !label.isEmpty {
            return label
        }
        if let title = node.accessibilityTitle?(), !title.isEmpty {
            return title
        }
        return nil
    }

    @discardableResult
    static func pressElement(named target: String, in root: AnyObject) -> Bool {
        let nodes = allAccessibilityNodes(in: root)
        for node in nodes {
            let label = node.accessibilityLabel?()
            let title = node.accessibilityTitle?()
            if label == target || title == target {
                if node.accessibilityPerformPress?() == true {
                    return true
                }
            }
        }
        return false
    }

    static func subviews<T: NSView>(of type: T.Type, in view: NSView) -> [T] {
        var found: [T] = []
        if let match = view as? T {
            found.append(match)
        }
        for child in view.subviews {
            found.append(contentsOf: subviews(of: type, in: child))
        }
        return found
    }
}

@MainActor
private final class MockClipboard: ClipboardWriting {
    let isAvailable: Bool
    private(set) var written: [String] = []

    init(isAvailable: Bool) {
        self.isAvailable = isAvailable
    }

    func write(_ text: String) {
        written.append(text)
    }
}

@MainActor
private final class MinimalCommandDispatcher: PanelCommandDispatching {
    private(set) var calls: [(PanelCommandTrigger, [String: PolyglotJSONValue], Bool)] = []

    func dispatch(
        trigger: PanelCommandTrigger,
        arguments: [String: PolyglotJSONValue],
        approvedByUser: Bool
    ) -> PanelCommandExecutionResult {
        calls.append((trigger, arguments, approvedByUser))
        return PanelCommandExecutionResult(
            correlationID: "min-\(calls.count)",
            commandID: trigger.commandID,
            status: approvedByUser ? .executed : .confirmationRequired,
            message: approvedByUser ? "ok" : "confirm"
        )
    }
}

// MARK: - 1. PanelReplyContract Coverage

@Suite("Coverage — PanelReplyContract")
@MainActor
struct CoveragePanelReplyContractTests {
    @Test("formattedUserMessage covers summary, label fallback, actionID fallback, valid JSON, and unencodable NaN fallback")
    func formattedUserMessageAllBranches() {
        let withSummaryNoPayload = PanelStructuredReply(
            surfaceID: "s1",
            blockID: "b1",
            actionID: "act.summary",
            label: "Ignored Label",
            payload: [:],
            summaryMarkdown: "Explicit Summary"
        )
        #expect(withSummaryNoPayload.formattedUserMessage() == "[panel-reply:act.summary] Explicit Summary")

        let withLabelOnly = PanelStructuredReply(
            surfaceID: "s1",
            blockID: "b1",
            actionID: "act.label",
            label: "Approve Release",
            payload: [:],
            summaryMarkdown: "   "
        )
        #expect(withLabelOnly.formattedUserMessage() == "[panel-reply:act.label] Approve Release")

        let withActionIDFallback = PanelStructuredReply(
            surfaceID: "s1",
            blockID: "b1",
            actionID: "act.bare",
            label: "   ",
            payload: [:],
            summaryMarkdown: ""
        )
        #expect(withActionIDFallback.formattedUserMessage() == "[panel-reply:act.bare] act.bare")

        let withPayload = PanelStructuredReply(
            surfaceID: "s1",
            blockID: "b1",
            actionID: "act.json",
            label: "Deploy",
            payload: ["env": .string("staging"), "count": .int(2)]
        )
        let encoded = withPayload.formattedUserMessage()
        #expect(encoded.contains("```json"))
        #expect(encoded.contains("\"env\":\"staging\""))

        // Non-finite Double causes JSONEncoder to fail, hitting the header-only fallback branch.
        let withNaN = PanelStructuredReply(
            surfaceID: "s1",
            blockID: "b1",
            actionID: "act.nan",
            label: "Bad Metric",
            payload: ["ratio": .double(.nan)]
        )
        #expect(withNaN.formattedUserMessage() == "[panel-reply:act.nan] Bad Metric")
    }

    @Test("HostPanelReplyDispatcher covers nil handler unavailable path and setHandler mutation")
    func hostPanelReplyDispatcherSetHandlerAndUnavailable() async {
        let dispatcher = HostPanelReplyDispatcher()
        let reply = PanelStructuredReply(
            surfaceID: "s1",
            blockID: "b1",
            actionID: "act.none",
            label: "Run"
        )
        let unavailable = await dispatcher.dispatchReply(reply)
        #expect(unavailable.status == .unavailable)
        #expect(unavailable.correlationID == "panel-reply-1")
        #expect(unavailable.message.contains("act.none"))
        #expect(dispatcher.lastResult == unavailable)

        var handled: [String] = []
        dispatcher.setHandler { incoming in
            handled.append(incoming.actionID)
            return PanelReplyDeliveryResult(
                correlationID: "custom-2",
                status: .queued,
                message: "Queued \(incoming.actionID)"
            )
        }
        let queued = await dispatcher.dispatchReply(reply)
        #expect(queued.status == .queued)
        #expect(handled == ["act.none"])
        #expect(dispatcher.auditTrail.count == 2)

        dispatcher.setHandler(nil)
        let unavailableAgain = await dispatcher.dispatchReply(reply)
        #expect(unavailableAgain.status == .unavailable)
    }
}

// MARK: - 2. PanelProjectionStore Coverage

@Suite("Coverage — PanelProjectionStore & CommandDispatchers")
@MainActor
struct CoveragePanelProjectionStoreTests {
    @Test("ProjectionStore covers normalization, host/local key guards, updateLocalState, copyLocalOverlay, and resolveText fallbacks")
    func projectionStoreCompleteBranches() {
        #expect(PanelProjectionStore.isHostReadOnlyKey("workshop.a"))
        #expect(PanelProjectionStore.isHostReadOnlyKey("$workshop.a"))
        #expect(PanelProjectionStore.isHostReadOnlyKey("plugin.a"))
        #expect(PanelProjectionStore.isHostReadOnlyKey("$plugin.a"))
        #expect(!PanelProjectionStore.isHostReadOnlyKey("custom.a"))

        #expect(PanelProjectionStore.isLocalOverlayKey("$state"))
        #expect(PanelProjectionStore.isLocalOverlayKey("state"))
        #expect(PanelProjectionStore.isLocalOverlayKey("$state.panel"))
        #expect(PanelProjectionStore.isLocalOverlayKey("state.panel"))
        #expect(PanelProjectionStore.isLocalOverlayKey("a2ui.card"))
        #expect(!PanelProjectionStore.isLocalOverlayKey("workshop.a"))

        let parent = PanelProjectionStore()
        parent.apply(PanelProjectionPatch(
            projectionKey: "$workshop.metrics",
            revision: 1,
            value: ["status": .string("ok")]
        ))
        parent.apply(PanelProjectionPatch(
            projectionKey: "$plugin.health",
            revision: 1,
            value: ["code": .int(200)]
        ))

        let child = PanelProjectionStore(parent: parent)
        #expect(child.resolveText(
            PanelProjectionBinding(projectionKey: "$workshop.metrics", jsonPath: "$.status"),
            default: "fallback"
        ) == "ok")
        #expect(child.resolveText(
            PanelProjectionBinding(projectionKey: "$plugin.health", jsonPath: "$.code"),
            default: "fallback"
        ) == "200")

        // updateLocalState rejects empty patches and non-local keys
        #expect(child.updateLocalState([:]) == false)
        #expect(child.updateLocalState(["k": .string("v")], key: "workshop.metrics") == false)
        #expect(child.updateLocalState(["filter": .string("open")], key: "$state") == true)
        #expect(child.apply(PanelProjectionPatch(
            projectionKey: "a2ui.form",
            revision: 3,
            value: ["draft": .string("hello")]
        )) == true)
        // Touch a local slot without writing an object (stays .null) and a non-local slot on a root store
        _ = child.slot(for: "$state.nullslot")
        let target = PanelProjectionStore()
        child.copyLocalOverlay(into: target)
        #expect(target.resolveText(
            PanelProjectionBinding(projectionKey: "$state", jsonPath: "$.filter"),
            default: ""
        ) == "open")
        #expect(target.resolveText(
            PanelProjectionBinding(projectionKey: "a2ui.form", jsonPath: "$.draft"),
            default: ""
        ) == "hello")
        #expect(target.resolve(PanelProjectionBinding(projectionKey: "$state.nullslot", jsonPath: "$")) == nil)

        // resolveText with empty string resolved value and nil fallbackText falls back to default parameter
        parent.apply(PanelProjectionPatch(
            projectionKey: "custom.empty",
            revision: 1,
            value: ["blank": .string("")]
        ))
        let noFallbackBinding = PanelProjectionBinding(
            projectionKey: "custom.empty",
            jsonPath: "$.blank",
            fallbackText: nil
        )
        #expect(parent.resolveText(noFallbackBinding, default: "default-text") == "default-text")
    }

    @Test("PanelCommandDispatching default extensions and HostAuthorizedPanelCommandDispatcher setters/executors")
    func commandDispatcherExtensionsAndSetters() async {
        let trigger = PanelCommandTrigger(
            commandID: "ops.restart",
            pluginID: "ops.plugin",
            surfaceID: "ops.surface",
            safety: .confirmRequired,
            staticArguments: ["env": .string("prod")]
        )

        // Exercise default protocol extension methods on MinimalCommandDispatcher
        let minimal = MinimalCommandDispatcher()
        let unapproved = await minimal.dispatchAsync(trigger: trigger)
        #expect(unapproved.status == .confirmationRequired)
        let whitespace = await minimal.dispatchAsync(trigger: trigger, confirmationToken: "   ")
        #expect(whitespace.status == .confirmationRequired)
        let approved = await minimal.dispatchAsync(
            trigger: trigger,
            arguments: ["force": .bool(true)],
            confirmationToken: "tok-ok"
        )
        #expect(approved.status == .executed)
        minimal.cancelConfirmation(token: "tok-ok")
        #expect(minimal.calls.count == 3)

        // Exercise HostAuthorizedPanelCommandDispatcher setters, custom executor, asyncExecutor, and cancel handler
        let dispatcher = HostAuthorizedPanelCommandDispatcher()
        var cancelledTokens: [String] = []
        dispatcher.setCancelConfirmationHandler { token in
            cancelledTokens.append(token)
        }
        // Blank token ignored
        dispatcher.cancelConfirmation(token: "   ")
        #expect(cancelledTokens.isEmpty)

        dispatcher.setExecutor { env in
            PanelCommandExecutionResult(
                correlationID: env.correlationID,
                commandID: env.commandID,
                status: .executed,
                message: "SyncExec:\(env.arguments["env"]?.stringValue ?? "")"
            )
        }
        let syncResult = dispatcher.dispatch(trigger: trigger, arguments: [:], approvedByUser: true)
        #expect(syncResult.message == "SyncExec:prod")

        // dispatchAsync without asyncExecutor falls through to confirmation gating then custom sync executor
        let needConfirm = await dispatcher.dispatchAsync(trigger: trigger, arguments: ["x": .int(1)], confirmationToken: "   ")
        #expect(needConfirm.status == .confirmationRequired)
        let token1 = needConfirm.confirmationToken ?? ""
        #expect(!token1.isEmpty)
        let executedViaSyncExecutor = await dispatcher.dispatchAsync(
            trigger: trigger,
            arguments: ["x": .int(1)],
            confirmationToken: token1
        )
        #expect(executedViaSyncExecutor.status == .executed)
        #expect(executedViaSyncExecutor.message == "SyncExec:prod")

        // Cancel a newly issued confirmation token
        let needConfirm2 = await dispatcher.dispatchAsync(trigger: trigger, arguments: [:])
        let token2 = needConfirm2.confirmationToken ?? ""
        dispatcher.cancelConfirmation(token: token2)
        #expect(cancelledTokens == [token2])

        // setAsyncExecutor overrides dispatchAsync
        dispatcher.setAsyncExecutor { env in
            PanelCommandExecutionResult(
                correlationID: env.correlationID,
                commandID: env.commandID,
                status: .queued,
                message: "AsyncExec"
            )
        }
        let asyncResult = await dispatcher.dispatchAsync(trigger: trigger, arguments: [:])
        #expect(asyncResult.status == .queued)
        #expect(asyncResult.message == "AsyncExec")
        dispatcher.setAsyncExecutor(nil)
        dispatcher.setExecutor(nil)

        // EnvironmentValues panelCommandDispatcher
        var env = EnvironmentValues()
        #expect(env.panelCommandDispatcher == nil)
        env.panelCommandDispatcher = dispatcher
        #expect(env.panelCommandDispatcher === dispatcher)
    }
}

// MARK: - 3. GenerativeSurfaceChrome Coverage

@Suite("Coverage — GenerativeSurfaceChrome")
@MainActor
struct CoverageGenerativeSurfaceChromeTests {
    @Test("Payload defaults, promotion callback defaults, chrome bar buttons, and source drawer clipboard branches")
    func chromeBarAndSourceDrawerCompleteCoverage() async {
        // Payload edge cases & Identifiable.id
        let blankPayload = GenerativeSurfacePayload(
            surfaceID: "   ",
            blockID: "blk-empty",
            title: "   ",
            format: " OpenUI ",
            source: "root = Text(\"hi\")",
            ownerPluginID: "   ",
            isStreaming: true
        )
        #expect(blankPayload.id == "blk-empty")
        #expect(blankPayload.title == "Interactive Surface")
        #expect(blankPayload.ownerPluginID == "helms.assistant")
        #expect(blankPayload.format == "openui")

        let explicitPayload = GenerativeSurfacePayload(
            surfaceID: "surf-custom",
            blockID: "blk-1",
            title: "Build Dashboard",
            format: "openui",
            source: "root = Text(\"ok\")",
            ownerPluginID: "acme.pack",
            isStreaming: false
        )
        #expect(explicitPayload.id == "surf-custom")

        // Exercise all 5 default argument closures in GenerativeSurfacePromotionCallbacks.init
        let defaultCallbacks = GenerativeSurfacePromotionCallbacks()
        #expect(defaultCallbacks.isPinned("surf-custom") == false)
        #expect(defaultCallbacks.isPoppedOut("surf-custom") == false)
        #expect(defaultCallbacks.isDeveloperModeEnabled() == false)
        defaultCallbacks.onPopOut(explicitPayload)
        defaultCallbacks.onTogglePin(explicitPayload)

        // 1. Mount ChromeBar with actions == nil and envActions == nil (covers all ?? fallback autoclosures)
        let bareMount = PolyglotTestHarness.mount(
            GenerativeSurfaceChromeBar(payload: blankPayload),
            size: CGSize(width: 480, height: 60)
        )
        await bareMount.flush(turns: 3)
        bareMount.close()

        // 2. Mount ChromeBar with envActions, custom trailingSlot, unpinned/unpopped, devMode = true, and press all 4 buttons
        var popped = 0
        var toggledPin = 0
        var refreshedLocal = 0
        var refreshedHost = 0
        var toggledInspector = 0
        var inspectedHost = 0

        let actions1 = GenerativeSurfacePromotionCallbacks(
            isPinned: { _ in false },
            isPoppedOut: { _ in false },
            isDeveloperModeEnabled: { true },
            onPopOut: { _ in popped += 1 },
            onTogglePin: { _ in toggledPin += 1 },
            onRefresh: { _ in refreshedHost += 1 },
            onInspectSource: { _ in inspectedHost += 1 }
        )

        let activeMount = PolyglotTestHarness.mount(
            GenerativeSurfaceChromeBar(
                payload: explicitPayload,
                actions: nil,
                showsSourceInspector: false,
                onLocalRefresh: { refreshedLocal += 1 },
                onToggleSourceInspector: { toggledInspector += 1 },
                trailingSlot: { Text("Slot") }
            )
            .environment(\.generativeSurfaceActions, actions1),
            size: CGSize(width: 560, height: 60)
        )
        await activeMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Pop out", in: activeMount.host))
        #expect(PolyglotTestHarness.pressElement(named: "Pin to Workspace", in: activeMount.host))
        #expect(PolyglotTestHarness.pressElement(named: "Refresh", in: activeMount.host))
        #expect(PolyglotTestHarness.pressElement(named: "Inspect Source", in: activeMount.host))
        await activeMount.flush(turns: 3)
        activeMount.close()

        #expect(popped == 1)
        #expect(toggledPin == 1)
        #expect(refreshedLocal == 1)
        #expect(refreshedHost == 1)
        #expect(toggledInspector == 1)
        #expect(inspectedHost == 1)

        // 3. Mount ChromeBar in pinned + poppedOut + showsSourceInspector + streaming states
        let actions2 = GenerativeSurfacePromotionCallbacks(
            isPinned: { _ in true },
            isPoppedOut: { _ in true },
            isDeveloperModeEnabled: { true },
            onPopOut: { _ in popped += 1 },
            onTogglePin: { _ in toggledPin += 1 }
        )
        let stateMount = PolyglotTestHarness.mount(
            VStack {
                GenerativeSurfaceChromeBar(payload: explicitPayload, actions: actions2, showsSourceInspector: true)
                GenerativeSurfaceChromeBar(payload: blankPayload, actions: actions2, showsSourceInspector: false)
            },
            size: CGSize(width: 560, height: 120)
        )
        await stateMount.flush(turns: 3)
        #expect(PolyglotTestHarness.pressElement(named: "Focus popped-out window", in: stateMount.host))
        #expect(PolyglotTestHarness.pressElement(named: "Unpin from Workspace", in: stateMount.host))
        stateMount.close()
        #expect(popped == 2)
        #expect(toggledPin == 2)

        // 4. SourceDrawer with unavailable clipboard (canCopy == false)
        let unavailableClipboard = MockClipboard(isAvailable: false)
        let disabledDrawer = PolyglotTestHarness.mount(
            GenerativeSurfaceSourceDrawer(
                surfaceID: "s1",
                format: "openui",
                source: "root = Text(\"x\")",
                clipboard: unavailableClipboard,
                copyToClipboard: nil
            ),
            size: CGSize(width: 440, height: 160)
        )
        await disabledDrawer.flush(turns: 3)
        disabledDrawer.close()

        // 5. SourceDrawer with available mock clipboard (copyToClipboard == nil) -> press "Copy Source"
        let mockClipboard = MockClipboard(isAvailable: true)
        let clipboardDrawer = PolyglotTestHarness.mount(
            GenerativeSurfaceSourceDrawer(
                surfaceID: "s2",
                format: "openui",
                source: "root = Text(\"clipboard-copy\")",
                clipboard: mockClipboard,
                copyToClipboard: nil
            ),
            size: CGSize(width: 440, height: 160)
        )
        await clipboardDrawer.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Copy Source", in: clipboardDrawer.host))
        await clipboardDrawer.flush(turns: 3)
        clipboardDrawer.close()
        #expect(mockClipboard.written == ["root = Text(\"clipboard-copy\")"])

        // 6. SourceDrawer with custom copyToClipboard closure -> press "Copy Source"
        var copiedTexts: [String] = []
        let closureDrawer = PolyglotTestHarness.mount(
            GenerativeSurfaceSourceDrawer(
                surfaceID: "s3",
                format: "openui",
                source: "root = Text(\"closure-copy\")",
                clipboard: unavailableClipboard,
                copyToClipboard: { copiedTexts.append($0) }
            ),
            size: CGSize(width: 440, height: 160)
        )
        await closureDrawer.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Copy Source", in: closureDrawer.host))
        await closureDrawer.flush(turns: 3)
        closureDrawer.close()
        #expect(copiedTexts == ["root = Text(\"closure-copy\")"])
    }
}

// MARK: - 4. PolyglotPanelViews Coverage

@Suite("Coverage — PolyglotPanelViews Interactive & Fallback Paths")
@MainActor
struct CoveragePolyglotPanelViewsTests {
    @Test("PanelCommandFeedbackBar renders pending confirmation and all 5 execution statuses with Confirm/Cancel")
    func commandFeedbackBarAllStates() async {
        let trigger = PanelCommandTrigger(commandID: "cmd.run", pluginID: "p", surfaceID: "s", safety: .confirmRequired)
        let pending = PanelPendingConfirmationState(
            trigger: trigger,
            arguments: ["k": .string("v")],
            token: "tok-1",
            prompt: "Confirm dangerous action?"
        )
        var confirmed = 0
        var cancelled = 0

        let pendingBar = PanelCommandFeedbackBar(
            nodeID: "fb-1",
            result: nil,
            pendingConfirmation: pending,
            onConfirm: { confirmed += 1 },
            onCancel: { cancelled += 1 }
        )
        #expect(pendingBar.componentDescriptor.id == "molecule.panel-command-feedback.fb-1")

        let mountedPending = PolyglotTestHarness.mount(pendingBar, size: CGSize(width: 480, height: 80))
        await mountedPending.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Confirm", in: mountedPending.host))
        #expect(PolyglotTestHarness.pressElement(named: "Cancel", in: mountedPending.host))
        mountedPending.close()
        #expect(confirmed == 1)
        #expect(cancelled == 1)

        let statuses: [PanelCommandExecutionStatus] = [.executed, .confirmationRequired, .denied, .failed, .queued]
        let allStatusesView = VStack {
            ForEach(statuses, id: \.rawValue) { status in
                PanelCommandFeedbackBar(
                    nodeID: "fb-\(status.rawValue)",
                    result: PanelCommandExecutionResult(
                        correlationID: "c-\(status.rawValue)",
                        commandID: "cmd.test",
                        status: status,
                        message: "Status \(status.rawValue)"
                    ),
                    pendingConfirmation: nil,
                    onConfirm: {},
                    onCancel: {}
                )
            }
            PanelCommandFeedbackBar(
                nodeID: "fb-empty",
                result: nil,
                pendingConfirmation: nil,
                onConfirm: {},
                onCancel: {}
            )
        }
        let mountedStatuses = PolyglotTestHarness.mount(allStatusesView, size: CGSize(width: 480, height: 240))
        await mountedStatuses.flush(turns: 3)
        mountedStatuses.close()
    }

    @Test("MetricCard, DataTable, SplitPane, DiffView, and StreamLog cover all interactive & fallback paths")
    func coreV4OrganismsInteractiveAndFallbackCoverage() async {
        let store = PanelProjectionStore()
        store.apply(PanelProjectionPatch(
            projectionKey: "metrics.cpu",
            revision: 1,
            value: ["value": .string("73%"), "delta": .string("+4%")]
        ))

        // 1. PanelMetricCardView: bound delta override + command button press
        var metricCommands: [(String, [String: PolyglotJSONValue])] = []
        let metricTrigger = PanelCommandTrigger(commandID: "metrics.inspect", pluginID: "p", surfaceID: "s")
        let metricCard = PanelMetricCardView(
            nodeID: "mc-1",
            model: PanelMetricCardModel(
                label: "CPU",
                value: "0%",
                delta: "-1%",
                trend: .up,
                tone: .warning,
                categoryTag: "Sys",
                detail: "Node 1",
                actionLabel: "Inspect CPU"
            ),
            binding: PanelProjectionBinding(projectionKey: "metrics.cpu", jsonPath: "$.value"),
            command: metricTrigger,
            store: store,
            onTriggerCommand: { trig, args in metricCommands.append((trig.commandID, args)) }
        )
        let metricMount = PolyglotTestHarness.mount(metricCard, size: CGSize(width: 340, height: 160))
        await metricMount.flush()
        // PanelMetricCardView combines its children into one accessibility element ("CPU: 73%").
        if !PolyglotTestHarness.pressElement(named: "Inspect CPU", in: metricMount.host) {
            for node in PolyglotTestHarness.allAccessibilityNodes(in: metricMount.host) {
                if node.accessibilityPerformPress?() == true {
                    break
                }
            }
        }
        await metricMount.flush(turns: 3)
        metricMount.close()

        // 2. PanelDataTableView: empty/nil title/columns fallback, bound rows, filterBinding (empty & non-empty matches), missing cells, sort ascending/descending, row select, Run Action
        let emptyTable = PanelDataTableView(
            nodeID: "dt-empty",
            model: PanelDataTableModel(title: nil, columns: [], rows: [], sortColumnID: nil),
            store: store
        )
        #expect(emptyTable.componentDescriptor.name == "Data Table")
        let emptyTableMount = PolyglotTestHarness.mount(emptyTable, size: CGSize(width: 480, height: 220))
        await emptyTableMount.flush(turns: 3)
        emptyTableMount.close()

        let boundRowsJSON: [PolyglotJSONValue] = [
            .object([
                "id": .string("row-alpha"),
                "cells": .object(["name": .string("Alpha")]),
                "statusLabel": .string("Healthy"),
                "categoryTag": .string("Core"),
            ]),
            .object([
                "id": .string("row-beta"),
                "cells": .object(["other": .string("BetaOnly")]),
                "statusLabel": .string("Degraded"),
                "statusTone": .string("warning"),
                "categoryTag": .string("Edge"),
            ]),
            .object([
                "id": .string("row-gamma"),
                "cells": .object(["name": .string("Gamma"), "extra": .string("SearchHit")]),
            ]),
        ]
        store.apply(PanelProjectionPatch(
            projectionKey: "table.rows",
            revision: 1,
            value: ["items": .array(boundRowsJSON)]
        ))
        store.apply(PanelProjectionPatch(
            projectionKey: "$state",
            revision: 1,
            value: ["q": .string("")]
        ))

        var selectedRows: [String] = []
        var tableCommands: [(String, [String: PolyglotJSONValue])] = []
        let tableTrigger = PanelCommandTrigger(commandID: "table.run", pluginID: "p", surfaceID: "s")
        let fullTable = PanelDataTableView(
            nodeID: "dt-full",
            model: PanelDataTableModel(
                title: "Services",
                columns: [
                    PanelDataTableColumnSpec(id: "name", title: "Name", minWidth: 120, priority: 3, sortable: true),
                    PanelDataTableColumnSpec(id: "status", title: "Status", minWidth: 120, priority: 2, sortable: false),
                    PanelDataTableColumnSpec(id: "missing", title: "Missing", minWidth: 80, priority: 1, sortable: false),
                ],
                rows: [],
                selectedRowID: "row-alpha",
                sortColumnID: "name",
                sortDirection: "descending"
            ),
            binding: PanelProjectionBinding(projectionKey: "table.rows", jsonPath: "$.items"),
            filterBinding: PanelProjectionBinding(projectionKey: "$state", jsonPath: "$.q"),
            command: tableTrigger,
            store: store,
            onSelectRow: { selectedRows.append($0) },
            onTriggerCommand: { trig, args in tableCommands.append((trig.commandID, args)) }
        )
        let tableMount = PolyglotTestHarness.mount(fullTable, size: CGSize(width: 640, height: 320))
        await tableMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Run Action", in: tableMount.host))
        // Press a selectable row to cover onSelect (press any non-button or button accessibility node matching row text)
        for node in PolyglotTestHarness.allAccessibilityNodes(in: tableMount.host) {
            let lbl = PolyglotTestHarness.accessibilityText(of: node) ?? ""
            if lbl.contains("Alpha") || lbl.contains("Gamma") || lbl.contains("Healthy") || lbl.contains("row-") {
                if node.accessibilityPerformPress?() == true {
                    break
                }
            }
        }
        // Test filterBinding matching row.id, statusLabel, categoryTag, cell value, and no match
        for query in ["row-alpha", "degraded", "edge", "searchhit", "nomatch-zzz"] {
            _ = store.updateLocalState(["q": .string(query)], key: "$state")
            await tableMount.flush(turns: 2)
        }
        tableMount.close()
        #expect(tableCommands.count == 1)

        // 3. PanelSplitPaneView: vertical orientation AND horizontal accessibility resize (reduceMotion false + true)
        let verticalSplit = PanelSplitPaneView(
            nodeID: "sp-v",
            model: PanelSplitPaneModel(orientation: .vertical),
            primary: { Text("Top") },
            secondary: { Text("Bottom") }
        )
        let vMount = PolyglotTestHarness.mount(verticalSplit, size: CGSize(width: 500, height: 300))
        await vMount.flush(turns: 2)
        vMount.close()

        for reduceMotionFlag in [false, true] {
            let horizontalSplit = PanelSplitPaneView(
                nodeID: "sp-h-\(reduceMotionFlag)",
                model: PanelSplitPaneModel(
                    orientation: .horizontal,
                    secondaryWidth: 280,
                    minSecondaryWidth: 200,
                    maxSecondaryWidth: 420,
                    mainMinWidth: 300
                ),
                primary: { Text("Primary") },
                secondary: { Text("Secondary") }
            )
            let hMount = PolyglotTestHarness.mount(
                horizontalSplit,
                size: CGSize(width: 860, height: 300)
            )
            await hMount.flush()
            if let divider = PolyglotTestHarness.findAccessibilityNode(in: hMount.host, matching: {
                $0.accessibilityLabel?() == "Inspector width"
            }) {
                _ = divider.accessibilityPerformIncrement?()
                await hMount.flush(turns: 3)
            }
            hMount.close()
        }

        // 4. PanelDiffView with context + added + removed lines
        let diffView = PanelDiffView(
            nodeID: "diff-all",
            model: PanelDiffViewModel(
                title: nil,
                filePath: "Sources/App.swift",
                leftLabel: nil,
                rightLabel: nil,
                hunks: [
                    PanelDiffHunk(
                        header: "@@ -1,3 +1,3 @@",
                        lines: [
                            PanelDiffLine(kind: .context, oldLine: 1, newLine: 1, text: "let a = 1"),
                            PanelDiffLine(kind: .removed, oldLine: 2, text: "let b = 2"),
                            PanelDiffLine(kind: .added, newLine: 2, text: "let b = 3"),
                        ]
                    )
                ]
            )
        )
        let diffMount = PolyglotTestHarness.mount(diffView, size: CGSize(width: 480, height: 180))
        await diffMount.flush(turns: 2)
        diffMount.close()

        // 5. PanelStreamLogView: empty entries + nil title, bound entries, and Clear button press
        var logCleared: [String] = []
        let logTrigger = PanelCommandTrigger(commandID: "log.clear", pluginID: "p", surfaceID: "s")
        let emptyLog = PanelStreamLogView(
            nodeID: "log-empty",
            model: PanelStreamLogModel(title: nil, runID: "run-9", entries: []),
            command: logTrigger,
            store: store,
            onTriggerCommand: { trig, _ in logCleared.append(trig.commandID) }
        )
        #expect(emptyLog.componentDescriptor.name == "Stream Log")
        let emptyLogMount = PolyglotTestHarness.mount(emptyLog, size: CGSize(width: 460, height: 160))
        await emptyLogMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Clear", in: emptyLogMount.host))
        await emptyLogMount.flush(turns: 2)
        emptyLogMount.close()
        #expect(logCleared == ["log.clear"])

        store.apply(PanelProjectionPatch(
            projectionKey: "logs.live",
            revision: 1,
            value: [
                "entries": .array([
                    .object(["seq": .int(1), "timestamp": .string("10:00"), "level": .string("debug"), "text": .string("Boot")]),
                    .object(["seq": .int(2), "level": .string("error"), "text": .string("Boom")]),
                ])
            ]
        ))
        let boundLog = PanelStreamLogView(
            nodeID: "log-bound",
            model: PanelStreamLogModel(title: "Live", runID: "run-10", entries: []),
            binding: PanelProjectionBinding(projectionKey: "logs.live", jsonPath: "$.entries"),
            store: store
        )
        let boundLogMount = PolyglotTestHarness.mount(boundLog, size: CGSize(width: 460, height: 160))
        await boundLogMount.flush(turns: 2)
        boundLogMount.close()
    }

    @Test("PanelFormView covers validation errors, select defaults, input bindings, reply dispatch, and command confirm/cancel")
    func panelFormViewCompleteCoverage() async {
        // 1. Invalid form with all 3 field kinds producing validation errors + nil title/placeholder/options/boolValue
        let invalidModel = PanelFormModel(
            title: nil,
            submitLabel: "Send",
            fields: [
                PanelFormFieldSpec(id: "name", label: "Name", kind: .text, value: nil, placeholder: nil, required: true),
                PanelFormFieldSpec(id: "region", label: "Region", kind: .select, value: nil, required: true, options: nil),
                PanelFormFieldSpec(id: "agree", label: "Agree", kind: .toggle, boolValue: nil, required: true),
            ]
        )
        let invalidForm = PanelFormView(nodeID: "form-invalid", model: invalidModel)
        #expect(invalidForm.componentDescriptor.name == "Form")
        let invalidMount = PolyglotTestHarness.mount(invalidForm, size: CGSize(width: 460, height: 340))
        await invalidMount.flush()
        // Exercise TextInput and ToggleRow setters through AppKit / accessibility
        for textField in PolyglotTestHarness.subviews(of: NSTextField.self, in: invalidMount.host) where textField.isEditable {
            textField.stringValue = "Alice"
            NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: textField)
        }
        _ = PolyglotTestHarness.pressElement(named: "Agree", in: invalidMount.host)
        await invalidMount.flush(turns: 3)
        invalidMount.close()

        // 2. Valid form with select default init (value: nil, options non-empty) + replyActionID across all 4 reply statuses
        let statuses: [PanelReplyDeliveryStatus] = [.sent, .queued, .refused, .unavailable]
        for status in statuses {
            var submittedPayloads: [[String: PolyglotJSONValue]] = []
            var replyCalls = 0
            let replyModel = PanelFormModel(
                title: nil,
                submitLabel: "Submit Reply",
                fields: [
                    PanelFormFieldSpec(id: "note", label: "Note", kind: .text, value: nil, placeholder: "Add note"),
                    PanelFormFieldSpec(
                        id: "tier",
                        label: "Tier",
                        kind: .select,
                        value: nil,
                        options: [
                            PanelFormOption(id: "fast", label: "Fast"),
                            PanelFormOption(id: "safe", label: "Safe"),
                        ]
                    ),
                    PanelFormFieldSpec(id: "notify", label: "Notify", kind: .toggle, boolValue: nil),
                ]
            )
            let replyForm = PanelFormView(
                nodeID: "form-reply-\(status.rawValue)",
                model: replyModel,
                replyActionID: "reply.triage",
                replySummary: nil,
                onSubmit: { submittedPayloads.append($0) },
                onDispatchReply: { actionID, _, _, _ in
                    replyCalls += 1
                    return PanelReplyDeliveryResult(
                        correlationID: "r-\(status.rawValue)",
                        status: status,
                        message: "Reply \(actionID) \(status.rawValue)"
                    )
                }
            )
            let mount = PolyglotTestHarness.mount(replyForm, size: CGSize(width: 460, height: 360))
            await mount.flush()
            // Drive Picker selection if NSPopUpButton exists
            for popup in PolyglotTestHarness.subviews(of: NSPopUpButton.self, in: mount.host) {
                if popup.numberOfItems > 1 {
                    popup.selectItem(at: 1)
                    if let action = popup.action {
                        NSApp.sendAction(action, to: popup.target, from: popup)
                    }
                }
            }
            #expect(PolyglotTestHarness.pressElement(named: "Submit Reply", in: mount.host))
            await mount.flush()
            mount.close()
            #expect(submittedPayloads.count == 1)
            #expect(replyCalls == 1)
        }

        // 3. Valid form with command + confirmationRequired -> Cancel -> re-submit -> Confirm -> Executed
        let cmd = PanelCommandTrigger(commandID: "form.apply", pluginID: "p", surfaceID: "s", safety: .confirmRequired)
        var cancelledTokens: [String] = []
        var dispatchAttempts = 0
        let cmdForm = PanelFormView(
            nodeID: "form-cmd",
            model: PanelFormModel(
                title: "Apply Settings",
                submitLabel: "Save Form",
                fields: [
                    PanelFormFieldSpec(id: "target", label: "Target", kind: .text, value: "prod"),
                ]
            ),
            command: cmd,
            onDispatchAsync: { _, _, token in
                dispatchAttempts += 1
                if token == nil {
                    return PanelCommandExecutionResult(
                        correlationID: "fc-\(dispatchAttempts)",
                        commandID: "form.apply",
                        status: .confirmationRequired,
                        message: "Confirm save?",
                        confirmationToken: "tok-\(dispatchAttempts)"
                    )
                }
                return PanelCommandExecutionResult(
                    correlationID: "fc-\(dispatchAttempts)",
                    commandID: "form.apply",
                    status: .executed,
                    message: "Saved."
                )
            },
            onCancelConfirmation: { cancelledTokens.append($0) }
        )
        let cmdMount = PolyglotTestHarness.mount(cmdForm, size: CGSize(width: 480, height: 300))
        await cmdMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Save Form", in: cmdMount.host))
        await cmdMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Cancel", in: cmdMount.host))
        await cmdMount.flush()
        #expect(cancelledTokens == ["tok-1"])

        #expect(PolyglotTestHarness.pressElement(named: "Save Form", in: cmdMount.host))
        await cmdMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Confirm", in: cmdMount.host))
        await cmdMount.flush()
        cmdMount.close()
        #expect(dispatchAttempts == 3)
    }

    @Test("PanelButtonView, PanelToggleView, PanelActionBarView cover replies, confirm/cancel, bindings, and onChange")
    func statefulControlsCompleteCoverage() async {
        // 1. PanelButtonView: nil title/text fallback + all 4 reply statuses + command confirm/cancel
        let bareButton = PanelButtonView(node: PolyglotPanelNode(id: "btn-bare", kind: .button))
        #expect(bareButton.componentDescriptor.name == "Button")
        let bareBtnMount = PolyglotTestHarness.mount(bareButton, size: CGSize(width: 240, height: 80))
        await bareBtnMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Action", in: bareBtnMount.host))
        bareBtnMount.close()

        for status in [PanelReplyDeliveryStatus.sent, .queued, .refused, .unavailable] {
            let replyNode = PolyglotPanelNode(
                id: "btn-rep-\(status.rawValue)",
                kind: .button,
                title: "Reply \(status.rawValue)",
                props: ["replyActionID": .string("act.reply"), "primary": .bool(true)]
            )
            var replied = 0
            let view = PanelButtonView(
                node: replyNode,
                onDispatchReply: { _, _, _, _ in
                    replied += 1
                    return PanelReplyDeliveryResult(correlationID: "br", status: status, message: status.rawValue)
                }
            )
            let mount = PolyglotTestHarness.mount(view, size: CGSize(width: 320, height: 100))
            await mount.flush()
            #expect(PolyglotTestHarness.pressElement(named: "Reply \(status.rawValue)", in: mount.host))
            await mount.flush()
            mount.close()
            #expect(replied == 1)
        }

        let btnCmd = PanelCommandTrigger(commandID: "btn.danger", pluginID: "p", surfaceID: "s", safety: .confirmRequired)
        var btnCancels: [String] = []
        var btnAttempts = 0
        let btnCmdView = PanelButtonView(
            node: PolyglotPanelNode(id: "btn-cmd", kind: .button, title: "Purge", command: btnCmd),
            onDispatchAsync: { _, _, token in
                btnAttempts += 1
                if token == nil {
                    return PanelCommandExecutionResult(
                        correlationID: "bc-\(btnAttempts)",
                        commandID: "btn.danger",
                        status: .confirmationRequired,
                        message: "Confirm purge?",
                        confirmationToken: "btok-\(btnAttempts)"
                    )
                }
                return PanelCommandExecutionResult(
                    correlationID: "bc-\(btnAttempts)",
                    commandID: "btn.danger",
                    status: .executed,
                    message: "Purged"
                )
            },
            onCancelConfirmation: { btnCancels.append($0) }
        )
        let btnCmdMount = PolyglotTestHarness.mount(btnCmdView, size: CGSize(width: 420, height: 140))
        await btnCmdMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Purge", in: btnCmdMount.host))
        await btnCmdMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Cancel", in: btnCmdMount.host))
        await btnCmdMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Purge", in: btnCmdMount.host))
        await btnCmdMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Confirm", in: btnCmdMount.host))
        await btnCmdMount.flush()
        btnCmdMount.close()
        #expect(btnCancels == ["btok-1"])
        #expect(btnAttempts == 3)

        // 2. PanelToggleView: nil title/text/props, nested/non-$. applyToggleMutation, toggle press confirm/cancel, and onChange
        let store = PanelProjectionStore()
        let nestedBinding = PanelProjectionBinding(projectionKey: "$state", jsonPath: "$.a.b")
        let plainBinding = PanelProjectionBinding(projectionKey: "$state", jsonPath: "plain")
        PanelToggleView.applyToggleMutation(
            newValue: true,
            node: PolyglotPanelNode(id: "t-nested", kind: .toggle, binding: nestedBinding),
            store: store,
            onInteract: nil
        )
        PanelToggleView.applyToggleMutation(
            newValue: false,
            node: PolyglotPanelNode(id: "t-plain", kind: .toggle, binding: plainBinding),
            store: store,
            onInteract: nil
        )
        #expect(store.slot(for: "$state").value.objectValue?["value"] == .bool(false))

        let bareToggleNode = PolyglotPanelNode(id: "tog-bare", kind: .toggle)
        let bareToggle = PanelToggleView(node: bareToggleNode, store: store)
        #expect(bareToggle.componentDescriptor.name == "Toggle")

        _ = store.updateLocalState(["liveFlag": .bool(false)], key: "$state")
        let driver = ToggleDriver()
        var togCancels: [String] = []
        var togAttempts = 0
        let togMount = PolyglotTestHarness.mount(
            ToggleObserverHost(
                driver: driver,
                store: store,
                onDispatchAsync: { _, _, token in
                    togAttempts += 1
                    if token == nil {
                        return PanelCommandExecutionResult(
                            correlationID: "tc-\(togAttempts)",
                            commandID: "tog.cmd",
                            status: .confirmationRequired,
                            message: "Confirm toggle?",
                            confirmationToken: "ttok-\(togAttempts)"
                        )
                    }
                    return PanelCommandExecutionResult(
                        correlationID: "tc-\(togAttempts)",
                        commandID: "tog.cmd",
                        status: .executed,
                        message: "Toggled"
                    )
                },
                onCancel: { togCancels.append($0) }
            ),
            size: CGSize(width: 440, height: 220)
        )
        await togMount.flush()
        // Trigger both onChange handlers
        _ = store.updateLocalState(["liveFlag": .bool(true)], key: "$state")
        driver.unboundValue = true
        await togMount.flush()

        // Press the bound toggle -> Cancel -> Press again -> Confirm
        #expect(PolyglotTestHarness.pressElement(named: "tog-bound", in: togMount.host))
        await togMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Cancel", in: togMount.host))
        await togMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "tog-bound", in: togMount.host))
        await togMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Confirm", in: togMount.host))
        await togMount.flush()
        togMount.close()
        #expect(togCancels == ["ttok-1"])
        #expect(togAttempts == 3)

        // 3. PanelActionBarView: nil props, non-object skipped, missing fields defaults, sync trigger fallback, replies (all 4 statuses), async confirm/cancel
        let emptyBar = PanelActionBarView(node: PolyglotPanelNode(id: "ab-empty", kind: .actionBar))
        #expect(emptyBar.componentDescriptor.name == "Action Bar")
        let emptyBarMount = PolyglotTestHarness.mount(emptyBar, size: CGSize(width: 300, height: 80))
        await emptyBarMount.flush(turns: 2)
        emptyBarMount.close()

        var syncTriggered: [String] = []
        let syncBarNode = PolyglotPanelNode(
            id: "ab-sync",
            kind: .actionBar,
            props: [
                "actions": .array([
                    .string("ignored-non-object"),
                    .object([:]),
                    .object(["id": .string("p1"), "label": .string("SyncCmd"), "primary": .bool(true), "commandID": .string("cmd.sync")]),
                    .object(["id": .string("p2"), "label": .string("SecondPrimary"), "primary": .bool(true), "safety": .string("readOnly")]),
                ])
            ]
        )
        let syncBarMount = PolyglotTestHarness.mount(
            PanelActionBarView(
                node: syncBarNode,
                onTriggerCommand: { trig, _ in syncTriggered.append(trig.commandID) }
            ),
            size: CGSize(width: 480, height: 100)
        )
        await syncBarMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "action-1", in: syncBarMount.host))
        #expect(PolyglotTestHarness.pressElement(named: "SyncCmd", in: syncBarMount.host))
        #expect(PolyglotTestHarness.pressElement(named: "SecondPrimary", in: syncBarMount.host))
        await syncBarMount.flush(turns: 2)
        syncBarMount.close()
        #expect(syncTriggered == ["cmd.sync"])

        // ActionBar async reply (all 4 statuses) + async command confirm/cancel with ownerPluginID & enforceConfirmForThirdParty
        for status in [PanelReplyDeliveryStatus.sent, .queued, .refused, .unavailable] {
            let replyBarNode = PolyglotPanelNode(
                id: "ab-rep-\(status.rawValue)",
                kind: .actionBar,
                props: [
                    "actions": .array([
                        .object(["id": .string("r1"), "label": .string("SendReply"), "replyActionID": .string("act.ab")]),
                    ])
                ]
            )
            let rMount = PolyglotTestHarness.mount(
                PanelActionBarView(
                    node: replyBarNode,
                    onDispatchReply: { _, _, _, _ in
                        PanelReplyDeliveryResult(correlationID: "abr", status: status, message: status.rawValue)
                    }
                ),
                size: CGSize(width: 360, height: 100)
            )
            await rMount.flush()
            #expect(PolyglotTestHarness.pressElement(named: "SendReply", in: rMount.host))
            await rMount.flush()
            rMount.close()
        }

        var abCancels: [String] = []
        var abAttempts = 0
        let asyncBarNode = PolyglotPanelNode(
            id: "ab-async",
            kind: .actionBar,
            props: [
                "actions": .array([
                    .object([
                        "id": .string("run"),
                        "label": .string("Deploy"),
                        "commandID": .string("ops.deploy"),
                        "safety": .string("confirmRequired"),
                    ])
                ])
            ]
        )
        let abMount = PolyglotTestHarness.mount(
            PanelActionBarView(
                node: asyncBarNode,
                ownerPluginID: "thirdparty.ops",
                enforceConfirmForThirdParty: true,
                onDispatchAsync: { _, _, token in
                    abAttempts += 1
                    if token == nil {
                        return PanelCommandExecutionResult(
                            correlationID: "ab-\(abAttempts)",
                            commandID: "ops.deploy",
                            status: .confirmationRequired,
                            message: "Confirm deploy?",
                            confirmationToken: "abtok-\(abAttempts)"
                        )
                    }
                    return PanelCommandExecutionResult(
                        correlationID: "ab-\(abAttempts)",
                        commandID: "ops.deploy",
                        status: .executed,
                        message: "Deployed"
                    )
                },
                onCancelConfirmation: { abCancels.append($0) }
            ),
            size: CGSize(width: 440, height: 140)
        )
        await abMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Deploy", in: abMount.host))
        await abMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Cancel", in: abMount.host))
        await abMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Deploy", in: abMount.host))
        await abMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Confirm", in: abMount.host))
        await abMount.flush()
        abMount.close()
        #expect(abCancels == ["abtok-1"])
        #expect(abAttempts == 3)
    }

    @Test("OpenUI views: PanelChartView, KPIGrid, Tabs, Accordion, Callout, Timeline, UnsupportedFallback, and Renderer")
    func openUIComponentsFallbackAndInteractiveCoverage() async {
        let store = PanelProjectionStore()
        store.apply(PanelProjectionPatch(
            projectionKey: "callout.msg",
            revision: 1,
            value: ["body": .string("Bound Callout Body")]
        ))

        // PanelUnsupportedNodeFallbackView & PanelChartView
        let unsupported = PanelUnsupportedNodeFallbackView(
            node: PolyglotPanelNode(id: "u1", kind: PolyglotPanelComponentKind(rawValue: "custom.unknown")),
            detailMessage: "Custom detail"
        )
        #expect(unsupported.componentDescriptor.name == "custom.unknown")

        let chartBare = PanelChartView(node: PolyglotPanelNode(id: "ch-1", kind: .chart))
        #expect(chartBare.componentDescriptor.name == "Chart")

        // PanelKPIGridView with availableWidth == 0, nil children, and explicit title
        #expect(PanelKPIGridView.columnCount(forChildCount: 2, availableWidth: 0) == 2)
        let kpiEmpty = PanelKPIGridView(
            node: PolyglotPanelNode(id: "kpi-1", kind: .kpiGrid, title: "KPIs", children: nil),
            store: store
        )

        // PanelTabsView with nil children AND interactive tab switch (tab with nil title)
        let tabsEmpty = PanelTabsView(
            node: PolyglotPanelNode(id: "tabs-empty", kind: .tabs, children: nil),
            store: store
        )
        var tabInteractions: [String] = []
        let tabsInteractive = PanelTabsView(
            node: PolyglotPanelNode(
                id: "tabs-live",
                kind: .tabs,
                children: [
                    PolyglotPanelNode(id: "tab-one", kind: .label, title: "First", text: "One"),
                    PolyglotPanelNode(id: "tab-two", kind: .label, title: nil, text: "Two"),
                ]
            ),
            store: store,
            onInteract: { _, evt, args in tabInteractions.append("\(evt):\(args["tabID"]?.stringValue ?? "")") }
        )

        // PanelAccordionView with nil title/children + toggle click
        let accordionBare = PanelAccordionView(
            node: PolyglotPanelNode(
                id: "acc-bare",
                kind: .accordion,
                title: nil,
                props: ["expanded": .bool(true)],
                children: nil
            ),
            store: store
        )
        #expect(accordionBare.componentDescriptor.name == "Accordion")

        // PanelCalloutView: bare nil tone/title/text/binding, bound text, and action button click
        var calloutCommands: [String] = []
        let calloutBare = PanelCalloutView(
            node: PolyglotPanelNode(id: "co-bare", kind: .callout),
            store: store
        )
        #expect(calloutBare.componentDescriptor.name == "Callout")
        let calloutBoundAction = PanelCalloutView(
            node: PolyglotPanelNode(
                id: "co-act",
                kind: .callout,
                title: "Notice",
                text: nil,
                tone: .accent,
                binding: PanelProjectionBinding(projectionKey: "callout.msg", jsonPath: "$.body"),
                command: PanelCommandTrigger(commandID: "callout.fix", pluginID: "p", surfaceID: "s"),
                props: ["actionLabel": .string("Fix Now")]
            ),
            store: store,
            onTriggerCommand: { trig, _ in calloutCommands.append(trig.commandID) }
        )

        // PanelTimelineView: nil title/props AND malformed/missing-field items
        let timelineBare = PanelTimelineView(node: PolyglotPanelNode(id: "tl-bare", kind: .timeline))
        #expect(timelineBare.componentDescriptor.name == "Timeline")
        let timelineFallback = PanelTimelineView(
            node: PolyglotPanelNode(
                id: "tl-fb",
                kind: .timeline,
                title: "Steps",
                props: [
                    "items": .array([
                        .string("skip-non-object"),
                        .object([:]),
                    ])
                ]
            )
        )

        // PolyglotPanelRenderer with nil title
        let bareRenderer = PolyglotPanelRenderer(
            document: PolyglotPanelDocument(
                panelID: "bare.doc",
                title: nil,
                revision: 1,
                root: PolyglotPanelNode(id: "r", kind: .slot, children: nil)
            ),
            store: store
        )
        #expect(bareRenderer.componentDescriptor.name == "bare.doc")

        let staticMount = PolyglotTestHarness.mount(
            VStack(alignment: .leading, spacing: 8) {
                unsupported
                chartBare
                kpiEmpty
                tabsEmpty
                calloutBare
                timelineBare
                timelineFallback
                bareRenderer
            },
            size: CGSize(width: 560, height: 900)
        )
        await staticMount.flush(turns: 3)
        staticMount.close()

        let tabsMount = PolyglotTestHarness.mount(tabsInteractive, size: CGSize(width: 480, height: 160))
        await tabsMount.flush()
        _ = PolyglotTestHarness.pressElement(named: "tab-two", in: tabsMount.host)
        await tabsMount.flush(turns: 3)
        tabsMount.close()

        let accMount = PolyglotTestHarness.mount(accordionBare, size: CGSize(width: 480, height: 160))
        await accMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "acc-bare", in: accMount.host))
        await accMount.flush(turns: 3)
        accMount.close()

        let coMount = PolyglotTestHarness.mount(calloutBoundAction, size: CGSize(width: 480, height: 180))
        await coMount.flush()
        #expect(PolyglotTestHarness.pressElement(named: "Fix Now", in: coMount.host))
        await coMount.flush(turns: 3)
        coMount.close()

        _ = tabInteractions
        #expect(calloutCommands == ["callout.fix"])
    }

    @Test("PanelNodeRenderContext & PanelNodeRendererRegistry cover all built-in fallback branches, PanelLeaf inputs, and method thunks")
    func renderContextAndRegistryCompleteCoverage() async {
        let store = PanelProjectionStore()
        let dispatcher = HostAuthorizedPanelCommandDispatcher()
        let replyDispatcher = HostPanelReplyDispatcher { reply in
            PanelReplyDeliveryResult(correlationID: "r-ctx", status: .sent, message: "Sent \(reply.actionID)")
        }
        var cancelled: [String] = []
        dispatcher.setCancelConfirmationHandler { cancelled.append($0) }
        var interactions: [(String, String)] = []

        // 1. PanelNodeRenderContext direct method coverage (nil & non-nil dispatchers, sanitizedTrigger, dispatchTrigger, dispatchReplyAsync, cancelConfirmation)
        let cmd = PanelCommandTrigger(commandID: "ctx.run", pluginID: "orig.plugin", surfaceID: "ctx.surf", safety: .standard)
        let nilCtx = PanelNodeRenderContext(
            node: PolyglotPanelNode(id: "n-nil", kind: .label),
            theme: .helms,
            store: store,
            dispatcher: nil,
            replyDispatcher: nil,
            blockID: nil,
            onInteract: { id, evt, _ in interactions.append((id, evt)) }
        )
        #expect(nilCtx.sanitizedTrigger(cmd).pluginID == "orig.plugin")
        #expect(nilCtx.sanitizedTrigger(cmd).safety == .standard)
        #expect(await nilCtx.dispatchTriggerAsync(cmd) == nil)
        nilCtx.dispatchTrigger(cmd, [:])
        #expect(await nilCtx.dispatchReplyAsync(actionID: "a1", label: "L1") == nil)
        nilCtx.cancelConfirmation("ignored")

        let liveCtx = PanelNodeRenderContext(
            node: PolyglotPanelNode(id: "n-live", kind: .button, command: nil),
            theme: .helms,
            store: store,
            dispatcher: dispatcher,
            replyDispatcher: replyDispatcher,
            blockID: nil,
            sourceThreadID: "th-1",
            onInteract: { id, evt, _ in interactions.append((id, evt)) }
        )
        liveCtx.dispatchTrigger(cmd, ["k": .string("v")])
        let repResult = await liveCtx.dispatchReplyAsync(actionID: "rep.1", label: "Confirm", summaryMarkdown: nil)
        #expect(repResult?.status == .sent)
        liveCtx.cancelConfirmation("ctx-tok")
        await Task.yield()
        #expect(cancelled == ["ctx-tok"])

        // 2. Direct forwardPanelLeafInput + ignorePanelLeafInput coverage for all 5 PluginPanel.Input cases
        PanelNodeRendererRegistry.ignorePanelLeafInput(.press)
        let leafCmdCtx = PanelNodeRenderContext(
            node: PolyglotPanelNode(
                id: "leaf-1",
                kind: .search,
                binding: PanelProjectionBinding(projectionKey: "$state", jsonPath: "$.searchQuery"),
                command: cmd
            ),
            theme: .helms,
            store: store,
            dispatcher: dispatcher,
            onInteract: { id, evt, _ in interactions.append((id, evt)) }
        )
        PanelNodeRendererRegistry.forwardPanelLeafInput(.press, context: leafCmdCtx)
        PanelNodeRendererRegistry.forwardPanelLeafInput(.change(true), context: leafCmdCtx)
        PanelNodeRendererRegistry.forwardPanelLeafInput(.choose("opt-1"), context: leafCmdCtx)
        PanelNodeRendererRegistry.forwardPanelLeafInput(.query("alpha"), context: leafCmdCtx)
        PanelNodeRendererRegistry.forwardPanelLeafInput(
            .contact(option: "ada", kind: .message, subject: "Hi", body: "Hello"),
            context: leafCmdCtx
        )
        #expect(store.resolveText(PanelProjectionBinding(projectionKey: "$state", jsonPath: "$.searchQuery"), default: "") == "alpha")

        // Nested jsonPath and plain jsonPath in .query
        let leafNestedCtx = PanelNodeRenderContext(
            node: PolyglotPanelNode(
                id: "leaf-2",
                kind: .search,
                binding: PanelProjectionBinding(projectionKey: "$state", jsonPath: "$.a.b")
            ),
            theme: .helms,
            store: store,
            dispatcher: nil,
            onInteract: nil
        )
        PanelNodeRendererRegistry.forwardPanelLeafInput(.query("nested"), context: leafNestedCtx)
        let leafPlainCtx = PanelNodeRenderContext(
            node: PolyglotPanelNode(
                id: "leaf-3",
                kind: .search,
                binding: PanelProjectionBinding(projectionKey: "$state", jsonPath: "plain")
            ),
            theme: .helms,
            store: store,
            dispatcher: nil,
            onInteract: nil
        )
        PanelNodeRendererRegistry.forwardPanelLeafInput(.query("plainval"), context: leafPlainCtx)
        #expect(store.resolveText(PanelProjectionBinding(projectionKey: "$state", jsonPath: "$.query"), default: "") == "plainval")

        // 3. Registry statusLight all branches, unregister(kind:), and unknown kind fallback render
        let registry = PanelNodeRendererRegistry()
        let tempKind = PolyglotPanelComponentKind(rawValue: "temp.unregister.v1")
        #expect(registry.register(kind: tempKind, pluginID: "temp.plugin") { _ in AnyView(EmptyView()) })
        registry.unregister(kind: tempKind)
        #expect(!registry.hasRenderer(for: tempKind))
        #expect(PanelNodeRendererRegistry.statusLight(for: nil, state: "live") == .live)
        #expect(PanelNodeRendererRegistry.statusLight(for: nil, state: "neutral") == .neutral)
        #expect(PanelNodeRendererRegistry.statusLight(for: .primary, state: "unrecognized") == .neutral)
        _ = registry.render(PanelNodeRenderContext(
            node: PolyglotPanelNode(id: "unk", kind: PolyglotPanelComponentKind(rawValue: "unknown.kind")),
            theme: .helms,
            store: store,
            dispatcher: nil,
            onInteract: nil
        ))

        // 4. Render ALL built-in kinds with minimal/nil optional props via PolyglotPanelNodeView to cover every `??` autoclosure
        let labelBinding = PanelProjectionBinding(projectionKey: "$state", jsonPath: "$.missingKey")
        let minimalNodes: [PolyglotPanelNode] = [
            PolyglotPanelNode(id: "c-empty", kind: .column, children: nil),
            PolyglotPanelNode(id: "r-empty", kind: .row, children: nil),
            PolyglotPanelNode(id: "s-empty", kind: .section, children: nil),
            PolyglotPanelNode(id: "sl-empty", kind: .slot, children: nil),
            PolyglotPanelNode(id: "mc-min", kind: .metricCard),
            PolyglotPanelNode(
                id: "dt-min",
                kind: .dataTable,
                props: [
                    "filterBinding": .object(["projectionKey": .string("$state"), "jsonPath": .string("$.q")]),
                ]
            ),
            PolyglotPanelNode(
                id: "dt-scope",
                kind: .dataTable,
                props: [
                    "filterBinding": .object([
                        "projectionKey": .string("$state"),
                        "jsonPath": .string("$.q"),
                        "scope": .string("project"),
                    ]),
                ]
            ),
            PolyglotPanelNode(id: "sp-min", kind: .splitPane),
            PolyglotPanelNode(id: "df-min", kind: .diffView),
            PolyglotPanelNode(id: "fm-min", kind: .form),
            PolyglotPanelNode(id: "lg-min", kind: .streamLog),
            PolyglotPanelNode(id: "lb-min", kind: .label, text: nil, tone: .primary, binding: labelBinding),
            PolyglotPanelNode(id: "lb-bare", kind: .label, text: nil, tone: nil, binding: nil),
            PolyglotPanelNode(id: "bg-min", kind: .badge, title: nil, text: nil, tone: .danger, binding: labelBinding),
            PolyglotPanelNode(id: "lt-min", kind: .light, title: nil, text: nil, tone: .warning, binding: labelBinding),
            PolyglotPanelNode(id: "ch-min", kind: .choice, props: ["options": .array([.string("Raw"), .int(5), .object([:])])]),
            PolyglotPanelNode(id: "cf-min", kind: .confirm),
            PolyglotPanelNode(id: "sr-min", kind: .search),
            PolyglotPanelNode(id: "pr-min", kind: .person),
            PolyglotPanelNode(
                id: "pr-full",
                kind: .person,
                title: "Ada",
                props: [
                    "handle": .string("@ada"),
                    "status": .string("ok"),
                    "contacts": .array([.string("message"), .string("mention")]),
                ]
            ),
            PolyglotPanelNode(id: "kv-min", kind: .keyValue, title: "Meta", props: ["items": .array([.object(["key": .string("k"), "value": .string("v")])])]),
            PolyglotPanelNode(id: "gc-min", kind: .generativeCanvas),
        ]

        let minimalRoot = PolyglotPanelNode(id: "min-root", kind: .column, children: minimalNodes)
        let minMount = PolyglotTestHarness.mount(
            ScrollView {
                PolyglotPanelNodeView(
                    node: minimalRoot,
                    store: store,
                    dispatcher: dispatcher,
                    replyDispatcher: replyDispatcher,
                    registry: registry,
                    onInteract: { id, evt, _ in interactions.append((id, evt)) }
                )
            },
            size: CGSize(width: 640, height: 900)
        )
        await minMount.flush(turns: 4)
        minMount.close()

        // 5. Render interactive nodes through PolyglotPanelNodeView so ALL registry callback thunks
        //    (ctx.dispatchTrigger, ctx.dispatchTriggerAsync, ctx.dispatchReplyAsync, ctx.cancelConfirmation,
        //     onSelectRow, onSubmit, and PanelLeaf send closures) execute!
        let confirmCmd = PanelCommandTrigger(commandID: "reg.confirm", pluginID: "p", surfaceID: "s", safety: .confirmRequired)
        let stdCmd = PanelCommandTrigger(commandID: "reg.std", pluginID: "p", surfaceID: "s", safety: .standard)

        let thunkNodes: [PolyglotPanelNode] = [
            // metricCard -> ctx.dispatchTrigger
            PolyglotPanelNode(
                id: "th-mc",
                kind: .metricCard,
                title: "MetricThunk",
                command: stdCmd,
                props: ["value": .string("1"), "actionLabel": .string("RunMetric")]
            ),
            // dataTable -> onSelectRow + ctx.dispatchTrigger
            PolyglotPanelNode(
                id: "th-dt",
                kind: .dataTable,
                title: "TableThunk",
                command: stdCmd,
                props: [
                    "columns": .array([.object(["id": .string("name"), "title": .string("Name")])]),
                    "rows": .array([.object(["id": .string("r1"), "cells": .object(["name": .string("RowOne")])])]),
                    "selectedRowID": .string("r1"),
                ]
            ),
            // form (reply) -> onSubmit + ctx.dispatchReplyAsync
            PolyglotPanelNode(
                id: "th-fm-rep",
                kind: .form,
                props: [
                    "submitLabel": .string("SubmitFormReply"),
                    "replyActionID": .string("fm.rep"),
                    "fields": .array([.object([
                        "id": .string("x"),
                        "label": .string("X"),
                        "kind": .string("text"),
                        "value": .string("1"),
                        "required": .bool(false),
                    ])]),
                ]
            ),
            // form (cmd) -> ctx.dispatchTriggerAsync + ctx.cancelConfirmation
            PolyglotPanelNode(
                id: "th-fm-cmd",
                kind: .form,
                command: confirmCmd,
                props: [
                    "submitLabel": .string("SubmitFormCmd"),
                    "fields": .array([.object([
                        "id": .string("x"),
                        "label": .string("X"),
                        "kind": .string("text"),
                        "value": .string("1"),
                        "required": .bool(false),
                    ])]),
                ]
            ),
            // streamLog -> ctx.dispatchTrigger
            PolyglotPanelNode(
                id: "th-lg",
                kind: .streamLog,
                title: "LogThunk",
                command: stdCmd
            ),
            // button (reply) -> ctx.dispatchReplyAsync
            PolyglotPanelNode(
                id: "th-bt-rep",
                kind: .button,
                title: "BtnReplyThunk",
                props: ["replyActionID": .string("bt.rep")]
            ),
            // button (cmd) -> ctx.dispatchTriggerAsync + ctx.cancelConfirmation
            PolyglotPanelNode(
                id: "th-bt-cmd",
                kind: .button,
                title: "BtnCmdThunk",
                command: confirmCmd
            ),
            // toggle -> ctx.dispatchTriggerAsync + ctx.cancelConfirmation
            PolyglotPanelNode(
                id: "th-tg",
                kind: .toggle,
                title: "ToggleThunk",
                command: confirmCmd
            ),
            // choice -> PanelLeaf send
            PolyglotPanelNode(
                id: "th-ch",
                kind: .choice,
                title: "Pick",
                command: stdCmd,
                props: ["action": .string("ChooseNow"), "options": .array([.object(["id": .string("o1"), "label": .string("Opt1")])])]
            ),
            // confirm -> PanelLeaf send
            PolyglotPanelNode(
                id: "th-cf",
                kind: .confirm,
                title: "DeleteThing",
                text: "Really?",
                command: stdCmd,
                props: ["verb": .string("ConfirmDelete")]
            ),
            // search -> PanelLeaf send
            PolyglotPanelNode(
                id: "th-sr",
                kind: .search,
                title: "FindOne",
                command: stdCmd,
                props: ["action": .string("InviteOne"), "options": .array([.object(["id": .string("u1"), "label": .string("Grace")])])]
            ),
            // callout -> ctx.dispatchTrigger
            PolyglotPanelNode(
                id: "th-co",
                kind: .callout,
                title: "Alert",
                text: "Check",
                command: stdCmd,
                props: ["actionLabel": .string("CalloutGo")]
            ),
            // actionBar (reply + cmd) -> ctx.dispatchTriggerAsync + ctx.dispatchReplyAsync + ctx.cancelConfirmation
            PolyglotPanelNode(
                id: "th-ab",
                kind: .actionBar,
                props: [
                    "actions": .array([
                        .object(["id": .string("abr"), "label": .string("ABReply"), "replyActionID": .string("ab.rep")]),
                        .object(["id": .string("abc"), "label": .string("ABCmd"), "commandID": .string("ab.cmd"), "safety": .string("confirmRequired")]),
                    ])
                ]
            ),
            // checklist -> ctx.dispatchTriggerAsync + ctx.cancelConfirmation
            PolyglotPanelNode(
                id: "th-ck",
                kind: .checklist,
                title: "Checks",
                command: confirmCmd,
                props: [
                    "actionLabel": .string("RunChecks"),
                    "items": .array([.object(["id": .string("c1"), "label": .string("Item 1"), "checked": .bool(true)])]),
                ]
            ),
            // stepper -> ctx.dispatchTriggerAsync + ctx.cancelConfirmation
            PolyglotPanelNode(
                id: "th-st",
                kind: .stepper,
                title: "Wizard",
                command: confirmCmd,
                props: [
                    "finishLabel": .string("FinishWiz"),
                    "steps": .array([.object(["id": .string("s1"), "title": .string("Step 1")])]),
                ]
            ),
            // treeView -> ctx.dispatchTrigger
            PolyglotPanelNode(
                id: "th-tr",
                kind: .treeView,
                title: "Tree",
                command: stdCmd,
                props: [
                    "items": .array([.object(["id": .string("n1"), "label": .string("TreeLeaf")])]),
                ]
            ),
            // kanban -> ctx.dispatchTrigger
            PolyglotPanelNode(
                id: "th-kb",
                kind: .kanban,
                title: "Board",
                command: stdCmd,
                props: [
                    "columns": .array([
                        .object([
                            "id": .string("todo"),
                            "title": .string("Todo"),
                            "cards": .array([.object(["id": .string("card1"), "title": .string("KanbanCard")])]),
                        ]),
                        .object([
                            "id": .string("done"),
                            "title": .string("Done"),
                            "cards": .array([]),
                        ]),
                    ]),
                ]
            ),
        ]

        // Mount each interactive thunk node individually so buttons/Cancel targets never collide!
        for node in thunkNodes {
            let m = PolyglotTestHarness.mount(
                PolyglotPanelNodeView(
                    node: node,
                    store: store,
                    dispatcher: dispatcher,
                    replyDispatcher: replyDispatcher,
                    registry: registry,
                    onInteract: { id, evt, _ in interactions.append((id, evt)) }
                ),
                size: CGSize(width: 560, height: 340)
            )
            await m.flush()
            switch node.id {
            case "th-mc":
                for n in PolyglotTestHarness.allAccessibilityNodes(in: m.host) {
                    if n.accessibilityPerformPress?() == true { break }
                }
            case "th-dt":
                _ = PolyglotTestHarness.pressElement(named: "Run Action", in: m.host)
                for n in PolyglotTestHarness.allAccessibilityNodes(in: m.host) {
                    if (PolyglotTestHarness.accessibilityText(of: n) ?? "").contains("RowOne") {
                        if n.accessibilityPerformPress?() == true { break }
                    }
                }
            case "th-fm-rep":
                _ = PolyglotTestHarness.pressElement(named: "SubmitFormReply", in: m.host)
            case "th-fm-cmd":
                _ = PolyglotTestHarness.pressElement(named: "SubmitFormCmd", in: m.host)
                await m.flush()
                _ = PolyglotTestHarness.pressElement(named: "Cancel", in: m.host)
            case "th-lg":
                _ = PolyglotTestHarness.pressElement(named: "Clear", in: m.host)
            case "th-bt-rep":
                _ = PolyglotTestHarness.pressElement(named: "BtnReplyThunk", in: m.host)
            case "th-bt-cmd":
                _ = PolyglotTestHarness.pressElement(named: "BtnCmdThunk", in: m.host)
                await m.flush()
                _ = PolyglotTestHarness.pressElement(named: "Cancel", in: m.host)
            case "th-tg":
                _ = PolyglotTestHarness.pressElement(named: "ToggleThunk", in: m.host)
                await m.flush()
                _ = PolyglotTestHarness.pressElement(named: "Cancel", in: m.host)
            case "th-ch":
                _ = PolyglotTestHarness.pressElement(named: "ChooseNow", in: m.host)
            case "th-cf":
                _ = PolyglotTestHarness.pressElement(named: "DeleteThing", in: m.host)
                await m.flush()
                _ = PolyglotTestHarness.pressElement(named: "ConfirmDelete", in: m.host)
            case "th-sr":
                // Select suggestion row to expand PanelCard, then click InviteOne
                _ = PolyglotTestHarness.pressElement(named: "Grace", in: m.host)
                await m.flush()
                _ = PolyglotTestHarness.pressElement(named: "InviteOne", in: m.host)
            case "th-co":
                _ = PolyglotTestHarness.pressElement(named: "CalloutGo", in: m.host)
            case "th-ab":
                _ = PolyglotTestHarness.pressElement(named: "ABReply", in: m.host)
                await m.flush()
                _ = PolyglotTestHarness.pressElement(named: "ABCmd", in: m.host)
                await m.flush()
                _ = PolyglotTestHarness.pressElement(named: "Cancel", in: m.host)
            case "th-ck":
                _ = PolyglotTestHarness.pressElement(named: "RunChecks", in: m.host)
                await m.flush()
                _ = PolyglotTestHarness.pressElement(named: "Cancel", in: m.host)
            case "th-st":
                _ = PolyglotTestHarness.pressElement(named: "FinishWiz", in: m.host)
                await m.flush()
                _ = PolyglotTestHarness.pressElement(named: "Cancel", in: m.host)
            case "th-tr":
                _ = PolyglotTestHarness.pressElement(named: "TreeLeaf", in: m.host)
            case "th-kb":
                // Press move/card button in kanban
                for n in PolyglotTestHarness.allAccessibilityNodes(in: m.host) {
                    if n.accessibilityRole?() == .button {
                        _ = n.accessibilityPerformPress?()
                    }
                }
            default:
                break
            }
            await m.flush(turns: 4)
            m.close()
        }

        // Also trigger PanelLeaf(.person) contact form send so the .person send closure executes!
        let personNode = PolyglotPanelNode(
            id: "th-person",
            kind: .person,
            title: "Ada",
            command: stdCmd,
            props: [
                "handle": .string("@ada"),
                "contacts": .array([.string("message")]),
            ]
        )
        let personMount = PolyglotTestHarness.mount(
            PolyglotPanelNodeView(
                node: personNode,
                store: store,
                dispatcher: dispatcher,
                registry: registry,
                onInteract: { id, evt, _ in interactions.append((id, evt)) }
            ),
            size: CGSize(width: 480, height: 320)
        )
        await personMount.flush()
        _ = PolyglotTestHarness.pressElement(named: "Message Ada", in: personMount.host)
        await personMount.flush()
        let fields = PolyglotTestHarness.subviews(of: NSTextField.self, in: personMount.host).filter(\.isEditable)
        for (idx, field) in fields.enumerated() {
            field.stringValue = idx == 0 ? "Hello" : "Body message"
            NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: field)
        }
        await personMount.flush()
        _ = PolyglotTestHarness.pressElement(named: "Send", in: personMount.host)
        await personMount.flush(turns: 4)
        personMount.close()

        #expect(!interactions.isEmpty)
    }
}
