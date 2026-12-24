import Foundation

// How a plugin describes the window around the work. The plugin sends a description and Workshop draws it.
// Turning the plugin off brings Workshop's own layout back.

/// A place in the window that the person can go to, for example the terminals or a plugin's main view.
public struct WorkbenchPlace: Codable, Hashable, Identifiable, Sendable {
    /// Stays the same between launches, so a layout can name a place that is turned off now.
    public let id: String
    public let title: String
    public let symbol: String
    /// Whether the person is here now.
    public let isCurrent: Bool
    /// Whether the person can go here now.
    public let isAvailable: Bool

    public init(id: String, title: String, symbol: String, isCurrent: Bool = false, isAvailable: Bool = true) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.isCurrent = isCurrent
        self.isAvailable = isAvailable
    }
}

/// How much the title bar shows.
public enum WorkbenchTitleBar: String, Codable, CaseIterable, Sendable {
    /// Every control that Workshop has.
    case full
    /// The places and the controls that are always needed. The rest move to a menu.
    case short
}

/// An edge of the window that can hold a docked panel.
public enum WorkbenchEdge: String, Codable, CaseIterable, Sendable {
    case leading
    case trailing
    case bottom
}

/// The layout that a plugin asks for.
public struct WorkbenchLayout: Codable, Equatable, Sendable {
    public let titleBar: WorkbenchTitleBar
    /// Place IDs in the order to show them. Places that are not listed follow in Workshop's order.
    public let placeOrder: [String]
    /// Place IDs to leave out of the header.
    public let hiddenPlaces: [String]
    /// The edge that holds the Assistant. `nil` leaves the Assistant where the person put it.
    public let assistant: WorkbenchEdge?

    public init(
        titleBar: WorkbenchTitleBar = .full,
        placeOrder: [String] = [],
        hiddenPlaces: [String] = [],
        assistant: WorkbenchEdge? = nil
    ) {
        self.titleBar = titleBar
        self.placeOrder = placeOrder
        self.hiddenPlaces = hiddenPlaces
        self.assistant = assistant
    }

    /// The places to show, in order. The current place always shows, so the person knows where they are.
    public func arranged(_ places: [WorkbenchPlace]) -> [WorkbenchPlace] {
        var rank: [String: Int] = [:]
        for (index, id) in placeOrder.enumerated() where rank[id] == nil { rank[id] = index }
        return places.enumerated()
            .filter { $0.element.isCurrent || !hiddenPlaces.contains($0.element.id) }
            .sorted { left, right in
                let first = rank[left.element.id] ?? placeOrder.count
                let second = rank[right.element.id] ?? placeOrder.count
                return first == second ? left.offset < right.offset : first < second
            }
            .map(\.element)
    }
}
