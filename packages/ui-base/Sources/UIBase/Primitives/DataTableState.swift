import Foundation

/// Sort order for a data table column.
public enum TableSortDirection: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case ascending
    case descending

    /// Returns the opposite sort direction.
    public var toggled: TableSortDirection {
        switch self {
        case .ascending: .descending
        case .descending: .ascending
        }
    }
}

/// Active sort column and direction for a data table.
public struct TableSortState: Codable, Sendable, Equatable, Hashable {
    public var columnID: String
    public var direction: TableSortDirection

    public init(columnID: String, direction: TableSortDirection = .ascending) {
        self.columnID = columnID
        self.direction = direction
    }

    /// Reverses direction when tapping the active column, or switches to a new column ascending.
    public mutating func toggle(columnID: String) {
        if self.columnID == columnID {
            direction = direction.toggled
        } else {
            self.columnID = columnID
            direction = .ascending
        }
    }
}

/// Structural column specification for a responsive data table.
public struct TableColumnSpec: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let title: String
    public let minWidth: Double
    public let priority: Int
    public let isSortable: Bool

    public init(
        id: String,
        title: String,
        minWidth: Double,
        priority: Int = 0,
        isSortable: Bool = false
    ) {
        self.id = id
        self.title = title
        self.minWidth = max(0, minWidth)
        self.priority = priority
        self.isSortable = isSortable
    }
}
