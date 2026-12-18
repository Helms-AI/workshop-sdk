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

    func body(content: Content) -> some View {
        let shouldApply = active && isEnabled
        if #available(macOS 15, *) {
            content.pointerStyle(shouldApply ? cursor.pointerStyle : .default)
        } else {
            content
        }
    }
}
