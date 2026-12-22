import SwiftUI
import UIBase
import WorkshopTheme

/// Token-driven footer pagination control (`1-6 of 14 items   << < Page 1 / 3 > >>`).
///
/// Automatically hides when `totalPages <= 1` (unless `showWhenSinglePage` is `true`),
/// omits First/Last (`<<` / `>>`) controls when `totalPages <= 2`, and adapts seamlessly
/// via `ViewThatFits(in: .horizontal)` from full range + edge jumps down to mid-rail
/// (`1-6 of 14   < 1 / 3 >`) and compact narrow-rail (`1 / N` + `< >`) without ever
/// wrapping page numbers vertically.
@available(macOS 14, *)
public struct PaginationBar: InspectableComponent {
    public let currentPage: Int
    public let totalPages: Int
    public let totalItems: Int
    public let displayRange: ClosedRange<Int>?
    public let itemLabel: String
    public let showWhenSinglePage: Bool
    public let availableWidth: Double?
    private let onSelectPage: (Int) -> Void

    @Environment(\.workshopTheme) private var theme

    public init(
        currentPage: Int,
        totalPages: Int,
        totalItems: Int,
        displayRange: ClosedRange<Int>?,
        itemLabel: String = "items",
        showWhenSinglePage: Bool = false,
        availableWidth: Double? = nil,
        onSelectPage: @escaping (Int) -> Void
    ) {
        self.currentPage = max(0, min(currentPage, max(1, totalPages) - 1))
        self.totalPages = max(1, totalPages)
        self.totalItems = max(0, totalItems)
        self.displayRange = displayRange
        self.itemLabel = itemLabel
        self.showWhenSinglePage = showWhenSinglePage
        self.availableWidth = availableWidth
        self.onSelectPage = onSelectPage
    }

    public init<Item>(
        slice: PagedSlice<Item>,
        itemLabel: String = "items",
        showWhenSinglePage: Bool = false,
        availableWidth: Double? = nil,
        onSelectPage: @escaping (Int) -> Void
    ) {
        self.init(
            currentPage: slice.page,
            totalPages: slice.totalPages,
            totalItems: slice.totalItems,
            displayRange: slice.displayRange,
            itemLabel: itemLabel,
            showWhenSinglePage: showWhenSinglePage,
            availableWidth: availableWidth,
            onSelectPage: onSelectPage
        )
    }

    /// Whether the pagination bar renders at all.
    public var isVisible: Bool {
        totalPages > 1 || showWhenSinglePage
    }

    /// Whether First (`<<`) and Last (`>>`) jump controls are shown.
    public var showsEdgeJumpControls: Bool {
        totalPages > 2
    }

    /// Whether the bar uses its compact narrow-rail layout (`1 / N` + `< >`).
    public func isCompact(for width: Double?) -> Bool {
        guard let width, width > 0 else { return false }
        return width < PagedSlice<Never>.compactWidthThreshold
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.pagination-bar.\(TextInput.slug(itemLabel))",
            name: "PaginationBar",
            atomicLevel: .molecule,
            kind: .control,
            properties: [
                ComponentProperty(name: "page", value: "\(currentPage + 1)/\(totalPages)", group: "state"),
                ComponentProperty(name: "totalItems", value: "\(totalItems)", group: "content"),
            ]
        )
    }

    @ViewBuilder
    public var componentBody: some View {
        if isVisible {
            VStack(alignment: .leading, spacing: theme.space.s1_5) {
                Hairline()
                if isCompact(for: availableWidth) {
                    compactRow
                } else {
                    standardRow
                }
            }
            .accessibilityElement(children: .contain)
        }
    }

    private var compactRow: some View {
        HStack(spacing: theme.space.s1) {
            shortPageIndicator

            Spacer(minLength: theme.space.s1)

            if totalPages > 1 {
                HStack(spacing: theme.space.s1) {
                    previousButton
                    nextButton
                }
                .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    private var standardRow: some View {
        HStack(spacing: theme.space.s1_5) {
            ViewThatFits(in: .horizontal) {
                rangeLabel(rangeSummaryText)
                rangeLabel(shortRangeSummaryText)
                rangeLabel(minimalRangeSummaryText)
            }

            Spacer(minLength: theme.space.s1)

            if totalPages > 1 {
                ViewThatFits(in: .horizontal) {
                    navigationCluster(includeEdgeJumps: showsEdgeJumpControls, fullPageWord: true)
                    navigationCluster(includeEdgeJumps: showsEdgeJumpControls, fullPageWord: false)
                    navigationCluster(includeEdgeJumps: false, fullPageWord: false)
                }
                .layoutPriority(1)
            } else {
                singlePageIndicator
                    .layoutPriority(1)
            }
        }
    }

    private func rangeLabel(_ text: String) -> some View {
        Text(text)
            .font(theme.monospaced(\.caption))
            .foregroundStyle(theme.color(\.text300))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    private func navigationCluster(includeEdgeJumps: Bool, fullPageWord: Bool) -> some View {
        HStack(spacing: theme.space.s1) {
            if includeEdgeJumps {
                firstPageButton
            }

            previousButton

            if fullPageWord {
                fullPageIndicator
            } else {
                shortPageIndicator
            }

            nextButton

            if includeEdgeJumps {
                lastPageButton
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var fullPageIndicator: some View {
        Text("Page \(currentPage + 1) / \(totalPages)")
            .font(theme.monospaced(\.caption))
            .foregroundStyle(theme.color(\.text200))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, theme.space.s1_5)
            .accessibilityLabel("Page \(currentPage + 1) of \(totalPages)")
    }

    private var shortPageIndicator: some View {
        Text("\(currentPage + 1) / \(totalPages)")
            .font(theme.monospaced(\.caption))
            .foregroundStyle(theme.color(\.text200))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, theme.space.s1)
            .accessibilityLabel("Page \(currentPage + 1) of \(totalPages)")
    }

    private var singlePageIndicator: some View {
        Text("Page 1 / 1")
            .font(theme.monospaced(\.caption))
            .foregroundStyle(theme.color(\.text300))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    private var firstPageButton: some View {
        Button {
            onSelectPage(0)
        } label: {
            Image(systemName: "chevron.left.2")
        }
        .buttonStyle(.workshop(.quiet, size: .small))
        .disabled(currentPage <= 0)
        .accessibilityLabel("First page")
    }

    private var lastPageButton: some View {
        Button {
            onSelectPage(totalPages - 1)
        } label: {
            Image(systemName: "chevron.right.2")
        }
        .buttonStyle(.workshop(.quiet, size: .small))
        .disabled(currentPage + 1 >= totalPages)
        .accessibilityLabel("Last page")
    }

    private var previousButton: some View {
        Button {
            onSelectPage(max(0, currentPage - 1))
        } label: {
            Image(systemName: "chevron.left")
        }
        .buttonStyle(.workshop(.quiet, size: .small))
        .disabled(currentPage <= 0)
        .accessibilityLabel("Previous page")
    }

    private var nextButton: some View {
        Button {
            onSelectPage(min(totalPages - 1, currentPage + 1))
        } label: {
            Image(systemName: "chevron.right")
        }
        .buttonStyle(.workshop(.quiet, size: .small))
        .disabled(currentPage + 1 >= totalPages)
        .accessibilityLabel("Next page")
    }

    private var rangeSummaryText: String {
        guard let displayRange else {
            return "0 \(itemLabel)"
        }
        return "\(displayRange.lowerBound)-\(displayRange.upperBound) of \(totalItems) \(itemLabel)"
    }

    private var shortRangeSummaryText: String {
        guard let displayRange else {
            return "0"
        }
        return "\(displayRange.lowerBound)-\(displayRange.upperBound) of \(totalItems)"
    }

    private var minimalRangeSummaryText: String {
        guard let displayRange else {
            return "0"
        }
        return "\(displayRange.lowerBound)-\(displayRange.upperBound)"
    }
}

/// Responsive, viewport-fitted paged list/grid that never scrolls vertically.
@available(macOS 14, *)
public struct ResponsivePagedList<Item: Identifiable, RowContent: View, EmptyContent: View>: InspectableComponent {
    private let items: [Item]
    private let estimatedRowHeight: Double
    private let spacing: Double
    private let minimumColumnWidth: Double?
    private let maximumColumns: Int
    private let minimumRows: Int
    private let maximumRows: Int?
    private let itemLabel: String
    private let showBarWhenSinglePage: Bool
    private let externalPage: Binding<Int>?
    private let rowContent: (Item) -> RowContent
    private let emptyContent: () -> EmptyContent

    @State private var internalPage: Int = 0
    /// The height of each row shown so far. Pages are sized for the tallest one.
    @State private var rowHeights: [Item.ID: Double] = [:]
    @Environment(\.workshopTheme) private var theme

    private static var pageBarHeight: Double { 38 }

    /// - Parameter estimatedRowHeight: Sizes the page until the first rows are laid out. Real row heights replace it.
    public init(
        items: [Item],
        estimatedRowHeight: Double,
        spacing: Double = 8,
        minimumColumnWidth: Double? = nil,
        maximumColumns: Int = 2,
        minimumRows: Int = 1,
        maximumRows: Int? = nil,
        itemLabel: String = "items",
        showBarWhenSinglePage: Bool = false,
        page: Binding<Int>? = nil,
        @ViewBuilder rowContent: @escaping (Item) -> RowContent,
        @ViewBuilder emptyContent: @escaping () -> EmptyContent
    ) {
        self.items = items
        self.estimatedRowHeight = estimatedRowHeight
        self.spacing = spacing
        self.minimumColumnWidth = minimumColumnWidth
        self.maximumColumns = maximumColumns
        self.minimumRows = minimumRows
        self.maximumRows = maximumRows
        self.itemLabel = itemLabel
        self.showBarWhenSinglePage = showBarWhenSinglePage
        self.externalPage = page
        self.rowContent = rowContent
        self.emptyContent = emptyContent
    }

    private var activePage: Int {
        externalPage?.wrappedValue ?? internalPage
    }

    private func setPage(_ nextPage: Int) {
        if let externalPage {
            externalPage.wrappedValue = nextPage
        } else {
            internalPage = nextPage
        }
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.responsive-paged-list.\(TextInput.slug(itemLabel))",
            name: "ResponsivePagedList",
            atomicLevel: .molecule,
            kind: .surface,
            properties: [
                ComponentProperty(name: "items", value: "\(items.count)", group: "content"),
                ComponentProperty(name: "maximumColumns", value: "\(maximumColumns)", group: "layout"),
            ]
        )
    }

    public var componentBody: some View {
        GeometryReader { proxy in
            let width = Double(proxy.size.width)
            let height = Double(proxy.size.height)
            let columns = PagedSlice<Item>.responsiveColumnCount(
                availableWidth: width,
                minimumColumnWidth: minimumColumnWidth,
                spacing: spacing,
                maximumColumns: maximumColumns
            )
            let rowHeight = items.lazy.compactMap { rowHeights[$0.id] }.max() ?? estimatedRowHeight
            let rowsWithoutFooter = PagedSlice<Item>.fittedRowCount(
                availableHeight: height,
                rowHeight: rowHeight,
                spacing: spacing,
                footerHeight: 0,
                minimumRows: minimumRows,
                maximumRows: maximumRows
            )
            let needsBar = showBarWhenSinglePage || items.count > max(1, rowsWithoutFooter * columns)
            let rowsPerColumn = needsBar
                ? PagedSlice<Item>.fittedRowCount(
                    availableHeight: height,
                    rowHeight: rowHeight,
                    spacing: spacing,
                    footerHeight: Self.pageBarHeight + spacing,
                    minimumRows: minimumRows,
                    maximumRows: maximumRows
                )
                : rowsWithoutFooter
            let pageSize = max(1, rowsPerColumn * columns)
            let slice = PagedSlice(allItems: items, page: activePage, pageSize: pageSize)

            VStack(alignment: .leading, spacing: 0) {
                if slice.items.isEmpty {
                    emptyContent()
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else if columns == 1 {
                    VStack(alignment: .leading, spacing: spacing) {
                        ForEach(slice.items) { item in
                            measuredRow(item, on: slice.items)
                        }
                    }
                } else {
                    let gridColumns = Array(
                        repeating: GridItem(.flexible(minimum: 120), spacing: spacing, alignment: .top),
                        count: columns
                    )
                    LazyVGrid(columns: gridColumns, alignment: .leading, spacing: spacing) {
                        ForEach(slice.items) { item in
                            measuredRow(item, on: slice.items)
                        }
                    }
                }

                Spacer(minLength: 0)

                if showBarWhenSinglePage || slice.isPaginationVisible {
                    PaginationBar(
                        slice: slice,
                        itemLabel: itemLabel,
                        showWhenSinglePage: showBarWhenSinglePage,
                        availableWidth: width
                    ) { nextPage in
                        setPage(nextPage)
                    }
                    .padding(.top, spacing)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .onChange(of: slice.totalPages) { _, newTotal in
                if activePage >= newTotal {
                    setPage(max(0, newTotal - 1))
                }
            }
            .onChange(of: width) { keepHeights(of: slice.items) }
            .onChange(of: theme) { keepHeights(of: slice.items) }
            .onChange(of: items.count) { _, _ in
                let maxIndex = max(0, slice.totalPages - 1)
                if activePage > maxIndex {
                    setPage(maxIndex)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// A row at its own height, so a page that is too full cannot squeeze it and hide the overflow.
    private func measuredRow(_ item: Item, on visible: [Item]) -> some View {
        rowContent(item)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: Double.self) { proxy in
                proxy.size.height
            } action: { height in
                // A row that shrinks means the content changed, so rows that are off screen may have shrunk too.
                if let previous = rowHeights[item.id], height < previous {
                    keepHeights(of: visible)
                }
                rowHeights[item.id] = height
            }
    }

    /// Drops the heights of rows that are not on screen, because they no longer apply. Visible rows report again.
    private func keepHeights(of visible: [Item]) {
        let ids = Set(visible.map(\.id))
        rowHeights = rowHeights.filter { ids.contains($0.key) }
    }
}

@available(macOS 14, *)
extension ResponsivePagedList where EmptyContent == EmptyView {
    public init(
        items: [Item],
        estimatedRowHeight: Double,
        spacing: Double = 8,
        minimumColumnWidth: Double? = nil,
        maximumColumns: Int = 2,
        minimumRows: Int = 1,
        maximumRows: Int? = nil,
        itemLabel: String = "items",
        showBarWhenSinglePage: Bool = false,
        page: Binding<Int>? = nil,
        @ViewBuilder rowContent: @escaping (Item) -> RowContent
    ) {
        self.init(
            items: items,
            estimatedRowHeight: estimatedRowHeight,
            spacing: spacing,
            minimumColumnWidth: minimumColumnWidth,
            maximumColumns: maximumColumns,
            minimumRows: minimumRows,
            maximumRows: maximumRows,
            itemLabel: itemLabel,
            showBarWhenSinglePage: showBarWhenSinglePage,
            page: page,
            rowContent: rowContent,
            emptyContent: { EmptyView() }
        )
    }
}

#if DEBUG
@available(macOS 14, *)
private struct PaginationPreviewRow: Identifiable, Sendable {
    let id: Int
    let title: String
}

@available(macOS 14, *)
#Preview("PaginationBar & ResponsivePagedList") {
    let rows = (1...11).map { PaginationPreviewRow(id: $0, title: "Repository \($0)") }
    HStack(spacing: 16) {
        ForEach(ThemeTokens.all, id: \.name) { theme in
            ResponsivePagedList(
                items: rows,
                estimatedRowHeight: 34,
                itemLabel: "repositories"
            ) { row in
                Text(row.title)
                    .font(theme.font(\.ui))
                    .foregroundStyle(theme.color(\.text100))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, theme.space.s2)
                    .padding(.vertical, theme.space.s1_5)
                    .background(theme.color(\.bg100))
                    .clipShape(RoundedRectangle(cornerRadius: theme.radius.sm))
            }
            .padding(theme.space.s3)
            .frame(width: 240, height: 260)
            .background(theme.color(\.bg000))
            .environment(\.workshopTheme, theme)
        }
    }
    .padding(16)
}
#endif
