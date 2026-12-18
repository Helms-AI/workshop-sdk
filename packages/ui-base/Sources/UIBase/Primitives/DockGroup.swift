/// The ordered panes and active selection in one dock, independent of its geometry.
public struct DockGroup<ID: Hashable & Sendable>: Equatable, Sendable {
    /// Unique pane identifiers in display order.
    public private(set) var items: [ID]

    /// The active pane, or nil only when the dock is empty.
    public private(set) var selection: ID?

    /// A single pane is displayed directly without a tab strip.
    public var showsTabs: Bool { items.count > 1 }

    /// Restores the selected pane when available, otherwise selects the first pane.
    public init(items: [ID], selection: ID? = nil) {
        var seen = Set<ID>()
        self.items = items.filter { seen.insert($0).inserted }
        self.selection = selection.flatMap { seen.contains($0) ? $0 : nil } ?? self.items.first
    }

    /// Ignores stale actions for panes that have left the dock.
    public mutating func select(_ id: ID) {
        guard items.contains(id) else { return }
        selection = id
    }

    /// Focuses the last newly added pane. Reordering preserves the active pane.
    /// When the active pane leaves, prefer its next surviving neighbor, then its previous one.
    public mutating func reconcile(_ items: [ID]) {
        var next = Self(items: items, selection: selection)
        let previous = Set(self.items)
        if let added = next.items.last(where: { !previous.contains($0) }) {
            next.selection = added
        } else if let selection, next.selection != selection, let index = self.items.firstIndex(of: selection) {
            let remaining = Set(next.items)
            next.selection = self.items[(index + 1)...].first(where: remaining.contains)
                ?? self.items[..<index].last(where: remaining.contains)
        }
        self = next
    }
}
