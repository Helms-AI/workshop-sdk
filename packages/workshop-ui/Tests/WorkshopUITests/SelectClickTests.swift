import AppKit
import SwiftUI
import Testing
import WorkshopTheme

@testable import WorkshopUI

/// A click anywhere inside a ``Select`` opens its menu, not only a click on the words or the arrow.
@Suite(.serialized)
@MainActor
struct SelectClickTests {
    private final class MenuRecorder {
        private(set) var openCount = 0

        func opened() {
            openCount += 1
        }
    }

    @Test(arguments: [14.0, 120.0, 200.0, 230.0])
    func aClickAnywhereInTheFieldOpensTheMenuEveryTime(x: Double) async throws {
        _ = NSApplication.shared
        let recorder = MenuRecorder()
        let field = Select(
            "Probe",
            selection: .constant("a"),
            options: [SelectOption("a", title: "Ab"), SelectOption("b", title: "Bc")]
        )
        let host = NSHostingView(
            rootView: field
                .frame(width: 240)
                .padding(20)
                .environment(\.selectMenuPresenter) { _, _, _ in recorder.opened() }
        )
        let window = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: 280, height: 80),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        for click in 1...3 {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try #require(
                    NSEvent.mouseEvent(
                        with: type,
                        location: NSPoint(x: 20 + x, y: 40),
                        modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber,
                        context: nil,
                        eventNumber: click,
                        clickCount: 1,
                        pressure: type == .leftMouseDown ? 1 : 0
                    ))
                window.sendEvent(event)
            }
            try await Task.sleep(for: .milliseconds(100))
            #expect(recorder.openCount == click, "click \(click) at \(x)")
        }
    }
}
