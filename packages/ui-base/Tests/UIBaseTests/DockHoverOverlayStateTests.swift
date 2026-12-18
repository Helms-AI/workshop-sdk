import Testing
import UIBase

struct DockHoverOverlayStateTests {
    @Test func unpinnedOverlayRemainsHiddenUntilTabOrPanelHovered() {
        var state = DockHoverOverlayState()
        #expect(!state.isOverlayVisible)

        state.setTabHovered(true)
        #expect(state.isOverlayVisible)

        // Pointer moves from tab onto the floating dock panel
        state.setPanelHovered(true)
        state.setTabHovered(false)
        #expect(state.isOverlayVisible)

        // Pointer leaves the floating dock panel -> collapses
        state.setPanelHovered(false)
        #expect(!state.isOverlayVisible)
    }

    @Test func resizeDragKeepsOverlayOpenEvenIfPointerLeavesPanel() {
        var state = DockHoverOverlayState()
        state.setPanelHovered(true)
        state.setDraggingResize(true)
        state.setPanelHovered(false)
        #expect(state.isOverlayVisible)

        state.setDraggingResize(false)
        #expect(!state.isOverlayVisible)
    }

    @Test func resetClearsAllTransientHoverFlags() {
        var state = DockHoverOverlayState(isTabHovered: true, isPanelHovered: true, isDraggingResize: true)
        #expect(state.isOverlayVisible)
        state.reset()
        #expect(!state.isOverlayVisible)
    }
}
