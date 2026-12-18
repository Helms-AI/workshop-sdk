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

    @Test func dockEdgeTabItemPreservesIdentityAndSelection() {
        let tabs = [
            DockEdgeTabItem(id: "room", title: "Agent Bus", isSelected: true),
            DockEdgeTabItem(id: "inspector", title: "Inspector", isSelected: false),
        ]
        #expect(tabs.map(\.title) == ["Agent Bus", "Inspector"])
        #expect(tabs[0].isSelected == true)
        #expect(tabs[1].isSelected == false)

        let host = DockableWorkspaceHost(
            leadingWidth: 320,
            trailingWidth: 360,
            leadingPinned: false,
            trailingPinned: false,
            leadingEdgeTabs: [
                DockEdgeTabItem(id: "projects", title: "Projects", isSelected: true),
                DockEdgeTabItem(id: "assistant", title: "Assistant", isSelected: false),
            ],
            trailingEdgeTabs: tabs,
            onSelectLeadingTab: { _ in },
            onSelectTrailingTab: { _ in }
        ) {
            Text("Main")
        } leading: {
            Text("Leading")
        } trailing: {
            Text("Trailing")
        } bottom: {
            EmptyView()
        }
        let layout = host.resolvedZoneSizes(availableWidth: 1200, availableHeight: 800)
        #expect(layout.showsLeadingUnpinnedTab == true)
        #expect(layout.showsTrailingUnpinnedTab == true)
    }
}
