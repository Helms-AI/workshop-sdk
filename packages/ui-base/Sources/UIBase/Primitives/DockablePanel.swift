import Foundation

/// Edge or floating presentation slot where a dockable panel can reside.
public enum DockLocation: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case leading
    case trailing
    case bottom
    case floating

    public var id: String { rawValue }

    /// Full human-readable action title for menus and accessibility labels.
    public var displayName: String {
        switch self {
        case .leading: "Dock Left"
        case .trailing: "Dock Right"
        case .bottom: "Dock Bottom"
        case .floating: "Float"
        }
    }

    /// Compact label for segmented controls and compact toolbars.
    public var shortLabel: String {
        switch self {
        case .leading: "Left"
        case .trailing: "Right"
        case .bottom: "Bottom"
        case .floating: "Float"
        }
    }

    /// SF Symbol name representing this dock placement.
    public var symbolName: String {
        switch self {
        case .leading: "sidebar.left"
        case .trailing: "sidebar.right"
        case .bottom: "dock.rectangle"
        case .floating: "macwindow.on.rectangle"
        }
    }
}

/// Static constraints governing where a dockable panel may dock and how wide or tall it may resize.
public struct DockablePanelPolicy: Codable, Sendable, Equatable, Hashable {
    public static let standardMinimumSize: Double = 220
    public static let standardMaximumSize: Double = 640
    public static let standardDefaultSize: Double = 340

    public let panelID: String
    public let title: String
    public let allowedLocations: Set<DockLocation>
    public let defaultLocation: DockLocation
    public let minimumSize: Double
    public let maximumSize: Double
    public let defaultSize: Double

    public init(
        panelID: String,
        title: String,
        allowedLocations: Set<DockLocation> = Set(DockLocation.allCases),
        defaultLocation: DockLocation = .trailing,
        minimumSize: Double = Self.standardMinimumSize,
        maximumSize: Double = Self.standardMaximumSize,
        defaultSize: Double = Self.standardDefaultSize
    ) {
        let resolvedAllowed = allowedLocations.isEmpty ? Set(DockLocation.allCases) : allowedLocations
        let ordered = DockLocation.allCases.filter { resolvedAllowed.contains($0) }
        let resolvedDefault = resolvedAllowed.contains(defaultLocation)
            ? defaultLocation
            : (ordered.first ?? .trailing)

        let safeMin = minimumSize.isFinite ? max(0, minimumSize) : Self.standardMinimumSize
        let safeMax = maximumSize.isFinite ? max(0, maximumSize) : Self.standardMaximumSize
        let low = min(safeMin, safeMax)
        let high = max(safeMin, safeMax)
        let clampedDefault = defaultSize.isFinite ? min(max(defaultSize, low), high) : low

        self.panelID = panelID
        self.title = title
        self.allowedLocations = resolvedAllowed
        self.defaultLocation = resolvedDefault
        self.minimumSize = low
        self.maximumSize = high
        self.defaultSize = clampedDefault
    }

    private enum CodingKeys: String, CodingKey {
        case panelID, title, allowedLocations, defaultLocation, minimumSize, maximumSize, defaultSize
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            panelID: try container.decode(String.self, forKey: .panelID),
            title: try container.decode(String.self, forKey: .title),
            allowedLocations: try container.decodeIfPresent(Set<DockLocation>.self, forKey: .allowedLocations)
                ?? Set(DockLocation.allCases),
            defaultLocation: try container.decodeIfPresent(DockLocation.self, forKey: .defaultLocation) ?? .trailing,
            minimumSize: try container.decodeIfPresent(Double.self, forKey: .minimumSize) ?? Self.standardMinimumSize,
            maximumSize: try container.decodeIfPresent(Double.self, forKey: .maximumSize) ?? Self.standardMaximumSize,
            defaultSize: try container.decodeIfPresent(Double.self, forKey: .defaultSize) ?? Self.standardDefaultSize
        )
    }

    /// Allowed dock locations in canonical `DockLocation.allCases` order.
    public var orderedAllowedLocations: [DockLocation] {
        DockLocation.allCases.filter { allowedLocations.contains($0) }
    }

    /// Returns `true` when `location` is permitted by this policy.
    public func allows(_ location: DockLocation) -> Bool {
        allowedLocations.contains(location)
    }

    /// Clamps `size` into `minimumSize...maximumSize`, falling back to `defaultSize` for non-finite values.
    public func clampSize(_ size: Double) -> Double {
        guard size.isFinite else { return defaultSize }
        return min(max(size, minimumSize), maximumSize)
    }
}

/// Persistent presentation state for one dockable panel.
public struct DockablePanelState: Codable, Sendable, Equatable, Hashable {
    public var location: DockLocation
    public var isExpanded: Bool
    public var isPinned: Bool
    public private(set) var size: Double

    public init(
        policy: DockablePanelPolicy,
        location: DockLocation? = nil,
        isExpanded: Bool = true,
        isPinned: Bool = true,
        size: Double? = nil
    ) {
        if let location, policy.allows(location) {
            self.location = location
        } else {
            self.location = policy.defaultLocation
        }
        self.isExpanded = isExpanded
        self.isPinned = isPinned
        self.size = policy.clampSize(size ?? policy.defaultSize)
    }

    /// Moves the panel to `next` when allowed by `policy`. Returns `false` and leaves state unchanged otherwise.
    @discardableResult
    public mutating func move(to next: DockLocation, policy: DockablePanelPolicy) -> Bool {
        guard policy.allows(next) else { return false }
        location = next
        return true
    }

    /// Updates the panel's primary dimension, clamped to `policy` bounds.
    public mutating func resize(to nextSize: Double, policy: DockablePanelPolicy) {
        size = policy.clampSize(nextSize)
    }

    /// Toggles whether the panel is expanded or collapsed.
    public mutating func toggleExpanded() {
        isExpanded.toggle()
    }

    /// Toggles whether the panel is pinned in layout flow.
    public mutating func togglePinned() {
        isPinned.toggle()
    }

    /// Encodes the panel state into a deterministic JSON string.
    public func encodeJSON() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(self),
              let string = String(data: data, encoding: .utf8)
        else {
            return "{}"
        }
        return string
    }

    /// Decodes a JSON string and re-validates both `location` and `size` against `policy`.
    public static func decodeJSON(_ raw: String, policy: DockablePanelPolicy) -> DockablePanelState {
        guard let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(DockablePanelState.self, from: data)
        else {
            return DockablePanelState(policy: policy)
        }
        return DockablePanelState(
            policy: policy,
            location: decoded.location,
            isExpanded: decoded.isExpanded,
            isPinned: decoded.isPinned,
            size: decoded.size
        )
    }
}
