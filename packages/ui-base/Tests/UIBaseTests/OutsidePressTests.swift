import AppKit
import SwiftUI
import Testing
import UIBase

@MainActor
struct OutsidePressTests {
    /// Both windows stay offscreen. Synthetic events go only through this test process.
    @Test func monitorTracksTheViewWindowAndStopsAfterRemoval() throws {
        let application = NSApplication.shared
        let bounds = NSRect(x: 0, y: 0, width: 300, height: 300)
        func window() -> NSWindow {
            let result = NSWindow(contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
            result.isReleasedWhenClosed = false
            return result
        }
        let original = window()
        let other = window()
        defer {
            original.close()
            other.close()
        }
        var dismissals = 0
        func target(active: Bool) -> some View {
            Color.blue.frame(width: 100, height: 100)
                .onOutsidePress(active: active) { dismissals += 1 }
                .frame(width: bounds.width, height: bounds.height)
        }
        let view = NSHostingView(rootView: target(active: true))
        view.frame = bounds
        original.contentView = view
        view.layoutSubtreeIfNeeded()
        func click(_ coordinate: CGFloat, in window: NSWindow) throws {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try #require(NSEvent.mouseEvent(
                    with: type, location: NSPoint(x: coordinate, y: coordinate),
                    modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: 1
                ))
                application.sendEvent(event)
            }
        }
        try click(150, in: original)
        try click(20, in: other)
        #expect(dismissals == 0)
        try click(20, in: original)
        #expect(dismissals == 1)
        view.rootView = target(active: false)
        view.layoutSubtreeIfNeeded()
        try click(20, in: original)
        #expect(dismissals == 1)
    }
}
