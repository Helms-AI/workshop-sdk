import SwiftUI
#if canImport(AppKit)
import AppKit
#endif

#if canImport(AppKit)
/// Observes mouse-down events inside the same window outside this view's bounds without swallowing the event.
private struct OutsidePressRepresentable: NSViewRepresentable {
    let active: Bool
    let perform: @MainActor () -> Void

    @MainActor
    final class Monitor {
        // AppKit returns this opaque event monitor solely for NSEvent.removeMonitor.
        private var token: Any?
        var perform: @MainActor () -> Void = {}

        func update(on view: NSView, active: Bool, perform: @escaping @MainActor () -> Void) {
            self.perform = perform
            if active {
                install(on: view)
            } else {
                stop()
            }
        }

        private func install(on view: NSView) {
            guard token == nil else { return }
            token = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) {
                [weak self, weak view] event in
                guard let self, let view, let window = view.window, event.window === window else {
                    return event
                }
                let point = view.convert(event.locationInWindow, from: nil)
                if !view.bounds.contains(point) {
                    self.perform()
                }
                return event
            }
        }

        func stop() {
            if let token {
                NSEvent.removeMonitor(token)
            }
            token = nil
        }
    }

    func makeCoordinator() -> Monitor {
        Monitor()
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.update(on: view, active: active, perform: perform)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.update(on: nsView, active: active, perform: perform)
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Monitor) {
        coordinator.stop()
    }
}
#endif

public extension View {
    /// Invokes `perform` when the user clicks outside this view within the same window while `active` is `true`.
    @ViewBuilder
    func onOutsidePress(active: Bool, perform: @escaping @MainActor () -> Void) -> some View {
        #if canImport(AppKit)
        if active {
            background(OutsidePressRepresentable(active: active, perform: perform))
        } else {
            self
        }
        #else
        self
        #endif
    }
}
