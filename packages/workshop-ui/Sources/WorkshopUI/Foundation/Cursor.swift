#if canImport(AppKit)
import AppKit
#endif
import SwiftUI

/// Semantic pointer cursors for interactive macOS controls, splitters, links, and text surfaces.
@available(macOS 14, *)
public enum WorkshopCursor: String, Sendable, Equatable, Hashable, CaseIterable {
    case arrow
    case pointingHand
    case resizeLeftRight
    case resizeUpDown
    case iBeam
    case openHand
    case closedHand

    #if canImport(AppKit)
    @MainActor
    public var nsCursor: NSCursor {
        switch self {
        case .arrow: .arrow
        case .pointingHand: .pointingHand
        case .resizeLeftRight: .resizeLeftRight
        case .resizeUpDown: .resizeUpDown
        case .iBeam: .iBeam
        case .openHand: .openHand
        case .closedHand: .closedHand
        }
    }
    #endif

    @available(macOS 15, *)
    public var pointerStyle: PointerStyle {
        switch self {
        case .arrow: .default
        case .pointingHand: .link
        case .resizeLeftRight: .columnResize
        case .resizeUpDown: .rowResize
        case .iBeam: .horizontalText
        case .openHand: .grabIdle
        case .closedHand: .grabActive
        }
    }
}

@available(macOS 14, *)
public extension View {
    /// Applies a native macOS pointer cursor without injecting `NSViewRepresentable` wrappers
    /// (preserving SwiftUI key-view loops, accessibility hit-testing, and layout frames).
    /// Respects `@Environment(\.isEnabled)` so disabled controls stay on the default arrow cursor.
    func workshopCursor(_ cursor: WorkshopCursor, active: Bool = true) -> some View {
        modifier(WorkshopCursorModifier(cursor: cursor, active: active))
    }
}

@available(macOS 14, *)
private struct WorkshopCursorModifier: ViewModifier {
    let cursor: WorkshopCursor
    let active: Bool
    @Environment(\.isEnabled) private var isEnabled
    @State private var token = UUID()

    func body(content: Content) -> some View {
        let shouldApply = active && isEnabled
        if #available(macOS 15, *) {
            content.pointerStyle(shouldApply ? cursor.pointerStyle : .default)
        } else {
            #if canImport(AppKit)
            content
                .onHover { hovering in
                    if hovering && shouldApply {
                        WorkshopCursorCoordinator.shared.enter(token: token, cursor: cursor)
                    } else {
                        WorkshopCursorCoordinator.shared.leave(token: token)
                    }
                }
                .onChange(of: shouldApply) { _, nowActive in
                    if !nowActive {
                        WorkshopCursorCoordinator.shared.leave(token: token)
                    }
                }
                .onDisappear {
                    WorkshopCursorCoordinator.shared.leave(token: token)
                }
            #else
            content
            #endif
        }
    }
}

#if canImport(AppKit)
/// Reference-counted fallback cursor stack for macOS 14 that prevents stuck cursors
/// across fast hover transitions and view unmounts.
@MainActor
private final class WorkshopCursorCoordinator {
    static let shared = WorkshopCursorCoordinator()
    private var activeStack: [(token: UUID, cursor: WorkshopCursor)] = []

    func enter(token: UUID, cursor: WorkshopCursor) {
        activeStack.removeAll { $0.token == token }
        activeStack.append((token, cursor))
        applyTop()
    }

    func leave(token: UUID) {
        let before = activeStack.count
        activeStack.removeAll { $0.token == token }
        if activeStack.count != before {
            applyTop()
        }
    }

    private func applyTop() {
        (activeStack.last?.cursor.nsCursor ?? .arrow).set()
    }
}
#endif
