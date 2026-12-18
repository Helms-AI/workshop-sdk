import AppKit
import SwiftUI
import Testing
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
            onResizeLeading: { _ in },
            onResizeTrailing: { _ in },
            onResizeBottom: { _ in }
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
    }
}
