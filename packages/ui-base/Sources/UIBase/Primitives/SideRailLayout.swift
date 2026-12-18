import Foundation

/// The side of the main zone a rail sits on.
public enum SideRailEdge: String, Codable, Sendable, CaseIterable, Equatable, Hashable {
    case leading
    case trailing

    /// The spoken name of the rail on this edge.
    public var accessibilityName: String {
        switch self {
        case .leading: "Left panel"
        case .trailing: "Right panel"
        }
    }
}

/// How a rail is drawn for its current state.
public enum SideRailPresentation: Sendable, Equatable {
    /// Collapsed: only the outer vertical tab strip shows.
    case hidden
    /// Pinned open: the rail takes its own column and the main zone shrinks.
    case docked(width: Double)
    /// Open but not pinned: the rail floats over the main zone and closes when the user works there.
    case overlay(width: Double)
}

/// Persistent state of one side rail: open or closed, pinned or floating, and its width.
///
/// The width always stays inside `minimumWidth...maximumWidth`, including after decoding.
public struct SideRailState: Codable, Sendable, Equatable, Hashable {
    public var isExpanded: Bool
    public var isPinned: Bool
    public private(set) var width: Double
    public let minimumWidth: Double
    public let maximumWidth: Double

    public static let defaultWidth: Double = 280
    public static let defaultMinimumWidth: Double = 180
    public static let defaultMaximumWidth: Double = 560
    /// How far one keyboard or accessibility step resizes a rail.
    public static let keyboardStep: Double = 16

    public init(
        isExpanded: Bool = true,
        isPinned: Bool = true,
        width: Double = Self.defaultWidth,
        minimumWidth: Double = Self.defaultMinimumWidth,
        maximumWidth: Double = Self.defaultMaximumWidth
    ) {
        let low = min(minimumWidth, maximumWidth)
        let high = max(minimumWidth, maximumWidth)
        self.isExpanded = isExpanded
        self.isPinned = isPinned
        self.minimumWidth = low
        self.maximumWidth = high
        self.width = Self.clamp(width, low, high)
    }

    private enum CodingKeys: String, CodingKey {
        case isExpanded, isPinned, width, minimumWidth, maximumWidth
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            isExpanded: try container.decode(Bool.self, forKey: .isExpanded),
            isPinned: try container.decode(Bool.self, forKey: .isPinned),
            width: try container.decode(Double.self, forKey: .width),
            minimumWidth: try container.decode(Double.self, forKey: .minimumWidth),
            maximumWidth: try container.decode(Double.self, forKey: .maximumWidth)
        )
    }

    public var presentation: SideRailPresentation {
        guard isExpanded else { return .hidden }
        return isPinned ? .docked(width: width) : .overlay(width: width)
    }

    /// Collapsed edge-tab strips only appear when the rail itself is collapsed, avoiding double rail chrome.
    public var showsOuterStrip: Bool { !isExpanded }

    /// Opens a closed rail or closes an open one.
    public mutating func toggle() {
        isExpanded.toggle()
    }

    /// Pins a floating rail or unpins a docked one. The rail stays open either way.
    public mutating func togglePin() {
        isPinned.toggle()
        isExpanded = true
    }

    /// Closes the rail if it is floating. A pinned rail stays open.
    public mutating func dismissTransient() {
        if !isPinned {
            isExpanded = false
        }
    }

    public mutating func resize(to newWidth: Double) {
        width = Self.clamp(newWidth, minimumWidth, maximumWidth)
    }

    public mutating func step(by delta: Double) {
        resize(to: width + delta)
    }

    /// The state after a drag from `startWidth`. Dragging toward the main zone widens the rail.
    public func resized(from startWidth: Double, translation: Double, edge: SideRailEdge) -> Self {
        var copy = self
        copy.resize(to: startWidth + (edge == .leading ? translation : -translation))
        return copy
    }

    private static func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
        guard value.isFinite else { return low }
        return min(max(value, low), high)
    }
}

/// Column widths of the docked rails after fitting them beside the main zone. A floating or hidden rail is 0.
public struct SideRailWidths: Sendable, Equatable {
    public let leading: Double
    public let trailing: Double

    public init(leading: Double, trailing: Double) {
        self.leading = leading
        self.trailing = trailing
    }
}

/// Persistent layout of a three-zone template: one rail on each side of a main zone.
/// Store it as JSON to restore the layout between launches.
public struct SideRailLayout: Codable, Sendable, Equatable, Hashable {
    public var leading: SideRailState
    public var trailing: SideRailState
    /// The narrowest the main zone may become before docked rails give up width.
    public var mainMinimumWidth: Double

    public static let defaultMainMinimumWidth: Double = 320

    public init(
        leading: SideRailState = SideRailState(),
        trailing: SideRailState = SideRailState(),
        mainMinimumWidth: Double = Self.defaultMainMinimumWidth
    ) {
        self.leading = leading
        self.trailing = trailing
        self.mainMinimumWidth = max(0, mainMinimumWidth)
    }

    public subscript(edge: SideRailEdge) -> SideRailState {
        get { edge == .leading ? leading : trailing }
        set {
            switch edge {
            case .leading: leading = newValue
            case .trailing: trailing = newValue
            }
        }
    }

    /// Closes every floating rail. Called when the user works in the main zone.
    public mutating func dismissTransient() {
        leading.dismissTransient()
        trailing.dismissTransient()
    }

    /// Fits docked rails into `available` points so the main zone keeps `mainMinimumWidth`.
    /// Rails shrink in proportion to their room above their own minimum and never go below it.
    public func fittedWidths(available: Double) -> SideRailWidths {
        let lead = Self.dockedWidth(leading)
        let trail = Self.dockedWidth(trailing)
        let overflow = lead + trail - max(0, available - mainMinimumWidth)
        guard overflow > 0 else { return SideRailWidths(leading: lead, trailing: trail) }

        let leadRoom = lead > 0 ? lead - leading.minimumWidth : 0
        let trailRoom = trail > 0 ? trail - trailing.minimumWidth : 0
        let room = leadRoom + trailRoom
        guard room > 0 else { return SideRailWidths(leading: lead, trailing: trail) }

        let share = min(1, overflow / room)
        return SideRailWidths(leading: lead - leadRoom * share, trailing: trail - trailRoom * share)
    }

    private static func dockedWidth(_ rail: SideRailState) -> Double {
        if case .docked(let width) = rail.presentation {
            return width
        }
        return 0
    }

    /// Encodes the layout as a compact JSON string for persistence.
    public func encodeJSON() -> String {
        guard let data = try? JSONEncoder().encode(self),
              let string = String(data: data, encoding: .utf8) else {
            return ""
        }
        return string
    }

    /// Decodes a persisted JSON layout string, falling back when empty or invalid.
    public static func decodeJSON(_ raw: String, fallback: SideRailLayout = SideRailLayout()) -> SideRailLayout {
        guard !raw.isEmpty,
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(SideRailLayout.self, from: data) else {
            return fallback
        }
        return decoded
    }
}
