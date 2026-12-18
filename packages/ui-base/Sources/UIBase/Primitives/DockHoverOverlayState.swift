import Foundation

/// Layout posture of a dock edge inside a workspace host.
public enum DockEdgeMode: String, Codable, Equatable, Hashable, Sendable {
    /// Claims layout flow alongside or beneath the center stage and never collapses on mouse-out.
    case pinned
    /// Renders a slim edge tab and floats over the center surface on hover without pushing content.
    case unpinned
}

/// Pure, headless hover-reveal state machine for an unpinned dock edge.
/// Keeps an unpinned overlay visible while the pointer is on the edge tab, on the floating dock
/// surface itself, or actively dragging the dock's resize handle.
public struct DockHoverOverlayState: Equatable, Sendable {
    public private(set) var isTabHovered: Bool
    public private(set) var isPanelHovered: Bool
    public private(set) var isDraggingResize: Bool

    public init(
        isTabHovered: Bool = false,
        isPanelHovered: Bool = false,
        isDraggingResize: Bool = false
    ) {
        self.isTabHovered = isTabHovered
        self.isPanelHovered = isPanelHovered
        self.isDraggingResize = isDraggingResize
    }

    /// Whether the floating dock overlay should currently be shown over the canvas.
    public var isOverlayVisible: Bool {
        isTabHovered || isPanelHovered || isDraggingResize
    }

    public mutating func setTabHovered(_ hovering: Bool) {
        isTabHovered = hovering
    }

    public mutating func setPanelHovered(_ hovering: Bool) {
        isPanelHovered = hovering
    }

    public mutating func setDraggingResize(_ dragging: Bool) {
        isDraggingResize = dragging
    }

    public mutating func reset() {
        isTabHovered = false
        isPanelHovered = false
        isDraggingResize = false
    }
}
