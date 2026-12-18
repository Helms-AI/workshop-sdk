import SwiftUI
import Testing
import WorkshopUI

@MainActor
@Suite("Dock initializer compatibility")
struct DockInitializerCompatibilityTests {
    private typealias Fixed = DockableWorkspaceHost<Text, Text, Text, Text, EmptyView>
    private typealias Floating = DockableWorkspaceHost<Text, Text, Text, Text, Text>

    // A direct call can use defaults on a longer initializer. A reference must match every label.
    @Test func originalInitializerPreservesPinnedRecovery() {
        let build = Fixed.init(
            leadingWidth:trailingWidth:bottomHeight:minCenterWidth:leadingPinned:trailingPinned:bottomPinned:
            leadingTabTitle:trailingTabTitle:bottomTabTitle:preferTrailing:onRevealSide:
            onResizeLeading:onResizeTrailing:onResizeBottom:main:leading:trailing:bottom:
        )
        let host = build(
            300, 320, 190, 500, true, true, true, "Navigator", "Inspector", "Console", true,
            { _ in }, { _ in }, { _ in }, nil,
            { Text("Editor") }, { Text("Files") }, { Text("Details") }, { Text("Logs") }
        )
        let compact = host.resolvedZoneSizes(
            availableWidth: 880, availableHeight: 600, dividerWidth: 6, recoveryWidth: 30
        )
        #expect(compact.leadingWidth == 0)
        #expect(compact.trailingWidth == 320)
        #expect(compact.recoveryEdge == .leading)
        #expect(compact.centerWidth == 524)
        #expect(compact.bottomHeight == 190)
        let wide = host.resolvedZoneSizes(availableWidth: 1200, availableHeight: 600, dividerWidth: 6)
        #expect(wide.leadingWidth == 300)
        #expect(wide.centerWidth == 568)
        #expect(wide.recoveryEdge == nil)
    }

    @Test func originalFloatingInitializerPreservesUnpinnedDimensionsAndBuildsContentOnce() {
        let build = Floating.init(
            leadingWidth:trailingWidth:bottomHeight:minCenterWidth:leadingPinned:trailingPinned:bottomPinned:
            leadingTabTitle:trailingTabTitle:bottomTabTitle:preferTrailing:onRevealSide:
            onResizeLeading:onResizeTrailing:onResizeBottom:main:leading:trailing:bottom:floating:
        )
        var built: [String] = []
        func pane(_ title: String) -> Text {
            built.append(title)
            return Text(title)
        }
        let host = build(
            240, 280, 160, 510, false, true, false, "Files", "Details", "Logs", false,
            nil, nil, nil, { _ in },
            { pane("Editor") }, { pane("Navigator") }, { pane("Inspector") }, { pane("Console") }, { pane("Palette") }
        )
        #expect(built == ["Editor", "Navigator", "Inspector", "Console", "Palette"])
        #expect(host.minCenterWidth == 510)
        let layout = host.resolvedZoneSizes(availableWidth: 980, availableHeight: 600, recoveryWidth: 28)
        #expect(layout.leadingOverlayWidth == 240)
        #expect(layout.trailingWidth == 280)
        #expect(layout.bottomOverlayHeight == 160)
        #expect(layout.centerWidth == 672)
    }

    @Test func defaultedBuildersAndIndividualTabArgumentsRemainUnambiguous() {
        let fixed = DockableWorkspaceHost {
            Text("Editor")
        } leading: {
            Text("Files")
        } trailing: {
            Text("Details")
        } bottom: {
            Text("Logs")
        }
        let floating = Floating(
            main: { Text("Editor") }, leading: { Text("Files") }, trailing: { Text("Details") },
            bottom: { Text("Logs") }, floating: { Text("Palette") }
        )
        #expect(fixed.minCenterWidth == 480)
        #expect(floating.minCenterWidth == fixed.minCenterWidth)
        let tabbed = Fixed(
            trailingWidth: 320, trailingPinned: false,
            trailingEdgeTabs: [.init(id: "inspector", title: "Inspector")],
            main: { Text("Editor") }, leading: { Text("Files") },
            trailing: { Text("Details") }, bottom: { Text("Logs") }
        )
        let selected = Floating(
            bottomHeight: 180, bottomPinned: false, onSelectBottomTab: { _ in },
            main: { Text("Editor") }, leading: { Text("Files") }, trailing: { Text("Details") },
            bottom: { Text("Logs") }, floating: { Text("Palette") }
        )
        #expect(tabbed.resolvedZoneSizes(availableWidth: 920, availableHeight: 610).showsTrailingUnpinnedTab)
        #expect(selected.resolvedZoneSizes(availableWidth: 920, availableHeight: 610).showsBottomUnpinnedTab)
    }
}
