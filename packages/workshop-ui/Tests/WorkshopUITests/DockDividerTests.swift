import AppKit
import SwiftUI
import Testing
import WorkshopTheme
@testable import WorkshopUI

@MainActor
struct DockDividerTests {
    @Test func bothResizeHandlesReserveSpaceBeforeDecidingWhichDocksFit() {
        let host = DockableWorkspaceHost(
            leadingWidth: 400, trailingWidth: 400,
            onResizeLeading: { _ in }, onResizeTrailing: { _ in },
            main: { EmptyView() }, leading: { EmptyView() },
            trailing: { EmptyView() }, bottom: { EmptyView() }
        )
        let exact = host.resolvedZoneSizes(availableWidth: 1280, availableHeight: 740)
        #expect(exact.showsLeading)
        #expect(!exact.showsTrailing)
        let wide = host.resolvedZoneSizes(availableWidth: 1300, availableHeight: 740)
        #expect(wide.showsTrailing)
        #expect(wide.centerWidth == 500 - 2 * ThemeTokens.helms.space.s1_5)
        let narrow = host.resolvedZoneSizes(availableWidth: 880, availableHeight: 740)
        #expect(!narrow.showsLeading && !narrow.showsTrailing)
    }

    @Test func mostRecentlyOpenedDockSurvivesWhenOnlyOneSideFits() {
        let host = DockableWorkspaceHost(
            leadingWidth: 460, trailingWidth: 500, preferTrailing: true,
            onResizeLeading: { _ in }, onResizeTrailing: { _ in },
            main: { EmptyView() }, leading: { EmptyView() },
            trailing: { EmptyView() }, bottom: { EmptyView() }
        )
        let narrow = host.resolvedZoneSizes(availableWidth: 1020, availableHeight: 700)
        #expect(narrow.trailingWidth == 500)
        #expect(narrow.leadingWidth == 0)
        #expect(narrow.centerWidth == 514)
        let wide = host.resolvedZoneSizes(availableWidth: 1480, availableHeight: 700)
        #expect(wide.leadingWidth == 460)
        #expect(wide.trailingWidth == 500)
    }

    @Test(arguments: [false, true])
    func hiddenSideCanBeRestoredWithoutTakingSpaceFromTheCenter(_ preferTrailing: Bool) {
        let host = DockableWorkspaceHost(
            leadingWidth: 720, trailingWidth: 640,
            preferTrailing: preferTrailing, onRevealSide: { _ in },
            onResizeLeading: { _ in }, onResizeTrailing: { _ in },
            main: { EmptyView() }, leading: { EmptyView() },
            trailing: { EmptyView() }, bottom: { EmptyView() }
        )
        let compact = host.resolvedZoneSizes(availableWidth: 1020, availableHeight: 680)
        let expectedWidth = 1020 - 480 - ThemeTokens.helms.space.s1_5 - ThemeTokens.helms.size.control
        #expect(compact.centerWidth == 480)
        #expect(compact.leadingWidth == (preferTrailing ? 0 : expectedWidth))
        #expect(compact.trailingWidth == (preferTrailing ? expectedWidth : 0))
        #expect(compact.recoveryEdge == (preferTrailing ? .leading : .trailing))
        let wide = host.resolvedZoneSizes(availableWidth: 1900, availableHeight: 680)
        #expect(wide.recoveryEdge == nil)
        #expect(wide.leadingWidth == 720)
        #expect(wide.trailingWidth == 640)
        #expect(wide.centerWidth == 528)
        let tooNarrow = host.resolvedZoneSizes(availableWidth: 880, availableHeight: 680)
        #expect(tooNarrow.recoveryEdge == nil)
        #expect(tooNarrow.centerWidth == 880)
    }

    @Test(arguments: ThemeTokens.all, [false, true])
    func recoveryTabOccupiesOnlyTheHiddenEdge(_ theme: ThemeTokens, preferTrailing: Bool) throws {
        let host = DockableWorkspaceHost(
            leadingWidth: 720, trailingWidth: 640,
            preferTrailing: preferTrailing, onRevealSide: { _ in },
            onResizeLeading: { _ in }, onResizeTrailing: { _ in },
            main: { theme.color(\.rose) }, leading: { theme.color(\.accent) },
            trailing: { theme.color(\.accent) }, bottom: { EmptyView() }
        )
        let renderer = ImageRenderer(content: host.frame(width: 1020, height: 680).environment(\.workshopTheme, theme))
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        let strip = try #require(bitmap.colorAt(x: preferTrailing ? 12 : 1008, y: 20))
        let dock = try #require(bitmap.colorAt(x: preferTrailing ? 1008 : 12, y: 20))
        // The middle of the main view, not of the window: a dense theme puts the divider there.
        let center = try #require(bitmap.colorAt(x: preferTrailing ? 270 : 750, y: 20))
        #expect(strip != dock)
        #expect(strip != center)
        #expect(center != dock)
        #expect(bitmap.colorAt(x: preferTrailing ? 32 : 987, y: 20) == center)
    }

    @Test func largeSavedDimensionFitsTemporarilyAndRestoresOnWidening() {
        let host = DockableWorkspaceHost(
            leadingWidth: 720, onRevealSide: { _ in }, onResizeLeading: { _ in },
            main: { EmptyView() }, leading: { EmptyView() },
            trailing: { EmptyView() }, bottom: { EmptyView() }
        )
        let compact = host.resolvedZoneSizes(availableWidth: 1020, availableHeight: 680)
        #expect(compact.recoveryEdge == nil)
        #expect(compact.leadingWidth == 534)
        #expect(compact.centerWidth == 480)
        let wide = host.resolvedZoneSizes(availableWidth: 1400, availableHeight: 680)
        #expect(wide.leadingWidth == 720)
    }
}
