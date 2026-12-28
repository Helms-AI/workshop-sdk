import AppKit
import SwiftUI
import Testing
import UIBase
import WorkshopPanelsV4
import WorkshopTheme

@Suite("Phase 4 GenerativeSurfaceChromeBar (@helms-ai/generative-surface@1)")
@MainActor
struct GenerativeSurfaceChromeTests {
    @Test("Contract ID, slot IDs, and InspectableComponent descriptor match spec")
    func contractAndDescriptorMetadata() {
        #expect(GenerativeSurfaceChromeContract.contractID == "@helms-ai/generative-surface@1")
        #expect(GenerativeSurfaceChromeContract.chromeTrailingSlotID == "assistant.generative-ui.chrome.trailing")
        #expect(GenerativeSurfaceChromeContract.pinnedWorkbenchSlotID == "workbench.generative-ui.pinned")

        let payload = GenerativeSurfacePayload(
            blockID: "blk-42",
            title: "Build Metrics",
            format: "OpenUI",
            source: "root = Text(\"OK\")"
        )
        #expect(payload.surfaceID == "blk-42")
        #expect(payload.format == "openui")
        #expect(payload.ownerPluginID == "helms.assistant")

        let bar = GenerativeSurfaceChromeBar(payload: payload)
        #expect(bar.componentDescriptor.atomicLevel == .molecule)
        #expect(bar.componentDescriptor.id == "molecule.generative-surface-chrome.blk-42")

        let drawer = GenerativeSurfaceSourceDrawer(
            surfaceID: payload.surfaceID,
            format: payload.format,
            source: payload.source
        )
        #expect(drawer.componentDescriptor.atomicLevel == .molecule)
        #expect(drawer.componentDescriptor.id == "molecule.generative-surface-source.blk-42")
    }

    @Test("Callbacks dispatch Pop out, Pin, Refresh, and Inspect Source cleanly")
    func callbacksDispatchCorrectly() {
        @MainActor final class CallbackState {
            var poppedIDs: [String] = []
            var pinnedIDs: Set<String> = []
            var refreshedIDs: [String] = []
            var inspectedIDs: [String] = []
            var devMode = false
        }
        let state = CallbackState()

        let callbacks = GenerativeSurfacePromotionCallbacks(
            isPinned: { state.pinnedIDs.contains($0) },
            isPoppedOut: { state.poppedIDs.contains($0) },
            isDeveloperModeEnabled: { state.devMode },
            onPopOut: { state.poppedIDs.append($0.surfaceID) },
            onTogglePin: { payload in
                if state.pinnedIDs.contains(payload.surfaceID) {
                    state.pinnedIDs.remove(payload.surfaceID)
                } else {
                    state.pinnedIDs.insert(payload.surfaceID)
                }
            },
            onRefresh: { state.refreshedIDs.append($0.surfaceID) },
            onInspectSource: { state.inspectedIDs.append($0.surfaceID) }
        )

        let payload = GenerativeSurfacePayload(
            blockID: "blk-7",
            title: "Release Gate",
            format: "openui",
            source: "root = Badge(\"Pass\", \"success\")"
        )

        #expect(!callbacks.isPinned(payload.surfaceID))
        #expect(!callbacks.isPoppedOut(payload.surfaceID))
        #expect(!callbacks.isDeveloperModeEnabled())

        callbacks.onPopOut(payload)
        callbacks.onTogglePin(payload)
        callbacks.onRefresh?(payload)
        state.devMode = true
        callbacks.onInspectSource?(payload)

        #expect(callbacks.isPoppedOut("blk-7"))
        #expect(callbacks.isPinned("blk-7"))
        #expect(callbacks.isDeveloperModeEnabled())
        #expect(state.refreshedIDs == ["blk-7"])
        #expect(state.inspectedIDs == ["blk-7"])

        callbacks.onTogglePin(payload)
        #expect(!callbacks.isPinned("blk-7"))
    }

    @Test(arguments: ThemeTokens.all.map(\.id))
    func chromeBarAndSourceDrawerRenderCleanlyAcrossAllFourThemes(themeID: String) throws {
        _ = NSApplication.shared
        let theme = try #require(ThemeTokens.all.first { $0.id == themeID })
        let payload = GenerativeSurfacePayload(
            blockID: "theme-test",
            title: "Pipeline Telemetry",
            format: "openui",
            source: "root = KpiGrid([MetricCard(\"Checks\", \"24/24\", \"ok\")])"
        )
        let actions = GenerativeSurfacePromotionCallbacks(
            isPinned: { _ in true },
            isPoppedOut: { _ in false },
            isDeveloperModeEnabled: { true }
        )

        let combined = VStack(spacing: 0) {
            GenerativeSurfaceChromeBar(
                payload: payload,
                actions: actions,
                showsSourceInspector: true
            )
            GenerativeSurfaceSourceDrawer(
                surfaceID: payload.surfaceID,
                format: payload.format,
                source: payload.source,
                copyToClipboard: { _ in }
            )
        }
        .environment(\.workshopTheme, theme)
        .environment(\.colorScheme, theme.scheme == .dark ? .dark : .light)
        .frame(width: 480, height: 180)

        let host = NSHostingView(rootView: combined)
        host.frame = NSRect(x: 0, y: 0, width: 480, height: 180)
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        #expect(bitmap.pixelsWide >= 480 && bitmap.pixelsHigh >= 180, "Chrome bar failed to render in \(themeID)")
    }
}
