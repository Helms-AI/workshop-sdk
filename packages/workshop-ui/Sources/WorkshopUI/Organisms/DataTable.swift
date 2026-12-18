import SwiftUI
import UIBase
import WorkshopTheme

/// One column definition for `DataTable`, pairing a `TableColumnSpec` with alignment and a cell renderer.
@available(macOS 14, *)
public struct DataTableColumn<Row: Identifiable & Sendable>: Identifiable {
    public let spec: TableColumnSpec
    public let alignment: HorizontalAlignment
    public let cell: @MainActor (Row) -> AnyView

    public var id: String { spec.id }

    public init(
        spec: TableColumnSpec,
        alignment: HorizontalAlignment = .leading,
        cell: @escaping @MainActor (Row) -> AnyView
    ) {
        self.spec = spec
        self.alignment = alignment
        self.cell = cell
    }

    public init<Cell: View>(
        spec: TableColumnSpec,
        alignment: HorizontalAlignment = .leading,
        @ViewBuilder cell: @escaping @MainActor (Row) -> Cell
    ) {
        self.init(spec: spec, alignment: alignment, cell: { row in AnyView(cell(row)) })
    }
}

/// A non-scrolling, viewport-fitted, paginated data table organism with responsive priority-based
/// column filtering, sortable headers, and `SelectableRow` integration.
@available(macOS 14, *)
public struct DataTable<Row: Identifiable & Sendable, EmptyContent: View>: InspectableComponent {
    public let rows: [Row]
    public let columns: [DataTableColumn<Row>]
    public let selectedID: Row.ID?
    public let rowHeight: Double
    public let itemLabel: String
    private let sort: Binding<TableSortState>?
    private let onSelect: ((Row) -> Void)?
    private let emptyContent: () -> EmptyContent

    @State private var currentPage: Int = 0
    @Environment(\.adeTheme) private var theme

    public init(
        rows: [Row],
        columns: [DataTableColumn<Row>],
        selectedID: Row.ID? = nil,
        rowHeight: Double = 36,
        itemLabel: String = "rows",
        sort: Binding<TableSortState>? = nil,
        onSelect: ((Row) -> Void)? = nil,
        @ViewBuilder emptyContent: @escaping () -> EmptyContent
    ) {
        self.rows = rows
        self.columns = columns
        self.selectedID = selectedID
        self.rowHeight = max(24, rowHeight)
        self.itemLabel = itemLabel
        self.sort = sort
        self.onSelect = onSelect
        self.emptyContent = emptyContent
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "data-table",
            name: "Data Table",
            atomicLevel: .organism,
            kind: .panel,
            properties: [
                ComponentProperty(name: "rows", value: "\(rows.count)"),
                ComponentProperty(name: "columns", value: "\(columns.count)"),
            ]
        )
    }

    /// Selects the highest-priority columns that fit within `availableWidth` while preserving
    /// their original display order. Always keeps at least one column when `columns` is non-empty.
    public static func visibleColumns(
        from columns: [DataTableColumn<Row>],
        availableWidth: Double,
        columnSpacing: Double = 12
    ) -> [DataTableColumn<Row>] {
        guard !columns.isEmpty else { return [] }
        let safeWidth = max(0, availableWidth)
        let safeSpacing = max(0, columnSpacing)

        let indexed = Array(columns.enumerated())
        let orderedByPriority = indexed.sorted { lhs, rhs in
            if lhs.element.spec.priority != rhs.element.spec.priority {
                return lhs.element.spec.priority > rhs.element.spec.priority
            }
            return lhs.offset < rhs.offset
        }

        var chosenIndices: [Int] = []
        var usedWidth: Double = 0
        for candidate in orderedByPriority {
            let extra = chosenIndices.isEmpty
                ? candidate.element.spec.minWidth
                : safeSpacing + candidate.element.spec.minWidth
            if chosenIndices.isEmpty || usedWidth + extra <= safeWidth {
                chosenIndices.append(candidate.offset)
                usedWidth += extra
            }
        }

        return chosenIndices.sorted().map { columns[$0] }
    }

    public var componentBody: some View {
        GeometryReader { proxy in
            let width = Double(proxy.size.width)
            let height = Double(proxy.size.height)
            let horizontalInset = theme.space.s2_5 * 2
            let activeColumns = Self.visibleColumns(
                from: columns,
                availableWidth: max(0, width - horizontalInset),
                columnSpacing: theme.space.s3
            )
            let headerHeight = theme.size.controlSm + Metrics.hairline
            let bodyHeight = max(0, height - headerHeight)
            let rowsWithoutFooter = PagedSlice<Row>.fittedRowCount(
                availableHeight: bodyHeight,
                rowHeight: rowHeight,
                spacing: 0,
                footerHeight: 0,
                minimumRows: 1
            )
            let needsBar = rows.count > rowsWithoutFooter
            let fittedRows = needsBar
                ? PagedSlice<Row>.fittedRowCount(
                    availableHeight: bodyHeight,
                    rowHeight: rowHeight,
                    spacing: 0,
                    footerHeight: 40,
                    minimumRows: 1
                )
                : rowsWithoutFooter
            let slice = PagedSlice(allItems: rows, page: currentPage, pageSize: max(1, fittedRows))

            VStack(alignment: .leading, spacing: 0) {
                headerRow(columns: activeColumns)
                Hairline()

                if slice.items.isEmpty {
                    emptyContent()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(theme.space.s3)
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(slice.items) { row in
                            tableRow(row, columns: activeColumns)
                            Hairline()
                        }
                    }
                }

                Spacer(minLength: 0)

                if slice.isPaginationVisible {
                    PaginationBar(
                        slice: slice,
                        itemLabel: itemLabel,
                        availableWidth: width
                    ) { nextPage in
                        currentPage = nextPage
                    }
                    .padding(.horizontal, theme.space.s2_5)
                    .padding(.vertical, theme.space.s1_5)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .surface(\.bg100, border: \.line200, radius: \.square)
            .onChange(of: slice.totalPages) { _, newTotal in
                if currentPage >= newTotal {
                    currentPage = max(0, newTotal - 1)
                }
            }
            .onChange(of: rows.count) { _, _ in
                let maxPage = max(0, slice.totalPages - 1)
                if currentPage > maxPage {
                    currentPage = maxPage
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
    }

    private func headerRow(columns activeColumns: [DataTableColumn<Row>]) -> some View {
        HStack(spacing: theme.space.s3) {
            ForEach(activeColumns) { column in
                headerCell(column)
                    .frame(
                        minWidth: column.spec.minWidth,
                        maxWidth: .infinity,
                        alignment: frameAlignment(for: column.alignment)
                    )
            }
        }
        .padding(.horizontal, theme.space.s2_5)
        .frame(maxWidth: .infinity, minHeight: theme.size.controlSm, alignment: .leading)
        .background(theme.color(\.bg200))
    }

    @ViewBuilder
    private func headerCell(_ column: DataTableColumn<Row>) -> some View {
        let isSorted = sort?.wrappedValue.columnID == column.id
        let sortSymbol: String? = {
            guard isSorted, let direction = sort?.wrappedValue.direction else { return nil }
            return direction == .ascending ? "chevron.up" : "chevron.down"
        }()

        if column.spec.isSortable, let sort {
            Button {
                var next = sort.wrappedValue
                next.toggle(columnID: column.id)
                sort.wrappedValue = next
            } label: {
                HStack(spacing: theme.space.s1) {
                    Text(column.spec.title.uppercased())
                        .font(theme.monospaced(\.label, weight: .semibold))
                        .foregroundStyle(isSorted ? theme.color(\.text100) : theme.color(\.text300))
                        .lineLimit(1)
                    if let sortSymbol {
                        Image(systemName: sortSymbol)
                            .font(theme.font(\.axis, weight: .semibold))
                            .foregroundStyle(theme.color(\.accentText))
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .workshopCursor(.pointingHand)
            .accessibilityLabel("Sort by \(column.spec.title)")
        } else {
            Text(column.spec.title.uppercased())
                .font(theme.monospaced(\.label, weight: .semibold))
                .foregroundStyle(theme.color(\.text300))
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private func tableRow(_ row: Row, columns activeColumns: [DataTableColumn<Row>]) -> some View {
        let rowContent = HStack(spacing: theme.space.s3) {
            ForEach(activeColumns) { column in
                column.cell(row)
                    .frame(
                        minWidth: column.spec.minWidth,
                        maxWidth: .infinity,
                        alignment: frameAlignment(for: column.alignment)
                    )
            }
        }
        .frame(minHeight: rowHeight)

        if let onSelect {
            SelectableRow(
                isSelected: selectedID == row.id,
                accessibilityName: "Row \(row.id)",
                action: { onSelect(row) }
            ) {
                rowContent
            }
        } else {
            rowContent
                .padding(.horizontal, theme.space.s2_5)
                .frame(maxWidth: .infinity, minHeight: rowHeight, alignment: .leading)
        }
    }

    private func frameAlignment(for horizontal: HorizontalAlignment) -> Alignment {
        switch horizontal {
        case .trailing: .trailing
        case .center: .center
        default: .leading
        }
    }
}

@available(macOS 14, *)
extension DataTable where EmptyContent == EmptyState {
    /// A data table using a standard panel `EmptyState` when `rows` is empty.
    public init(
        rows: [Row],
        columns: [DataTableColumn<Row>],
        selectedID: Row.ID? = nil,
        rowHeight: Double = 36,
        itemLabel: String = "rows",
        sort: Binding<TableSortState>? = nil,
        onSelect: ((Row) -> Void)? = nil
    ) {
        self.init(
            rows: rows,
            columns: columns,
            selectedID: selectedID,
            rowHeight: rowHeight,
            itemLabel: itemLabel,
            sort: sort,
            onSelect: onSelect
        ) {
            EmptyState(
                .plain,
                placement: .panel,
                title: "No \(itemLabel)",
                message: "Nothing matches the current view."
            )
        }
    }
}
