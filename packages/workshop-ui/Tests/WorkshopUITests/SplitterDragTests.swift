import AppKit
import SwiftUI
import Testing
import UIBase
@testable import WorkshopUI

/// Drags splitters with real mouse events, next to native views, as in the app.
@Suite(.serialized)
@MainActor
struct SplitterDragTests {
    @Observable final class Sizes {
        var rails = SideRailLayout(
            leading: SideRailState(width: 300, minimumWidth: 200, maximumWidth: 5_000),
            trailing: SideRailState(isExpanded: false), mainMinimumWidth: 300)
        var dock = 420.0
        var history: [Double] = []
    }

    /// A native view takes the mouse for itself, like a terminal.
    private struct NativePane: NSViewRepresentable {
        final class Pane: NSView {
            override func mouseDown(with event: NSEvent) {}
            override func mouseDragged(with event: NSEvent) {}
        }
        func makeNSView(context: Context) -> Pane { Pane() }
        func updateNSView(_ view: Pane, context: Context) {}
    }

    private struct Rails: View {
        @Bindable var sizes: Sizes
        var body: some View {
            SideRailShell(layout: $sizes.rails, leadingTitle: "Rooms", trailingTitle: "Details") {
                NativePane()
            } main: { NativePane() } trailing: { NativePane() }
                .onChange(of: sizes.rails.leading.width) { sizes.history.append($1) }
        }
    }

    private struct Docks: View {
        @Bindable var sizes: Sizes
        var body: some View {
            DockableWorkspaceHost(
                leadingWidth: sizes.dock, trailingWidth: 420, onRevealSide: { _ in },
                onResizeLeading: { sizes.dock = $0 }, onResizeTrailing: { _ in },
                main: { NativePane() }, leading: { NativePane() }, trailing: { NativePane() }, bottom: { EmptyView() })
        }
    }

    /// Runs without a pause for other tests. The app has one mouse, so a click from another suite would end the drag, and the other way round.
    private func drag(_ view: some View, width: CGFloat = 1_400, from start: CGFloat, through stops: [CGFloat]) throws {
        _ = NSApplication.shared
        let bounds = NSRect(x: 0, y: 0, width: width, height: 640)
        let window = NSWindow(contentRect: bounds.offsetBy(dx: -4_000, dy: -4_000), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let root = NSHostingView(rootView: view.transaction { $0.disablesAnimations = true })
        root.frame = bounds
        window.contentView = root
        window.orderBack(nil)
        root.layoutSubtreeIfNeeded()
        func send(_ type: NSEvent.EventType, _ x: CGFloat) throws {
            let event = try #require(NSEvent.mouseEvent(
                with: type, location: NSPoint(x: x, y: 320), modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
            NSApp.sendEvent(event)
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
            root.layoutSubtreeIfNeeded()
        }
        try send(.leftMouseDown, start)
        for stop in stops { try send(.leftMouseDragged, stop) }
        try send(.leftMouseUp, stops.last ?? start)
    }

    /// The handle is 8 points wide and starts at 300, so 311 is outside it.
    @Test(arguments: [304.0, 297, 311]) func aRailFollowsThePointerWithoutShaking(start: Double) throws {
        let sizes = Sizes()
        try drag(Rails(sizes: sizes), from: start, through: stride(from: start + 10, through: start + 200, by: 10).map { $0 })
        #expect(sizes.rails.leading.width == 500, "\(sizes.history)")
        #expect(sizes.history == sizes.history.sorted(), "It never jumps back: \(sizes.history)")
    }

    @Test func aRailWiderThanItsRoomMovesAtOnce() throws {
        let sizes = Sizes()
        sizes.rails.leading.resize(to: 3_000)
        sizes.rails.trailing = SideRailState(width: 200, minimumWidth: 200, maximumWidth: 200)
        // 1,400 less 300 for the main view and 200 for the other rail leaves 900 on screen.
        try drag(Rails(sizes: sizes), from: 904, through: [894, 804])
        #expect(sizes.rails.leading.width == 800, "\(sizes.history)")
    }

    @Test func aWideDockDoesNotPushTheOtherOneAway() throws {
        let sizes = Sizes()
        try drag(Docks(sizes: sizes), width: 1_500, from: 422, through: [600, 900, 1_300])
        let host = DockableWorkspaceHost(
            leadingWidth: sizes.dock, trailingWidth: 420, onRevealSide: { _ in }, onResizeLeading: { _ in }, onResizeTrailing: { _ in },
            main: { EmptyView() }, leading: { EmptyView() }, trailing: { EmptyView() }, bottom: { EmptyView() })
        let layout = host.resolvedZoneSizes(availableWidth: 1_500, availableHeight: 640)
        #expect(sizes.dock > 500)
        #expect(layout.showsLeading && layout.showsTrailing, "\(sizes.dock)")
    }
}
