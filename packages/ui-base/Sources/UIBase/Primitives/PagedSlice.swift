import Foundation

/// Immutable slice of a collection prepared for non-scrolling viewport pagination.
public struct PagedSlice<Item> {
    /// Width threshold below which pagination controls should switch to a compact `1 / N` layout.
    public static var compactWidthThreshold: Double { 260 }

    public let items: [Item]
    public let page: Int
    public let pageSize: Int
    public let totalItems: Int
    public let totalPages: Int
    public let startIndex: Int
    public let endIndex: Int

    public var hasPrevious: Bool { page > 0 }
    public var hasNext: Bool { page + 1 < totalPages }

    /// Pagination chrome should only appear when there is more than one page.
    public var isPaginationVisible: Bool { totalPages > 1 }

    /// First/Last jump controls are only useful when there are more than two pages.
    public var showsEdgeJumpControls: Bool { totalPages > 2 }

    /// 1-based closed range of displayed item indices, or `nil` when `items` is empty.
    public var displayRange: ClosedRange<Int>? {
        guard !items.isEmpty else { return nil }
        return (startIndex + 1)...endIndex
    }

    public init(allItems: [Item], page: Int, pageSize: Int) {
        let safePageSize = max(1, pageSize)
        let total = allItems.count
        let pageCount = max(1, Int(ceil(Double(total) / Double(safePageSize))))
        let clampedPage = min(max(0, page), pageCount - 1)
        let start = min(clampedPage * safePageSize, total)
        let end = min(start + safePageSize, total)

        self.items = Array(allItems[start..<end])
        self.page = clampedPage
        self.pageSize = safePageSize
        self.totalItems = total
        self.totalPages = pageCount
        self.startIndex = start
        self.endIndex = end
    }

    /// Computes how many rows fit in `availableHeight` without vertical scrolling.
    public static func fittedRowCount(
        availableHeight: Double,
        rowHeight: Double,
        spacing: Double = 8,
        footerHeight: Double = 36,
        minimumRows: Int = 1,
        maximumRows: Int? = nil
    ) -> Int {
        let minRows = max(1, minimumRows)
        let usable = max(0, availableHeight - footerHeight)
        let safeRowHeight = max(1, rowHeight)
        let safeSpacing = max(0, spacing)
        let step = safeRowHeight + safeSpacing
        let raw = Int(floor((usable + safeSpacing) / step))
        let floored = max(minRows, raw)
        if let maximumRows {
            return min(floored, max(minRows, maximumRows))
        }
        return floored
    }

    /// Computes responsive column count for a container width and minimum column width.
    public static func responsiveColumnCount(
        availableWidth: Double,
        minimumColumnWidth: Double?,
        spacing: Double = 8,
        maximumColumns: Int = 3
    ) -> Int {
        guard let minimumColumnWidth, minimumColumnWidth > 0 else { return 1 }
        let safeSpacing = max(0, spacing)
        let step = minimumColumnWidth + safeSpacing
        let raw = Int(floor((max(0, availableWidth) + safeSpacing) / step))
        return min(max(1, raw), max(1, maximumColumns))
    }
}

extension PagedSlice: Sendable where Item: Sendable {}

extension PagedSlice: Equatable where Item: Equatable {}
