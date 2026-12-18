/// An eligible pane and the location requested by its owner.
public struct DockPlacement<ID: Hashable & Sendable>: Equatable, Sendable {
    public let id: ID
    public let location: DockLocation

    public init(_ id: ID, at location: DockLocation) {
        self.id = id
        self.location = location
    }
}

/// Persisted edge preferences never grant a pane permission to appear.
public struct DockPreferences<ID: Hashable & Codable & Sendable>: Codable, Equatable, Sendable {
    fileprivate var sizes: [DockLocation: Double] = [:]
    fileprivate var selected: [DockLocation: ID] = [:]

    public init() {}
}

/// Reconciles an ordered list of available panes with one group per location.
public struct DockWorkspace<ID: Hashable & Codable & Sendable>: Equatable, Sendable {
    public private(set) var preferences: DockPreferences<ID>
    private var groups: [DockLocation: DockGroup<ID>] = [:]

    public init(preferences: DockPreferences<ID> = .init()) {
        self.preferences = preferences
    }

    public func group(at location: DockLocation) -> DockGroup<ID> {
        groups[location] ?? DockGroup(items: [])
    }

    public mutating func reconcile(_ placements: [DockPlacement<ID>]) {
        var claimed = Set<ID>()
        let active = placements.filter { claimed.insert($0.id).inserted }
        for location in DockLocation.allCases {
            let items = active.filter { $0.location == location }.map(\.id)
            var group = groups[location] ?? DockGroup(items: items, selection: preferences.selected[location])
            group.reconcile(items)
            groups[location] = group
            if let selection = group.selection {
                preferences.selected[location] = selection
            }
        }
    }

    public mutating func select(_ id: ID, at location: DockLocation) {
        groups[location]?.select(id)
        preferences.selected[location] = groups[location]?.selection
    }

    public mutating func resize(_ edge: DockLocation, to size: Double) {
        guard edge != .floating, size.isFinite, size > 0 else { return }
        preferences.sizes[edge] = size
    }

    /// Reclaim an empty edge without forgetting its last explicit dimension.
    public func size(_ edge: DockLocation, default fallback: Double) -> Double? {
        guard edge != .floating, group(at: edge).selection != nil else { return nil }
        return preferences.sizes[edge] ?? fallback
    }
}
