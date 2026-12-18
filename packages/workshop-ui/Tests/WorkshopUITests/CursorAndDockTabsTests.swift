import AppKit
import SwiftUI
import Testing
import UIBase
import WorkshopTheme
import WorkshopUI

@MainActor
@Suite("WorkshopCursor & Multi-Tab Collapsed Dock Strips")
struct CursorAndDockTabsTests {
    @Test func allWorkshopCursorCasesMapToNativeCursors() {
        for cursor in WorkshopCursor.allCases {
            #if canImport(AppKit)
            _ = cursor.nsCursor
            #endif
            if #available(macOS 15, *) {
                _ = cursor.pointerStyle
            }
        }
        #expect(WorkshopCursor.allCases.count == 7)
    }

    @Test func unpinnedMultiTabEdgeStripsRenderAndSelectTabs() throws {
        _ = NSApplication.shared
        var selectedLeading: [String] = []
        var selectedTrailing: [String] = []
        var selectedBottom: [String] = []
        var resizedLeading: [Double] = []
        var resizedTrailing: [Double] = []
        var resizedBottom: [Double] = []

        let host = DockableWorkspaceHost(
            leadingWidth: 320,
            trailingWidth: 360,
            bottomHeight: 220,
            leadingPinned: false,
            trailingPinned: false,
            bottomPinned: false,
            leadingEdgeTabs: [
                DockEdgeTabItem(id: "projects", title: "Projects", isSelected: true),
                DockEdgeTabItem(id: "assistant", title: "Assistant", isSelected: false),
            ],
            trailingEdgeTabs: [
                DockEdgeTabItem(id: "room", title: "Agent Bus", isSelected: true),
                DockEdgeTabItem(id: "inspector", title: "Inspector", isSelected: false),
            ],
            bottomEdgeTabs: [
                DockEdgeTabItem(id: "terminal", title: "Terminal", isSelected: true),
                DockEdgeTabItem(id: "problems", title: "Problems", isSelected: false),
            ],
            onSelectLeadingTab: { selectedLeading.append($0) },
            onSelectTrailingTab: { selectedTrailing.append($0) },
            onSelectBottomTab: { selectedBottom.append($0) },
            onResizeLeading: { resizedLeading.append($0) },
            onResizeTrailing: { resizedTrailing.append($0) },
            onResizeBottom: { resizedBottom.append($0) }
        ) {
            Text("Main")
        } leading: {
            Text("Leading")
        } trailing: {
            Text("Trailing")
        } bottom: {
            Text("Bottom")
        }

        let layout = host.resolvedZoneSizes(availableWidth: 1200, availableHeight: 800)
        #expect(layout.showsLeadingUnpinnedTab == true)
        #expect(layout.showsTrailingUnpinnedTab == true)
        #expect(layout.showsBottomUnpinnedTab == true)

        // Verify backward-compatible 0.10.1 initializers remain callable and behave identically.
        let compatNoFloating = DockableWorkspaceHost(
            leadingWidth: 280,
            trailingWidth: 320,
            leadingPinned: false,
            trailingPinned: true
        ) { Text("Main") } leading: { Text("L") } trailing: { Text("R") } bottom: { EmptyView() }
        let compatLayout = compatNoFloating.resolvedZoneSizes(availableWidth: 1200, availableHeight: 800)
        #expect(compatLayout.showsLeadingUnpinnedTab == true)
        #expect(compatLayout.showsTrailing == true)

        let compatWithFloating = DockableWorkspaceHost(
            leadingWidth: 280,
            trailingWidth: 320,
            leadingPinned: true,
            trailingPinned: false
        ) { Text("Main") } leading: { Text("L") } trailing: { Text("R") } bottom: { EmptyView() } floating: { Text("F") }
        let compatFloatLayout = compatWithFloating.resolvedZoneSizes(availableWidth: 1200, availableHeight: 800)
        #expect(compatFloatLayout.showsLeading == true)
        #expect(compatFloatLayout.showsTrailingUnpinnedTab == true)

        let view = NSHostingView(
            rootView: host
                .environment(\.workshopTheme, .helms)
                .environment(\.accessibilityEnabled, true)
                .frame(width: 1200, height: 800)
        )
        view.frame = NSRect(x: 0, y: 0, width: 1200, height: 800)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        defer { window.close() }

        func findButton(labeled label: String, in element: AnyObject) -> AnyObject? {
            if element.accessibilityLabel?() == label || element.accessibilityTitle?() == label {
                return element
            }
            if let children = element.accessibilityChildren?() {
                for child in children {
                    if let found = findButton(labeled: label, in: child as AnyObject) {
                        return found
                    }
                }
            }
            return nil
        }

        let assistantTab = try #require(findButton(labeled: "Expand Assistant", in: view))
        #expect(assistantTab.accessibilityPerformPress?() == true)
        let inspectorTab = try #require(findButton(labeled: "Expand Inspector", in: view))
        #expect(inspectorTab.accessibilityPerformPress?() == true)
        let problemsTab = try #require(findButton(labeled: "Preview Problems", in: view))
        #expect(problemsTab.accessibilityPerformPress?() == true)

        #expect(selectedLeading == ["assistant"])
        #expect(selectedTrailing == ["inspector"])
        #expect(selectedBottom == ["problems"])

        // Pinned workspace exposes draggable/accessible resize dividers on all three edges.
        let pinnedHost = DockableWorkspaceHost(
            leadingWidth: 280,
            trailingWidth: 300,
            bottomHeight: 180,
            leadingPinned: true,
            trailingPinned: true,
            bottomPinned: true,
            onResizeLeading: { resizedLeading.append($0) },
            onResizeTrailing: { resizedTrailing.append($0) },
            onResizeBottom: { resizedBottom.append($0) }
        ) {
            Text("Main")
        } leading: {
            Text("Leading")
        } trailing: {
            Text("Trailing")
        } bottom: {
            Text("Bottom")
        }
        let pinnedView = NSHostingView(
            rootView: pinnedHost
                .environment(\.workshopTheme, .helms)
                .environment(\.accessibilityEnabled, true)
                .frame(width: 1400, height: 900)
        )
        pinnedView.frame = NSRect(x: 0, y: 0, width: 1400, height: 900)
        window.contentView = pinnedView
        pinnedView.layoutSubtreeIfNeeded()
        pinnedView.displayIfNeeded()

        let resizeLeft = try #require(findButton(labeled: "Resize left dock", in: pinnedView))
        #expect(resizeLeft.accessibilityPerformIncrement?() == true)
        #expect(resizeLeft.accessibilityPerformDecrement?() == true)
        let resizeRight = try #require(findButton(labeled: "Resize right dock", in: pinnedView))
        #expect(resizeRight.accessibilityPerformIncrement?() == true)
        #expect(resizeRight.accessibilityPerformDecrement?() == true)
        let resizeBottom = try #require(findButton(labeled: "Resize bottom dock", in: pinnedView))
        #expect(resizeBottom.accessibilityPerformIncrement?() == true)
        #expect(resizeBottom.accessibilityPerformDecrement?() == true)
        #expect(!resizedLeading.isEmpty)
        #expect(!resizedTrailing.isEmpty)
        #expect(!resizedBottom.isEmpty)

        // SideRailShell resize handle accessibility actions.
        var railLayout = SideRailLayout()
        railLayout.leading.isExpanded = true
        railLayout.trailing.isExpanded = true
        let railHost = NSHostingView(
            rootView: SideRailShell(
                layout: Binding(get: { railLayout }, set: { railLayout = $0 }),
                leadingTitle: "Projects",
                trailingTitle: "Inspector"
            ) {
                Text("L")
            } main: {
                Text("M")
            } trailing: {
                Text("T")
            }
            .environment(\.workshopTheme, .helms)
            .environment(\.accessibilityEnabled, true)
            .frame(width: 1400, height: 900)
        )
        railHost.frame = NSRect(x: 0, y: 0, width: 1400, height: 900)
        window.contentView = railHost
        railHost.layoutSubtreeIfNeeded()
        railHost.displayIfNeeded()
        let resizeProjects = try #require(findButton(labeled: "Resize Projects", in: railHost))
        #expect(resizeProjects.accessibilityPerformIncrement?() == true)
        #expect(resizeProjects.accessibilityPerformDecrement?() == true)
        let resizeInspector = try #require(findButton(labeled: "Resize Inspector", in: railHost))
        #expect(resizeInspector.accessibilityPerformIncrement?() == true)
        #expect(resizeInspector.accessibilityPerformDecrement?() == true)

        // ResizeDivider keyboard stepping (left/right arrows) and accessibility resize.
        var splitWidth = 320.0
        let dividerView = NSHostingView(
            rootView: ResizeDivider(width: splitWidth, defaultWidth: 320, accessibilityTitle: "Split width") {
                splitWidth = $0
            }
            .environment(\.workshopTheme, .helms)
            .environment(\.accessibilityEnabled, true)
            .frame(width: 24, height: 120)
        )
        dividerView.frame = NSRect(x: 0, y: 0, width: 24, height: 120)
        window.contentView = dividerView
        dividerView.layoutSubtreeIfNeeded()
        dividerView.displayIfNeeded()
        window.recalculateKeyViewLoop()
        if let keyView = dividerView.nextKeyView {
            _ = window.makeFirstResponder(keyView)
            for key in ["\u{F702}", "\u{F703}"] {
                if let event = NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, characters: key,
                    charactersIgnoringModifiers: key, isARepeat: false, keyCode: key == "\u{F702}" ? 123 : 124
                ) {
                    window.sendEvent(event)
                }
            }
        }
        if let splitA11y = findButton(labeled: "Split width", in: dividerView) {
            _ = splitA11y.accessibilityPerformIncrement?()
            _ = splitA11y.accessibilityPerformDecrement?()
        }

        // SideRailShell overlay expand/pin/collapse controls.
        var overlayLayout = SideRailLayout()
        overlayLayout.leading.isPinned = false
        overlayLayout.leading.isExpanded = true
        let overlayHost = NSHostingView(
            rootView: SideRailShell(
                layout: Binding(get: { overlayLayout }, set: { overlayLayout = $0 }),
                leadingTitle: "Projects",
                trailingTitle: "Inspector"
            ) {
                Text("L")
            } main: {
                Text("M")
            } trailing: {
                Text("T")
            }
            .environment(\.workshopTheme, .helms)
            .environment(\.accessibilityEnabled, true)
            .frame(width: 1000, height: 600)
        )
        overlayHost.frame = NSRect(x: 0, y: 0, width: 1000, height: 600)
        window.contentView = overlayHost
        overlayHost.layoutSubtreeIfNeeded()
        overlayHost.displayIfNeeded()
        if let pinBtn = findButton(labeled: "Pin Projects", in: overlayHost) {
            _ = pinBtn.accessibilityPerformPress?()
        }
        if let collapseBtn = findButton(labeled: "Collapse Projects", in: overlayHost) {
            _ = collapseBtn.accessibilityPerformPress?()
        }
        if let expandBtn = findButton(labeled: "Expand Projects", in: overlayHost) {
            _ = expandBtn.accessibilityPerformPress?()
        }

        // DockablePanelChrome convenience inits + pin/collapse controls.
        let inspectorPolicy = DockablePanelPolicy(panelID: "inspector", title: "Inspector", allowedLocations: [.leading, .trailing])
        var panelState = DockablePanelState(policy: inspectorPolicy, location: .trailing, isExpanded: true, isPinned: true)
        let chromeView = NSHostingView(
            rootView: VStack {
                DockablePanelChrome(
                    policy: inspectorPolicy,
                    state: Binding(get: { panelState }, set: { panelState = $0 })
                ) {
                    Text("Body")
                } footer: {
                    Text("Footer")
                }
                DockablePanelChrome(
                    policy: DockablePanelPolicy(panelID: "aux", title: "Aux", allowedLocations: [.trailing]),
                    state: Binding(get: { panelState }, set: { panelState = $0 })
                ) {
                    Text("Header")
                } content: {
                    Text("Body")
                }
            }
            .environment(\.workshopTheme, .helms)
            .environment(\.accessibilityEnabled, true)
            .frame(width: 600, height: 600)
        )
        chromeView.frame = NSRect(x: 0, y: 0, width: 600, height: 600)
        window.contentView = chromeView
        chromeView.layoutSubtreeIfNeeded()
        chromeView.displayIfNeeded()
        if let unpin = findButton(labeled: "Unpin Inspector", in: chromeView) {
            _ = unpin.accessibilityPerformPress?()
        }
        if let collapse = findButton(labeled: "Collapse Inspector", in: chromeView) {
            _ = collapse.accessibilityPerformPress?()
        }
    }
}
