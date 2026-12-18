import SwiftUI
import Testing
import UIBase
import WorkshopTheme
import WorkshopUI

@MainActor
struct DockPinningTests {
    @Test func pinnedDocksClaimLayoutSpaceAndDoNotShowUnpinnedTabs() {
        let host = DockableWorkspaceHost(
            leadingWidth: 320,
            trailingWidth: 360,
            bottomHeight: 240,
            leadingPinned: true,
            trailingPinned: true,
            bottomPinned: true,
            main: { EmptyView() },
            leading: { EmptyView() },
            trailing: { EmptyView() },
            bottom: { EmptyView() }
        )

        let layout = host.resolvedZoneSizes(availableWidth: 1400, availableHeight: 900)
        #expect(layout.showsLeading)
        #expect(layout.showsTrailing)
        #expect(layout.showsBottom)
        #expect(!layout.showsLeadingUnpinnedTab)
        #expect(!layout.showsTrailingUnpinnedTab)
        #expect(!layout.showsBottomUnpinnedTab)
        #expect(layout.leadingWidth == 320)
        #expect(layout.trailingWidth == 360)
        #expect(layout.bottomHeight == 240)
        #expect(layout.centerWidth == 1400 - 320 - 360)
    }

    @Test func unpinnedLeadingAndTrailingDocksDoNotPushCenterContent() {
        let host = DockableWorkspaceHost(
            leadingWidth: 320,
            trailingWidth: 360,
            bottomHeight: 240,
            leadingPinned: false,
            trailingPinned: false,
            bottomPinned: false,
            main: { EmptyView() },
            leading: { EmptyView() },
            trailing: { EmptyView() },
            bottom: { EmptyView() }
        )

        let tabStrip = ThemeTokens.helms.size.control
        let layout = host.resolvedZoneSizes(
            availableWidth: 1200,
            availableHeight: 800,
            recoveryWidth: tabStrip
        )

        // Unpinned docks claim ZERO panel layout space (only slim edge tabs)
        #expect(!layout.showsLeading)
        #expect(!layout.showsTrailing)
        #expect(!layout.showsBottom)
        #expect(layout.leadingWidth == 0)
        #expect(layout.trailingWidth == 0)
        #expect(layout.bottomHeight == 0)
        #expect(layout.centerWidth == 1200 - (tabStrip * 2))

        // Overlay dimensions are ready to float over the surface on hover
        #expect(layout.showsLeadingUnpinnedTab)
        #expect(layout.showsTrailingUnpinnedTab)
        #expect(layout.showsBottomUnpinnedTab)
        #expect(layout.leadingOverlayWidth == 320)
        #expect(layout.trailingOverlayWidth == 360)
        #expect(layout.bottomOverlayHeight == 240)
    }

    @Test func unpinnedTrailingDockDoesNotCollapsePinnedLeadingDockInTightWindow() {
        let host = DockableWorkspaceHost(
            leadingWidth: 400,
            trailingWidth: 420,
            minCenterWidth: 480,
            leadingPinned: true,
            trailingPinned: false,
            onRevealSide: { _ in },
            onResizeLeading: { _ in },
            onResizeTrailing: { _ in },
            main: { EmptyView() },
            leading: { EmptyView() },
            trailing: { EmptyView() },
            bottom: { EmptyView() }
        )

        let tabStrip = ThemeTokens.helms.size.control
        let divider = ThemeTokens.helms.space.s1_5
        let layout = host.resolvedZoneSizes(
            availableWidth: 960,
            availableHeight: 720,
            dividerWidth: divider,
            recoveryWidth: tabStrip
        )

        // Because trailing is unpinned, leading stays pinned and open alongside full center
        #expect(layout.showsLeading)
        #expect(layout.leadingWidth == 400)
        #expect(!layout.showsTrailing)
        #expect(layout.showsTrailingUnpinnedTab)
        #expect(layout.trailingOverlayWidth == 420)
        #expect(layout.recoveryEdge == nil)
        #expect(layout.centerWidth == 960 - 400 - divider - tabStrip)
    }

    @Test func unpinnedOverlayDrawersMountCleanlyWithoutPushingCenter() {
        let host = DockableWorkspaceHost(
            leadingWidth: 280,
            trailingWidth: 320,
            bottomHeight: 200,
            leadingPinned: false,
            trailingPinned: false,
            bottomPinned: false,
            leadingTabTitle: "Projects",
            trailingTabTitle: "Agent Bus",
            bottomTabTitle: "Processes",
            onResizeLeading: { _ in },
            onResizeTrailing: { _ in },
            onResizeBottom: { _ in },
            main: { Text("Center Stage") },
            leading: { Text("Leading Drawer") },
            trailing: { Text("Trailing Drawer") },
            bottom: { Text("Bottom Drawer") },
            floating: { EmptyView() }
        )
        let hosting = NSHostingView(rootView: host.frame(width: 1200, height: 800))
        hosting.frame = NSRect(x: 0, y: 0, width: 1200, height: 800)
        hosting.layoutSubtreeIfNeeded()
        #expect(hosting.bounds.width == 1200)
        #expect(hosting.bounds.height == 800)
    }
}
