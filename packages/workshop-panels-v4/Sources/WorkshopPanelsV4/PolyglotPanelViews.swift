import Observation
import SwiftUI
import UIBase
import WorkshopContracts
import WorkshopPanels
import WorkshopTheme
import WorkshopUI

// MARK: - Inline Command Feedback (Molecule)

/// Pending 2-step confirmation state held locally by an interactive Generative UI control.
public struct PanelPendingConfirmationState: Equatable, Sendable {
    public let trigger: PanelCommandTrigger
    public let arguments: [String: PolyglotJSONValue]
    public let token: String?
    public let prompt: String

    public init(
        trigger: PanelCommandTrigger,
        arguments: [String: PolyglotJSONValue],
        token: String?,
        prompt: String
    ) {
        self.trigger = trigger
        self.arguments = arguments
        self.token = token
        self.prompt = prompt
    }
}

/// Concise, Anti-AI-Slop inline execution feedback bar shared by `PanelActionBarView`,
/// `PanelButtonView`, `PanelFormView`, and `GenerativeCanvasSurfaceView`.
struct PanelCommandFeedbackBar: InspectableComponent {
    @Environment(\.workshopTheme) private var theme

    let nodeID: String
    let result: PanelCommandExecutionResult?
    let pendingConfirmation: PanelPendingConfirmationState?
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.panel-command-feedback.\(nodeID)",
            name: "Command Feedback",
            atomicLevel: .molecule,
            kind: .surface
        )
    }

    @ViewBuilder
    var componentBody: some View {
        if let pending = pendingConfirmation {
            HStack(alignment: .center, spacing: theme.space.s2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.colors.warning.color)
                    .accessibilityHidden(true)
                Text(verbatim: pending.prompt)
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.colors.text100.color)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: theme.space.s1)
                Button("Confirm", action: onConfirm)
                    .buttonStyle(.workshop(.primary, size: .small))
                Button("Cancel", action: onCancel)
                    .buttonStyle(.workshop(.quiet, size: .small))
            }
            .padding(.horizontal, theme.space.s2)
            .padding(.vertical, theme.space.s1_5)
            .background(
                RoundedRectangle(cornerRadius: theme.radius.sm)
                    .fill(theme.colors.bg200.color)
            )
            .overlay(
                RoundedRectangle(cornerRadius: theme.radius.sm)
                    .stroke(theme.colors.line200.color, lineWidth: 1)
            )
        } else if let result {
            HStack(alignment: .firstTextBaseline, spacing: theme.space.s1_5) {
                Image(systemName: iconName(for: result.status))
                    .font(theme.font(\.caption))
                    .foregroundStyle(iconColor(for: result.status))
                    .accessibilityHidden(true)
                Text(verbatim: result.message)
                    .font(theme.font(\.caption))
                    .foregroundStyle(textColor(for: result.status))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        }
    }

    private func iconName(for status: PanelCommandExecutionStatus) -> String {
        switch status {
        case .executed: "checkmark.circle.fill"
        case .confirmationRequired: "exclamationmark.triangle.fill"
        case .denied, .failed: "xmark.circle.fill"
        case .queued: "clock"
        }
    }

    private func iconColor(for status: PanelCommandExecutionStatus) -> Color {
        switch status {
        case .executed: theme.colors.success.color
        case .confirmationRequired: theme.colors.warning.color
        case .denied, .failed: theme.colors.rose.color
        case .queued: theme.colors.text300.color
        }
    }

    private func textColor(for status: PanelCommandExecutionStatus) -> Color {
        switch status {
        case .denied, .failed: theme.colors.rose.color
        case .executed, .confirmationRequired, .queued: theme.colors.text200.color
        }
    }
}

// MARK: - 1. MetricCard (Molecule)

public struct PanelMetricCardView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let nodeID: String
    public let model: PanelMetricCardModel
    public let binding: PanelProjectionBinding?
    public let command: PanelCommandTrigger?
    public let store: PanelProjectionStore
    public let onTriggerCommand: ((PanelCommandTrigger, [String: PolyglotJSONValue]) -> Void)?

    public init(
        nodeID: String,
        model: PanelMetricCardModel,
        binding: PanelProjectionBinding? = nil,
        command: PanelCommandTrigger? = nil,
        store: PanelProjectionStore,
        onTriggerCommand: ((PanelCommandTrigger, [String: PolyglotJSONValue]) -> Void)? = nil
    ) {
        self.nodeID = nodeID
        self.model = model
        self.binding = binding
        self.command = command
        self.store = store
        self.onTriggerCommand = onTriggerCommand
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.panel-metric-card.\(nodeID)",
            name: model.label,
            atomicLevel: .molecule,
            kind: .surface
        )
    }

    private var resolvedValue: String {
        guard let binding else { return model.value }
        return store.resolveText(binding, default: model.value)
    }

    private var resolvedDelta: String? {
        guard let binding else { return model.delta }
        let slot = store.slot(for: binding.projectionKey)
        if let delta = slot.value.objectValue?["delta"]?.stringValue, !delta.isEmpty {
            return delta
        }
        return model.delta
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s1_5) {
            HStack(alignment: .top, spacing: theme.space.s2) {
                Text(verbatim: model.label)
                    .font(theme.font(\.caption, weight: .medium))
                    .foregroundStyle(theme.colors.text200.color)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: theme.space.s1)
                // Anti-AI-Slop badge budget: at most 1 category tag here
                if let categoryTag = model.categoryTag, !categoryTag.isEmpty {
                    Tag(categoryTag, tone: .neutral, preserveCase: true)
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: theme.space.s2) {
                Text(verbatim: resolvedValue)
                    .font(theme.font(\.title, weight: .semibold))
                    .foregroundStyle(theme.colors.text100.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .layoutPriority(1)
                    .animation(theme.animation(\.fast, reduceMotion: reduceMotion), value: resolvedValue)

                if let delta = resolvedDelta, !delta.isEmpty {
                    HStack(spacing: theme.space.s1) {
                        if let trend = model.trend {
                            Image(systemName: trend.symbol)
                                .font(theme.font(\.axis, weight: .semibold))
                        }
                        Text(verbatim: delta)
                            .font(theme.monospaced(\.caption, weight: .medium))
                            .lineLimit(1)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(model.tone.color(in: theme))
                }
                Spacer(minLength: 0)
            }

            if let detail = model.detail, !detail.isEmpty {
                Text(verbatim: detail)
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.colors.text300.color)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let command, let actionLabel = model.actionLabel, !actionLabel.isEmpty {
                Button(actionLabel) {
                    onTriggerCommand?(command, ["metricID": .string(nodeID)])
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(theme.space.s3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .fill(theme.colors.bg100.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .stroke(theme.colors.line200.color, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(model.label): \(resolvedValue)")
    }
}

// MARK: - 2. DataTable (Organism)

/// The height that a table asks for when nothing bounds it, as in a scrolling transcript.
///
/// `DataTable` fits its page to the height it gets. Without this, it got a fixed 160 points in a transcript:
/// three rows and a page bar, whatever the table held. Now a short table shows every row, and a long one
/// always takes the same height, so the reader's place in the transcript never moves when its page changes.
public struct PanelDataTableInlineSizing: Equatable, Sendable {
    public let rowHeight: Double
    public let headerHeight: Double
    public let hairline: Double
    public let footerHeight: Double
    /// The most rows on one page before the table pages.
    public let maximumRows: Int

    public init(rowHeight: Double = 36, headerHeight: Double, hairline: Double, footerHeight: Double = 40, maximumRows: Int = 8) {
        self.rowHeight = max(24, rowHeight)
        self.headerHeight = max(0, headerHeight)
        self.hairline = max(0, hairline)
        self.footerHeight = max(0, footerHeight)
        self.maximumRows = max(1, maximumRows)
    }

    /// The header, the rows of the first page with their dividers, and the page bar when the table pages.
    public func idealHeight(rowCount: Int) -> Double {
        // An empty table shows a message where its rows would be.
        guard rowCount > 0 else { return headerHeight + rowHeight * 2 }
        let shown = min(rowCount, maximumRows)
        let rows = Double(shown) * (rowHeight + hairline)
        return headerHeight + rows + (rowCount > maximumRows ? footerHeight : 0)
    }
}

public struct PanelDataTableView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme

    public let nodeID: String
    public let model: PanelDataTableModel
    public let binding: PanelProjectionBinding?
    public let filterBinding: PanelProjectionBinding?
    public let command: PanelCommandTrigger?
    public let store: PanelProjectionStore
    public let onSelectRow: ((String) -> Void)?
    public let onTriggerCommand: ((PanelCommandTrigger, [String: PolyglotJSONValue]) -> Void)?

    @State private var selectedID: String?
    @State private var sortState: TableSortState

    public init(
        nodeID: String,
        model: PanelDataTableModel,
        binding: PanelProjectionBinding? = nil,
        filterBinding: PanelProjectionBinding? = nil,
        command: PanelCommandTrigger? = nil,
        store: PanelProjectionStore,
        onSelectRow: ((String) -> Void)? = nil,
        onTriggerCommand: ((PanelCommandTrigger, [String: PolyglotJSONValue]) -> Void)? = nil
    ) {
        self.nodeID = nodeID
        self.model = model
        self.binding = binding
        self.filterBinding = filterBinding
        self.command = command
        self.store = store
        self.onSelectRow = onSelectRow
        self.onTriggerCommand = onTriggerCommand
        self._selectedID = State(initialValue: model.selectedRowID)
        let col = model.sortColumnID ?? model.columns.first?.id ?? ""
        let dir: TableSortDirection = model.sortDirection == "descending" ? .descending : .ascending
        self._sortState = State(initialValue: TableSortState(columnID: col, direction: dir))
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.panel-data-table.\(nodeID)",
            name: model.title ?? "Data Table",
            atomicLevel: .organism,
            kind: .panel
        )
    }

    private var resolvedRows: [PanelDataTableRowData] {
        let baseRows: [PanelDataTableRowData]
        if let binding,
           let resolved = store.resolve(binding),
           let array = resolved.arrayValue,
           let encoded = try? JSONEncoder().encode(array),
           let decoded = try? JSONDecoder().decode([PanelDataTableRowData].self, from: encoded) {
            baseRows = decoded
        } else {
            baseRows = model.rows
        }
        let filtered: [PanelDataTableRowData]
        if let filterBinding {
            let query = store.resolveText(filterBinding, default: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            if query.isEmpty {
                filtered = baseRows
            } else {
                filtered = baseRows.filter { row in
                    if row.id.lowercased().contains(query) { return true }
                    if row.statusLabel?.lowercased().contains(query) == true { return true }
                    if row.categoryTag?.lowercased().contains(query) == true { return true }
                    return row.cells.values.contains { $0.displayString.lowercased().contains(query) }
                }
            }
        } else {
            filtered = baseRows
        }
        return sortedRows(filtered)
    }

    private func sortedRows(_ input: [PanelDataTableRowData]) -> [PanelDataTableRowData] {
        let sortCol = sortState.columnID
        guard !sortCol.isEmpty else { return input }
        return input.sorted { lhs, rhs in
            let left = lhs.cells[sortCol]?.displayString ?? ""
            let right = rhs.cells[sortCol]?.displayString ?? ""
            let cmp = left.localizedStandardCompare(right)
            return sortState.direction == .ascending ? cmp == .orderedAscending : cmp == .orderedDescending
        }
    }

    private var tableColumns: [DataTableColumn<PanelDataTableRowData>] {
        model.columns.map { col in
            let alignment: HorizontalAlignment = col.alignment?.horizontalAlignment ?? .leading
            return DataTableColumn(
                spec: TableColumnSpec(
                    id: col.id,
                    title: col.title,
                    minWidth: CGFloat(col.minWidth),
                    priority: col.priority,
                    isSortable: col.sortable
                ),
                alignment: alignment
            ) { row in
                tableCell(row: row, column: col)
            }
        }
    }

    @ViewBuilder
    private func tableCell(row: PanelDataTableRowData, column col: PanelDataTableColumnSpec) -> some View {
        if col.id == "status", let statusLabel = row.statusLabel {
            HStack(spacing: theme.space.s1_5) {
                Tag(statusLabel, tone: (row.statusTone ?? .neutral).tagTone, preserveCase: true)
                if let categoryTag = row.categoryTag {
                    Tag(categoryTag, tone: .neutral, preserveCase: true)
                }
            }
        } else {
            Text(verbatim: row.cells[col.id]?.displayString ?? "")
                .font(theme.font(\.small))
                .foregroundStyle(theme.colors.text100.color)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    public var componentBody: some View {
        // Decoded once per update: the rows feed both the table and its height.
        let rows = resolvedRows
        VStack(alignment: .leading, spacing: theme.space.s2) {
            if let title = model.title, !title.isEmpty {
                HStack(spacing: theme.space.s2) {
                    Text(verbatim: title)
                        .font(theme.font(\.body, weight: .semibold))
                        .foregroundStyle(theme.colors.text100.color)
                    Spacer(minLength: 0)
                    if let command, let selectedID {
                        Button("Run Action") {
                            onTriggerCommand?(command, ["rowID": .string(selectedID)])
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }

            DataTable(
                rows: rows,
                columns: tableColumns,
                selectedID: selectedID,
                itemLabel: model.title?.lowercased() ?? "items",
                sort: $sortState,
                onSelect: { row in
                    selectedID = row.id
                    onSelectRow?(row.id)
                }
            )
            // A bounded panel still fills its space. Only an unbounded one, like the transcript, takes the ideal height.
            .frame(minHeight: min(160, inlineHeight(rows.count)), idealHeight: inlineHeight(rows.count))
        }
    }

    private func inlineHeight(_ rowCount: Int) -> Double {
        PanelDataTableInlineSizing(headerHeight: theme.size.controlSm + Metrics.hairline, hairline: Metrics.hairline)
            .idealHeight(rowCount: rowCount)
    }
}

// MARK: - 3. SplitPane (Template)

public struct PanelSplitPaneView<Primary: View, Secondary: View>: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let nodeID: String
    public let model: PanelSplitPaneModel
    private let primary: Primary
    private let secondary: Secondary

    @State private var secondaryWidth: CGFloat

    public init(
        nodeID: String,
        model: PanelSplitPaneModel,
        @ViewBuilder primary: () -> Primary,
        @ViewBuilder secondary: () -> Secondary
    ) {
        self.nodeID = nodeID
        self.model = model
        self.primary = primary()
        self.secondary = secondary()
        self._secondaryWidth = State(initialValue: CGFloat(model.secondaryWidth))
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "template.panel-split-pane.\(nodeID)",
            name: "Split Pane",
            atomicLevel: .template,
            kind: .panel
        )
    }

    public var componentBody: some View {
        Group {
            switch model.orientation {
            case .horizontal:
                ResizableSplit(
                    secondaryWidth: secondaryWidth,
                    isSecondaryVisible: true,
                    minimumSecondaryWidth: CGFloat(model.minSecondaryWidth),
                    maximumSecondaryWidth: CGFloat(model.maxSecondaryWidth),
                    mainMinimumWidth: CGFloat(model.mainMinWidth),
                    collapseThreshold: CGFloat(model.mainMinWidth + model.minSecondaryWidth),
                    onResize: { width, _ in
                        if reduceMotion {
                            secondaryWidth = width
                        } else {
                            withAnimation(theme.animation(\.fast, reduceMotion: false)) {
                                secondaryWidth = width
                            }
                        }
                    },
                    primary: { primary },
                    secondary: { secondary }
                )
            case .vertical:
                VStack(alignment: .leading, spacing: theme.space.s2_5) {
                    primary
                    Divider()
                    secondary
                }
            }
        }
    }
}

// MARK: - 4. DiffView (Organism)

public struct PanelDiffView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme

    public let nodeID: String
    public let model: PanelDiffViewModel

    public init(nodeID: String, model: PanelDiffViewModel) {
        self.nodeID = nodeID
        self.model = model
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.panel-diff-view.\(nodeID)",
            name: model.title ?? model.filePath,
            atomicLevel: .organism,
            kind: .panel
        )
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s1_5) {
            HStack(spacing: theme.space.s2) {
                if let title = model.title, !title.isEmpty {
                    Text(verbatim: title)
                        .font(theme.font(\.body, weight: .semibold))
                        .foregroundStyle(theme.colors.text100.color)
                }
                Text(verbatim: model.filePath)
                    .font(theme.monospaced(\.caption))
                    .foregroundStyle(theme.colors.text200.color)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
                if let left = model.leftLabel, let right = model.rightLabel {
                    Text(verbatim: "\(left) → \(right)")
                        .font(theme.font(\.axis))
                        .foregroundStyle(theme.colors.text300.color)
                }
            }

            VStack(alignment: .leading, spacing: 0) {
                ForEach(model.hunks) { hunk in
                    Text(verbatim: hunk.header)
                        .font(theme.monospaced(\.axis))
                        .foregroundStyle(theme.colors.accentText.color)
                        .padding(.horizontal, theme.space.s2)
                        .padding(.vertical, theme.space.s1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(theme.colors.bg200.color)

                    ForEach(hunk.lines) { line in
                        HStack(alignment: .top, spacing: theme.space.s2) {
                            Text(verbatim: linePrefix(line.kind))
                                .font(theme.monospaced(\.caption, weight: .semibold))
                                .foregroundStyle(lineForeground(line.kind))
                                .frame(width: 12, alignment: .center)
                            Text(verbatim: line.text)
                                .font(theme.monospaced(\.caption))
                                .foregroundStyle(lineForeground(line.kind))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                        .padding(.horizontal, theme.space.s2)
                        .padding(.vertical, 2)
                        .background(lineBackground(line.kind))
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: theme.radius.sm))
            .overlay(
                RoundedRectangle(cornerRadius: theme.radius.sm)
                    .stroke(theme.colors.line200.color, lineWidth: 1)
            )
        }
    }

    private func linePrefix(_ kind: PanelDiffLineKind) -> String {
        switch kind {
        case .added: "+"
        case .removed: "-"
        case .context: " "
        }
    }

    private func lineForeground(_ kind: PanelDiffLineKind) -> Color {
        switch kind {
        case .added: theme.colors.success.color
        case .removed: theme.colors.rose.color
        case .context: theme.colors.text100.color
        }
    }

    private func lineBackground(_ kind: PanelDiffLineKind) -> Color {
        switch kind {
        case .added: theme.colors.success.color.opacity(0.12)
        case .removed: theme.colors.rose.color.opacity(0.12)
        case .context: theme.colors.bg100.color
        }
    }
}

// MARK: - 5. Form (Organism with inline validation)

public struct PanelFormView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme

    public let nodeID: String
    public let model: PanelFormModel
    public let command: PanelCommandTrigger?
    public let replyActionID: String?
    public let replySummary: String?
    public let onSubmit: (([String: PolyglotJSONValue]) -> Void)?
    public let onDispatchAsync: (@MainActor (PanelCommandTrigger, [String: PolyglotJSONValue], String?) async -> PanelCommandExecutionResult?)?
    public let onDispatchReply: (@MainActor (String, String, [String: PolyglotJSONValue], String?) async -> PanelReplyDeliveryResult?)?
    public let onCancelConfirmation: (@MainActor (String) -> Void)?

    @State private var textValues: [String: String]
    @State private var boolValues: [String: Bool]
    @State private var lastCommandResult: PanelCommandExecutionResult?
    @State private var pendingConfirmation: PanelPendingConfirmationState?

    public init(
        nodeID: String,
        model: PanelFormModel,
        command: PanelCommandTrigger? = nil,
        replyActionID: String? = nil,
        replySummary: String? = nil,
        onSubmit: (([String: PolyglotJSONValue]) -> Void)? = nil,
        onDispatchAsync: (@MainActor (PanelCommandTrigger, [String: PolyglotJSONValue], String?) async -> PanelCommandExecutionResult?)? = nil,
        onDispatchReply: (@MainActor (String, String, [String: PolyglotJSONValue], String?) async -> PanelReplyDeliveryResult?)? = nil,
        onCancelConfirmation: (@MainActor (String) -> Void)? = nil
    ) {
        self.nodeID = nodeID
        self.model = model
        self.command = command
        self.replyActionID = replyActionID
        self.replySummary = replySummary
        self.onSubmit = onSubmit
        self.onDispatchAsync = onDispatchAsync
        self.onDispatchReply = onDispatchReply
        self.onCancelConfirmation = onCancelConfirmation
        var initialText: [String: String] = [:]
        var initialBool: [String: Bool] = [:]
        for field in model.fields {
            if let value = field.value {
                initialText[field.id] = value
            } else if field.kind == .select, let first = field.options?.first {
                initialText[field.id] = first.id
            }
            if let boolVal = field.boolValue {
                initialBool[field.id] = boolVal
            }
        }
        self._textValues = State(initialValue: initialText)
        self._boolValues = State(initialValue: initialBool)
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.panel-form.\(nodeID)",
            name: model.title ?? "Form",
            atomicLevel: .organism,
            kind: .control
        )
    }

    private var validationErrors: [String: String] {
        PanelFormValidator.validate(fields: model.fields, textValues: textValues, boolValues: boolValues)
    }

    private var canSubmit: Bool { validationErrors.isEmpty }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s2_5) {
            if let title = model.title, !title.isEmpty {
                Text(verbatim: title)
                    .font(theme.font(\.body, weight: .semibold))
                    .foregroundStyle(theme.colors.text100.color)
            }

            ForEach(model.fields) { field in
                let error = validationErrors[field.id]

                switch field.kind {
                case .text:
                    FormField(
                        label: field.label,
                        isRequired: field.required,
                        hint: field.hint,
                        validation: error.map { .invalid($0) } ?? .idle
                    ) {
                        TextInput(
                            field.placeholder ?? field.label,
                            text: Binding(
                                get: { textValues[field.id] ?? "" },
                                set: { textValues[field.id] = $0 }
                            )
                        )
                    }
                case .select:
                    FormField(
                        label: field.label,
                        isRequired: field.required,
                        hint: field.hint,
                        validation: error.map { .invalid($0) } ?? .idle
                    ) {
                        Picker(
                            field.label,
                            selection: Binding(
                                get: { textValues[field.id] ?? field.options?.first?.id ?? "" },
                                set: { textValues[field.id] = $0 }
                            )
                        ) {
                            ForEach(field.options ?? []) { option in
                                Text(verbatim: option.label).tag(option.id)
                            }
                        }
                        .labelsHidden()
                    }
                case .toggle:
                    FormField(
                        label: field.label,
                        isRequired: field.required,
                        hint: field.hint,
                        validation: error.map { .invalid($0) } ?? .idle
                    ) {
                        ToggleRow(
                            field.label,
                            isOn: Binding(
                                get: { boolValues[field.id] ?? false },
                                set: { boolValues[field.id] = $0 }
                            )
                        )
                    }
                }
            }

            HStack(spacing: theme.space.s2) {
                Button(model.submitLabel) {
                    var payload: [String: PolyglotJSONValue] = [:]
                    for field in model.fields {
                        switch field.kind {
                        case .text, .select:
                            payload[field.id] = .string(textValues[field.id] ?? "")
                        case .toggle:
                            payload[field.id] = .bool(boolValues[field.id] ?? false)
                        }
                    }
                    onSubmit?(payload)
                    if let replyActionID, !replyActionID.isEmpty, let onDispatchReply {
                        let summary = replySummary ?? (model.title ?? model.submitLabel)
                        Task { @MainActor in
                            if let replyResult = await onDispatchReply(replyActionID, model.submitLabel, payload, summary) {
                                lastCommandResult = Self.commandFeedback(from: replyResult, actionID: replyActionID)
                                pendingConfirmation = nil
                            }
                        }
                    } else if let command, let onDispatchAsync {
                        Task { @MainActor in
                            if let result = await onDispatchAsync(command, payload, nil) {
                                applyResult(result, trigger: command, arguments: payload)
                            }
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canSubmit)

                if let firstError = validationErrors.values.sorted().first {
                    Text(verbatim: firstError)
                        .font(theme.font(\.caption))
                        .foregroundStyle(theme.colors.rose.color)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }

            if lastCommandResult != nil || pendingConfirmation != nil {
                PanelCommandFeedbackBar(
                    nodeID: nodeID,
                    result: lastCommandResult,
                    pendingConfirmation: pendingConfirmation,
                    onConfirm: { confirmPending() },
                    onCancel: {
                        if let token = pendingConfirmation?.token {
                            onCancelConfirmation?(token)
                        }
                        pendingConfirmation = nil
                        lastCommandResult = nil
                    }
                )
            }
        }
        .padding(theme.space.s3)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .fill(theme.colors.bg100.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .stroke(theme.colors.line200.color, lineWidth: 1)
        )
    }

    private func applyResult(
        _ result: PanelCommandExecutionResult,
        trigger: PanelCommandTrigger,
        arguments: [String: PolyglotJSONValue]
    ) {
        lastCommandResult = result
        if result.status == .confirmationRequired {
            pendingConfirmation = PanelPendingConfirmationState(
                trigger: trigger,
                arguments: arguments,
                token: result.confirmationToken,
                prompt: result.message
            )
        } else {
            pendingConfirmation = nil
        }
    }

    private func confirmPending() {
        guard let pending = pendingConfirmation, let onDispatchAsync else { return }
        pendingConfirmation = nil
        Task { @MainActor in
            if let result = await onDispatchAsync(pending.trigger, pending.arguments, pending.token) {
                applyResult(result, trigger: pending.trigger, arguments: pending.arguments)
            }
        }
    }

    private static func commandFeedback(
        from replyResult: PanelReplyDeliveryResult,
        actionID: String
    ) -> PanelCommandExecutionResult {
        let status: PanelCommandExecutionStatus = switch replyResult.status {
        case .sent: .executed
        case .queued: .queued
        case .refused: .denied
        case .unavailable: .failed
        }
        return PanelCommandExecutionResult(
            correlationID: replyResult.correlationID,
            commandID: actionID,
            status: status,
            message: replyResult.message
        )
    }
}

// MARK: - 6. StreamLog (Organism)

public struct PanelStreamLogView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme

    public let nodeID: String
    public let model: PanelStreamLogModel
    public let binding: PanelProjectionBinding?
    public let command: PanelCommandTrigger?
    public let store: PanelProjectionStore
    public let onTriggerCommand: ((PanelCommandTrigger, [String: PolyglotJSONValue]) -> Void)?

    public init(
        nodeID: String,
        model: PanelStreamLogModel,
        binding: PanelProjectionBinding? = nil,
        command: PanelCommandTrigger? = nil,
        store: PanelProjectionStore,
        onTriggerCommand: ((PanelCommandTrigger, [String: PolyglotJSONValue]) -> Void)? = nil
    ) {
        self.nodeID = nodeID
        self.model = model
        self.binding = binding
        self.command = command
        self.store = store
        self.onTriggerCommand = onTriggerCommand
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.panel-stream-log.\(nodeID)",
            name: model.title ?? "Stream Log",
            atomicLevel: .organism,
            kind: .panel
        )
    }

    private var resolvedEntries: [PanelStreamLogEntry] {
        let allEntries: [PanelStreamLogEntry]
        if let binding,
           let resolved = store.resolve(binding),
           let array = resolved.arrayValue,
           let encoded = try? JSONEncoder().encode(array),
           let decoded = try? JSONDecoder().decode([PanelStreamLogEntry].self, from: encoded) {
            allEntries = decoded
        } else {
            allEntries = model.entries
        }
        return Array(allEntries.suffix(model.maxVisibleLines))
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s1_5) {
            HStack(spacing: theme.space.s2) {
                Text(verbatim: model.title ?? "Stream Log")
                    .font(theme.font(\.body, weight: .semibold))
                    .foregroundStyle(theme.colors.text100.color)
                Spacer(minLength: 0)
                if let command {
                    Button("Clear") {
                        onTriggerCommand?(command, ["runID": .string(model.runID)])
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                if resolvedEntries.isEmpty {
                    Text(verbatim: "No stream output yet.")
                        .font(theme.monospaced(\.caption))
                        .foregroundStyle(theme.colors.text300.color)
                } else {
                    ForEach(resolvedEntries) { entry in
                        HStack(alignment: .firstTextBaseline, spacing: theme.space.s1_5) {
                            if let ts = entry.timestamp, !ts.isEmpty {
                                Text(verbatim: ts)
                                    .font(theme.monospaced(\.axis))
                                    .foregroundStyle(theme.colors.text300.color)
                            }
                            Text(verbatim: entry.text)
                                .font(theme.monospaced(\.caption))
                                .foregroundStyle(entry.level.color(in: theme))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .lineLimit(2)
                        }
                    }
                }
            }
            .padding(theme.space.s2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: theme.radius.sm)
                    .fill(theme.colors.bg100.color)
            )
            .overlay(
                RoundedRectangle(cornerRadius: theme.radius.sm)
                    .stroke(theme.colors.line200.color, lineWidth: 1)
            )
        }
    }
}

// MARK: - Recursive Polyglot Panel Renderer (Organism)

public struct PolyglotPanelRenderer: InspectableComponent {
    @Environment(\.workshopTheme) private var theme

    public let document: PolyglotPanelDocument
    public let store: PanelProjectionStore
    public let dispatcher: (any PanelCommandDispatching)?
    public let replyDispatcher: (any PanelReplyDispatching)?
    public let blockID: String?
    public let sourceThreadID: String?
    public let registry: PanelNodeRendererRegistry
    public let onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)?
    public let ownerPluginID: String?
    public let enforceConfirmForThirdParty: Bool

    public init(
        document: PolyglotPanelDocument,
        store: PanelProjectionStore,
        dispatcher: (any PanelCommandDispatching)? = nil,
        replyDispatcher: (any PanelReplyDispatching)? = nil,
        blockID: String? = nil,
        sourceThreadID: String? = nil,
        registry: PanelNodeRendererRegistry = .shared,
        onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)? = nil,
        ownerPluginID: String? = nil,
        enforceConfirmForThirdParty: Bool = false
    ) {
        self.document = document
        self.store = store
        self.dispatcher = dispatcher
        self.replyDispatcher = replyDispatcher
        self.blockID = blockID
        self.sourceThreadID = sourceThreadID
        self.registry = registry
        self.onInteract = onInteract
        self.ownerPluginID = ownerPluginID
        self.enforceConfirmForThirdParty = enforceConfirmForThirdParty
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.polyglot-panel.\(document.panelID)",
            name: document.title ?? document.panelID,
            atomicLevel: .organism,
            kind: .surface
        )
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s2_5) {
            if let title = document.title, !title.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                        .font(theme.font(\.title, weight: .semibold))
                        .foregroundStyle(theme.colors.text100.color)
                    if let subtitle = document.subtitle, !subtitle.isEmpty {
                        Text(verbatim: subtitle)
                            .font(theme.font(\.caption))
                            .foregroundStyle(theme.colors.text200.color)
                    }
                }
            }
            PolyglotPanelNodeView(
                node: document.root,
                store: store,
                dispatcher: dispatcher,
                replyDispatcher: replyDispatcher,
                blockID: blockID ?? document.panelID,
                sourceThreadID: sourceThreadID,
                registry: registry,
                onInteract: onInteract,
                ownerPluginID: ownerPluginID,
                enforceConfirmForThirdParty: enforceConfirmForThirdParty
            )
        }
        .padding(theme.space.s3)
        .background(theme.colors.bg000.color)
    }
}

// MARK: - Dynamic Panel Node Renderer Registry & Native OpenUI Components

/// Context handed to every registered `PanelNodeRendererRegistry` entry.
@MainActor
public struct PanelNodeRenderContext {
    public let node: PolyglotPanelNode
    public let theme: ThemeTokens
    public let store: PanelProjectionStore
    public let dispatcher: (any PanelCommandDispatching)?
    public let replyDispatcher: (any PanelReplyDispatching)?
    public let blockID: String?
    public let sourceThreadID: String?
    public let registry: PanelNodeRendererRegistry
    public let onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)?
    public let ownerPluginID: String?
    public let enforceConfirmForThirdParty: Bool

    public init(
        node: PolyglotPanelNode,
        theme: ThemeTokens,
        store: PanelProjectionStore,
        dispatcher: (any PanelCommandDispatching)?,
        replyDispatcher: (any PanelReplyDispatching)? = nil,
        blockID: String? = nil,
        sourceThreadID: String? = nil,
        registry: PanelNodeRendererRegistry = .shared,
        onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)?,
        ownerPluginID: String? = nil,
        enforceConfirmForThirdParty: Bool = false
    ) {
        self.node = node
        self.theme = theme
        self.store = store
        self.dispatcher = dispatcher
        self.replyDispatcher = replyDispatcher
        self.blockID = blockID
        self.sourceThreadID = sourceThreadID
        self.registry = registry
        self.onInteract = onInteract
        self.ownerPluginID = ownerPluginID
        self.enforceConfirmForThirdParty = enforceConfirmForThirdParty
    }

    /// Stamps the immutable `ownerPluginID` and third-party confirmation posture onto any command trigger
    /// so untrusted nodes can never spoof a trusted plugin identity or downgrade confirmation requirements.
    public func sanitizedTrigger(_ trigger: PanelCommandTrigger) -> PanelCommandTrigger {
        let resolvedPluginID: String
        if let ownerPluginID, !ownerPluginID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            resolvedPluginID = ownerPluginID
        } else {
            resolvedPluginID = trigger.pluginID
        }
        let resolvedSafety: PanelCommandSafety = enforceConfirmForThirdParty ? .confirmRequired : trigger.safety
        return PanelCommandTrigger(
            commandID: trigger.commandID,
            pluginID: resolvedPluginID,
            surfaceID: trigger.surfaceID,
            safety: resolvedSafety,
            staticArguments: trigger.staticArguments,
            expectedRevision: trigger.expectedRevision
        )
    }

    public func dispatchTriggerAsync(
        _ trigger: PanelCommandTrigger,
        _ args: [String: PolyglotJSONValue] = [:],
        confirmationToken: String? = nil
    ) async -> PanelCommandExecutionResult? {
        guard let dispatcher else { return nil }
        let safeTrigger = sanitizedTrigger(trigger)
        return await dispatcher.dispatchAsync(
            trigger: safeTrigger,
            arguments: args,
            confirmationToken: confirmationToken
        )
    }

    public func dispatchTrigger(_ trigger: PanelCommandTrigger, _ args: [String: PolyglotJSONValue]) {
        guard let dispatcher else { return }
        let safeTrigger = sanitizedTrigger(trigger)
        Task { @MainActor in
            _ = await dispatcher.dispatchAsync(
                trigger: safeTrigger,
                arguments: args,
                confirmationToken: nil
            )
        }
    }

    public func dispatchReplyAsync(
        actionID: String,
        label: String,
        payload: [String: PolyglotJSONValue] = [:],
        summaryMarkdown: String? = nil
    ) async -> PanelReplyDeliveryResult? {
        var interactionArgs = payload
        interactionArgs["actionID"] = .string(actionID)
        onInteract?(node.id, "reply", interactionArgs)
        guard let replyDispatcher else { return nil }
        let reply = PanelStructuredReply(
            surfaceID: node.command?.surfaceID ?? node.id,
            blockID: blockID ?? node.id,
            sourceThreadID: sourceThreadID,
            actionID: actionID,
            label: label,
            payload: payload,
            summaryMarkdown: summaryMarkdown ?? label
        )
        return await replyDispatcher.dispatchReply(reply)
    }

    public func cancelConfirmation(_ token: String) {
        dispatcher?.cancelConfirmation(token: token)
    }

    public func renderChild(_ child: PolyglotPanelNode) -> AnyView {
        AnyView(
            PolyglotPanelNodeView(
                node: child,
                store: store,
                dispatcher: dispatcher,
                replyDispatcher: replyDispatcher,
                blockID: blockID,
                sourceThreadID: sourceThreadID,
                registry: registry,
                onInteract: onInteract,
                ownerPluginID: ownerPluginID,
                enforceConfirmForThirdParty: enforceConfirmForThirdParty
            )
        )
    }
}

/// Architect-backed `@Observable` dynamic registry resolving native SwiftUI renderers by open `PolyglotPanelComponentKind`.
/// Built-in core kinds are locked immutable so non-core plugins can never hijack or unregister core primitives.
@MainActor
@Observable
public final class PanelNodeRendererRegistry {
    public typealias Builder = @MainActor (PanelNodeRenderContext) -> AnyView

    public static let corePluginID = "helms.workshop-panels.v4"

    private struct Registration {
        let pluginID: String
        let builder: Builder
    }

    public static let shared = PanelNodeRendererRegistry()

    public private(set) var revision: Int = 0

    @ObservationIgnored
    private var entries: [PolyglotPanelComponentKind: Registration] = [:]

    @ObservationIgnored
    private var lockedCoreKinds: Set<PolyglotPanelComponentKind> = []

    public init() {
        registerBuiltInRenderers()
    }

    public var registeredKinds: Set<PolyglotPanelComponentKind> {
        Set(entries.keys)
    }

    public func hasRenderer(for kind: PolyglotPanelComponentKind) -> Bool {
        entries[kind] != nil
    }

    @discardableResult
    public func register(
        kind: PolyglotPanelComponentKind,
        pluginID: String,
        renderer: @escaping Builder
    ) -> Bool {
        if lockedCoreKinds.contains(kind) {
            return false
        }
        entries[kind] = Registration(pluginID: pluginID, builder: renderer)
        revision += 1
        return true
    }

    public func unregister(kind: PolyglotPanelComponentKind) {
        guard !lockedCoreKinds.contains(kind) else { return }
        if entries.removeValue(forKey: kind) != nil {
            revision += 1
        }
    }

    public func unregisterAll(pluginID: String) {
        var removedAny = false
        for (kind, reg) in entries where reg.pluginID == pluginID && !lockedCoreKinds.contains(kind) {
            entries.removeValue(forKey: kind)
            removedAny = true
        }
        if removedAny {
            revision += 1
        }
    }

    public func render(_ context: PanelNodeRenderContext) -> AnyView {
        if let registration = entries[context.node.kind] {
            return registration.builder(context)
        }
        return AnyView(PanelUnsupportedNodeFallbackView(node: context.node))
    }

    /// Maps a `PolyglotTone` and optional explicit state slug into a `PluginPanel.Light`.
    public static func statusLight(for tone: PolyglotTone?, state: String?) -> PluginPanel.Light {
        if let state {
            switch state.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "ok", "success", "green", "pass", "passed", "healthy": return .ok
            case "warn", "warning", "amber", "yellow": return .warn
            case "fail", "failed", "error", "danger", "red": return .fail
            case "busy", "running", "loading", "working": return .busy
            case "live", "active", "accent", "info", "blue": return .live
            case "neutral", "muted", "idle", "gray", "grey": return .neutral
            default: break
            }
        }
        switch tone {
        case .success: return .ok
        case .warning: return .warn
        case .danger: return .fail
        case .accent: return .live
        case .primary, .secondary, .neutral, .none: return .neutral
        }
    }

    private func registerBuiltInRenderers() {
        let core = Self.corePluginID

        register(kind: .column, pluginID: core) { ctx in
            AnyView(
                VStack(alignment: .leading, spacing: ctx.theme.space.s2_5) {
                    ForEach(ctx.node.children ?? []) { child in
                        ctx.renderChild(child)
                    }
                }
            )
        }
        register(kind: .row, pluginID: core) { ctx in
            AnyView(
                HStack(alignment: .top, spacing: ctx.theme.space.s2_5) {
                    ForEach(ctx.node.children ?? []) { child in
                        ctx.renderChild(child)
                    }
                }
            )
        }
        register(kind: .section, pluginID: core) { ctx in
            AnyView(
                VStack(alignment: .leading, spacing: ctx.theme.space.s2) {
                    if let title = ctx.node.title {
                        Text(verbatim: title)
                            .font(ctx.theme.font(\.body, weight: .semibold))
                            .foregroundStyle(ctx.theme.colors.text100.color)
                    }
                    ForEach(ctx.node.children ?? []) { child in
                        ctx.renderChild(child)
                    }
                }
                .padding(ctx.theme.space.s2_5)
                .background(
                    RoundedRectangle(cornerRadius: ctx.theme.radius.sm)
                        .fill(ctx.theme.colors.bg100.color)
                )
            )
        }
        register(kind: .slot, pluginID: core) { ctx in
            let children = ctx.node.children ?? []
            if children.isEmpty {
                return AnyView(EmptyView())
            }
            return AnyView(
                VStack(alignment: .leading, spacing: ctx.theme.space.s2) {
                    ForEach(children) { child in
                        ctx.renderChild(child)
                    }
                }
            )
        }
        register(kind: .metricCard, pluginID: core) { ctx in
            let node = ctx.node
            let model = PanelMetricCardModel(
                label: node.title ?? node.id,
                value: node.props?["value"]?.displayString ?? node.text ?? "—",
                delta: node.props?["delta"]?.stringValue,
                trend: node.props?["trend"]?.stringValue.flatMap(PanelMetricTrend.init(rawValue:)),
                tone: node.tone ?? .neutral,
                categoryTag: node.props?["categoryTag"]?.stringValue,
                detail: node.props?["detail"]?.stringValue,
                actionLabel: node.props?["actionLabel"]?.stringValue
            )
            return AnyView(
                PanelMetricCardView(
                    nodeID: node.id,
                    model: model,
                    binding: node.binding,
                    command: node.command,
                    store: ctx.store,
                    onTriggerCommand: ctx.dispatchTrigger
                )
            )
        }
        register(kind: .dataTable, pluginID: core) { ctx in
            let node = ctx.node
            let box = node.decodeProps(DataTablePropsBox.self)
            let filterBinding: PanelProjectionBinding? = {
                guard let obj = node.props?["filterBinding"]?.objectValue,
                      let key = obj["projectionKey"]?.stringValue,
                      let path = obj["jsonPath"]?.stringValue else { return nil }
                let scope = obj["scope"]?.stringValue.flatMap(PanelProjectionScope.init(rawValue:)) ?? .session
                return PanelProjectionBinding(projectionKey: key, scope: scope, jsonPath: path)
            }()
            let model = PanelDataTableModel(
                title: node.title,
                columns: box?.columns ?? [],
                rows: box?.rows ?? [],
                selectedRowID: node.props?["selectedRowID"]?.stringValue,
                sortColumnID: node.props?["sortColumnID"]?.stringValue,
                sortDirection: node.props?["sortDirection"]?.stringValue,
                emptyTitle: node.props?["emptyTitle"]?.stringValue,
                emptyMessage: node.props?["emptyMessage"]?.stringValue
            )
            return AnyView(
                PanelDataTableView(
                    nodeID: node.id,
                    model: model,
                    binding: node.binding,
                    filterBinding: filterBinding,
                    command: node.command,
                    store: ctx.store,
                    onSelectRow: { rowID in
                        ctx.onInteract?(node.id, "selectRow", ["rowID": .string(rowID)])
                    },
                    onTriggerCommand: ctx.dispatchTrigger
                )
            )
        }
        register(kind: .splitPane, pluginID: core) { ctx in
            let node = ctx.node
            let model = PanelSplitPaneModel(
                orientation: node.props?["orientation"]?.stringValue.flatMap(PanelSplitOrientation.init(rawValue:)) ?? .horizontal,
                secondaryWidth: node.props?["secondaryWidth"]?.doubleValue ?? 320,
                minSecondaryWidth: node.props?["minSecondaryWidth"]?.doubleValue ?? 240,
                maxSecondaryWidth: node.props?["maxSecondaryWidth"]?.doubleValue ?? 520,
                mainMinWidth: node.props?["mainMinWidth"]?.doubleValue ?? 480,
                collapsible: node.props?["collapsible"]?.boolValue ?? true
            )
            let children = node.children ?? []
            return AnyView(
                PanelSplitPaneView(
                    nodeID: node.id,
                    model: model,
                    primary: {
                        if let first = children.first {
                            ctx.renderChild(first)
                        }
                    },
                    secondary: {
                        if children.count > 1 {
                            ctx.renderChild(children[1])
                        }
                    }
                )
            )
        }
        register(kind: .diffView, pluginID: core) { ctx in
            let node = ctx.node
            let box = node.decodeProps(DiffPropsBox.self)
            let model = PanelDiffViewModel(
                title: node.title,
                filePath: box?.filePath ?? node.title ?? "diff",
                leftLabel: box?.leftLabel,
                rightLabel: box?.rightLabel,
                hunks: box?.hunks ?? []
            )
            return AnyView(PanelDiffView(nodeID: node.id, model: model))
        }
        register(kind: .form, pluginID: core) { ctx in
            let node = ctx.node
            let box = node.decodeProps(FormPropsBox.self)
            let model = PanelFormModel(
                title: node.title,
                submitLabel: box?.submitLabel ?? "Submit",
                cancelLabel: box?.cancelLabel,
                fields: box?.fields ?? []
            )
            return AnyView(
                PanelFormView(
                    nodeID: node.id,
                    model: model,
                    command: node.command,
                    replyActionID: node.props?["replyActionID"]?.stringValue,
                    replySummary: node.props?["replySummary"]?.stringValue,
                    onSubmit: { payload in
                        ctx.onInteract?(node.id, "submitForm", payload)
                    },
                    onDispatchAsync: ctx.dispatchTriggerAsync,
                    onDispatchReply: ctx.dispatchReplyAsync,
                    onCancelConfirmation: ctx.cancelConfirmation
                )
            )
        }
        register(kind: .streamLog, pluginID: core) { ctx in
            let node = ctx.node
            let box = node.decodeProps(StreamLogPropsBox.self)
            let model = PanelStreamLogModel(
                title: node.title,
                runID: box?.runID ?? node.id,
                followTail: box?.followTail ?? true,
                maxVisibleLines: box?.maxVisibleLines ?? 12,
                entries: box?.entries ?? []
            )
            return AnyView(
                PanelStreamLogView(
                    nodeID: node.id,
                    model: model,
                    binding: node.binding,
                    command: node.command,
                    store: ctx.store,
                    onTriggerCommand: ctx.dispatchTrigger
                )
            )
        }
        register(kind: .label, pluginID: core) { ctx in
            let resolved = ctx.node.binding.map { ctx.store.resolveText($0, default: ctx.node.text ?? "") } ?? (ctx.node.text ?? "")
            return AnyView(PanelLeaf(.label(resolved, Self.legacyTone(ctx.node.tone)), send: Self.ignorePanelLeafInput))
        }
        register(kind: .badge, pluginID: core) { ctx in
            let fallback = ctx.node.text ?? ctx.node.title ?? ""
            let resolved = ctx.node.binding.map { ctx.store.resolveText($0, default: fallback) } ?? fallback
            return AnyView(PanelLeaf(.badge(resolved, Self.legacyTone(ctx.node.tone)), send: Self.ignorePanelLeafInput))
        }
        register(kind: .button, pluginID: core) { ctx in
            AnyView(
                PanelButtonView(
                    node: ctx.node,
                    onDispatchAsync: ctx.dispatchTriggerAsync,
                    onDispatchReply: ctx.dispatchReplyAsync,
                    onCancelConfirmation: ctx.cancelConfirmation,
                    onInteract: ctx.onInteract
                )
            )
        }
        register(kind: .toggle, pluginID: core) { ctx in
            AnyView(
                PanelToggleView(
                    node: ctx.node,
                    store: ctx.store,
                    onDispatchAsync: ctx.dispatchTriggerAsync,
                    onCancelConfirmation: ctx.cancelConfirmation,
                    onInteract: ctx.onInteract
                )
            )
        }
        register(kind: .light, pluginID: core) { ctx in
            let fallback = ctx.node.text ?? ctx.node.title ?? ""
            let resolvedText = ctx.node.binding.map { ctx.store.resolveText($0, default: fallback) } ?? fallback
            let lightState = Self.statusLight(for: ctx.node.tone, state: ctx.node.props?["state"]?.stringValue)
            return AnyView(PanelLeaf(.light(lightState, resolvedText), send: Self.ignorePanelLeafInput))
        }
        register(kind: .choice, pluginID: core) { ctx in
            let prompt = ctx.node.title ?? ctx.node.props?["prompt"]?.stringValue ?? "Choose"
            let action = ctx.node.props?["action"]?.stringValue ?? "Select"
            let options = Self.parsePanelOptions(from: ctx.node.props?["options"])
            return AnyView(
                PanelLeaf(.choice(prompt: prompt, options: options, action: action)) { input in
                    Self.forwardPanelLeafInput(input, context: ctx)
                }
            )
        }
        register(kind: .confirm, pluginID: core) { ctx in
            let label = ctx.node.title ?? ctx.node.props?["label"]?.stringValue ?? "Confirm…"
            let question = ctx.node.text ?? ctx.node.props?["question"]?.stringValue ?? "Are you sure?"
            let verb = ctx.node.props?["verb"]?.stringValue ?? "Confirm"
            return AnyView(
                PanelLeaf(.confirm(label, question: question, verb: verb)) { input in
                    Self.forwardPanelLeafInput(input, context: ctx)
                }
            )
        }
        register(kind: .search, pluginID: core) { ctx in
            let prompt = ctx.node.title ?? ctx.node.props?["prompt"]?.stringValue ?? "Search"
            let query = ctx.node.props?["query"]?.stringValue ?? ""
            let action = ctx.node.props?["action"]?.stringValue ?? "Select"
            let options = Self.parsePanelOptions(from: ctx.node.props?["options"])
            return AnyView(
                PanelLeaf(.search(prompt: prompt, query: query, options: options, action: action)) { input in
                    Self.forwardPanelLeafInput(input, context: ctx)
                }
            )
        }
        register(kind: .person, pluginID: core) { ctx in
            let option = Self.parseSinglePersonOption(from: ctx.node)
            return AnyView(
                PanelLeaf(.person(option)) { input in
                    Self.forwardPanelLeafInput(input, context: ctx)
                }
            )
        }

        // 7 Native OpenUI / Generative UI components (Chart upgraded to Apple Swift Charts v2)
        register(kind: .chart, pluginID: core) { ctx in
            AnyView(PanelChartsV2View(node: ctx.node))
        }
        register(kind: .kpiGrid, pluginID: core) { ctx in
            AnyView(
                PanelKPIGridView(
                    node: ctx.node,
                    store: ctx.store,
                    dispatcher: ctx.dispatcher,
                    replyDispatcher: ctx.replyDispatcher,
                    blockID: ctx.blockID,
                    sourceThreadID: ctx.sourceThreadID,
                    registry: ctx.registry,
                    onInteract: ctx.onInteract,
                    ownerPluginID: ctx.ownerPluginID,
                    enforceConfirmForThirdParty: ctx.enforceConfirmForThirdParty
                )
            )
        }
        register(kind: .tabs, pluginID: core) { ctx in
            AnyView(
                PanelTabsView(
                    node: ctx.node,
                    store: ctx.store,
                    dispatcher: ctx.dispatcher,
                    replyDispatcher: ctx.replyDispatcher,
                    blockID: ctx.blockID,
                    sourceThreadID: ctx.sourceThreadID,
                    registry: ctx.registry,
                    onInteract: ctx.onInteract,
                    ownerPluginID: ctx.ownerPluginID,
                    enforceConfirmForThirdParty: ctx.enforceConfirmForThirdParty
                )
            )
        }
        register(kind: .accordion, pluginID: core) { ctx in
            AnyView(
                PanelAccordionView(
                    node: ctx.node,
                    store: ctx.store,
                    dispatcher: ctx.dispatcher,
                    replyDispatcher: ctx.replyDispatcher,
                    blockID: ctx.blockID,
                    sourceThreadID: ctx.sourceThreadID,
                    registry: ctx.registry,
                    onInteract: ctx.onInteract,
                    ownerPluginID: ctx.ownerPluginID,
                    enforceConfirmForThirdParty: ctx.enforceConfirmForThirdParty
                )
            )
        }
        register(kind: .callout, pluginID: core) { ctx in
            AnyView(
                PanelCalloutView(
                    node: ctx.node,
                    store: ctx.store,
                    onTriggerCommand: ctx.dispatchTrigger
                )
            )
        }
        register(kind: .timeline, pluginID: core) { ctx in
            AnyView(PanelTimelineView(node: ctx.node))
        }
        register(kind: .actionBar, pluginID: core) { ctx in
            AnyView(
                PanelActionBarView(
                    node: ctx.node,
                    ownerPluginID: ctx.ownerPluginID,
                    enforceConfirmForThirdParty: ctx.enforceConfirmForThirdParty,
                    onTriggerCommand: ctx.dispatchTrigger,
                    onDispatchAsync: ctx.dispatchTriggerAsync,
                    onDispatchReply: ctx.dispatchReplyAsync,
                    onCancelConfirmation: ctx.cancelConfirmation,
                    onInteract: ctx.onInteract
                )
            )
        }
        register(kind: .generativeCanvas, pluginID: core) { ctx in
            let html = ctx.node.props?["html"]?.stringValue ?? ctx.node.text ?? ""
            let height = ctx.node.props?["height"]?.doubleValue ?? 280
            return AnyView(
                GenerativeCanvasSurfaceView(
                    surfaceID: ctx.node.id,
                    title: ctx.node.title,
                    html: html,
                    preferredHeight: CGFloat(height),
                    pluginID: ctx.ownerPluginID ?? ctx.node.command?.pluginID ?? "helms.assistant",
                    ownerPluginID: ctx.ownerPluginID,
                    enforceConfirmForThirdParty: ctx.enforceConfirmForThirdParty,
                    dispatcher: ctx.dispatcher,
                    replyDispatcher: ctx.replyDispatcher,
                    projectionStore: ctx.store,
                    blockID: ctx.blockID,
                    sourceThreadID: ctx.sourceThreadID
                )
            )
        }

        // Phase 3 Full-Spectrum Native Primitives (Workflows, Hierarchy, Code/Markdown, Workspace-Jailed Media)
        register(kind: .checklist, pluginID: core) { ctx in
            AnyView(
                PanelChecklistView(
                    node: ctx.node,
                    store: ctx.store,
                    onDispatchAsync: ctx.dispatchTriggerAsync,
                    onCancelConfirmation: ctx.cancelConfirmation,
                    onInteract: ctx.onInteract
                )
            )
        }
        register(kind: .stepper, pluginID: core) { ctx in
            AnyView(
                PanelStepperView(
                    node: ctx.node,
                    store: ctx.store,
                    dispatcher: ctx.dispatcher,
                    registry: ctx.registry,
                    onDispatchAsync: ctx.dispatchTriggerAsync,
                    onCancelConfirmation: ctx.cancelConfirmation,
                    onInteract: ctx.onInteract,
                    ownerPluginID: ctx.ownerPluginID,
                    enforceConfirmForThirdParty: ctx.enforceConfirmForThirdParty
                )
            )
        }
        register(kind: .keyValue, pluginID: core) { ctx in
            AnyView(PanelKeyValueView(node: ctx.node))
        }
        register(kind: .progress, pluginID: core) { ctx in
            AnyView(PanelProgressView(node: ctx.node, store: ctx.store))
        }
        register(kind: .treeView, pluginID: core) { ctx in
            AnyView(
                PanelTreeView(
                    node: ctx.node,
                    onInteract: ctx.onInteract,
                    onTriggerCommand: ctx.dispatchTrigger
                )
            )
        }
        register(kind: .kanban, pluginID: core) { ctx in
            AnyView(
                PanelKanbanView(
                    node: ctx.node,
                    onInteract: ctx.onInteract,
                    onTriggerCommand: ctx.dispatchTrigger
                )
            )
        }
        register(kind: .codeBlock, pluginID: core) { ctx in
            AnyView(PanelCodeBlockView(node: ctx.node))
        }
        register(kind: .markdown, pluginID: core) { ctx in
            AnyView(PanelMarkdownView(node: ctx.node, store: ctx.store))
        }
        register(kind: .image, pluginID: core) { ctx in
            AnyView(PanelImageView(node: ctx.node))
        }
        register(kind: .beforeAfter, pluginID: core) { ctx in
            AnyView(PanelBeforeAfterView(node: ctx.node))
        }
        register(kind: .carousel, pluginID: core) { ctx in
            AnyView(
                PanelCarouselView(
                    node: ctx.node,
                    store: ctx.store,
                    dispatcher: ctx.dispatcher,
                    registry: ctx.registry,
                    onInteract: ctx.onInteract,
                    ownerPluginID: ctx.ownerPluginID,
                    enforceConfirmForThirdParty: ctx.enforceConfirmForThirdParty
                )
            )
        }
        register(kind: .documentPreview, pluginID: core) { ctx in
            AnyView(PanelDocumentPreviewView(node: ctx.node))
        }

        lockedCoreKinds = Set(entries.keys)
        revision = 0
    }

    nonisolated static func ignorePanelLeafInput(_: PluginPanel.Input) {}

    static func forwardPanelLeafInput(_ input: PluginPanel.Input, context ctx: PanelNodeRenderContext) {
        switch input {
        case .press:
            if let command = ctx.node.command {
                ctx.dispatchTrigger(command, [:])
            }
            ctx.onInteract?(ctx.node.id, "confirm", [:])
        case .change(let value):
            if let command = ctx.node.command {
                ctx.dispatchTrigger(command, ["value": .bool(value)])
            }
            ctx.onInteract?(ctx.node.id, "toggle", ["value": .bool(value)])
        case .choose(let optionID):
            if let command = ctx.node.command {
                ctx.dispatchTrigger(command, ["optionID": .string(optionID)])
            }
            ctx.onInteract?(ctx.node.id, "choose", ["optionID": .string(optionID)])
        case .query(let text):
            if let binding = ctx.node.binding,
               PanelProjectionStore.isLocalOverlayKey(binding.projectionKey) {
                let trimmedPath = binding.jsonPath.trimmingCharacters(in: .whitespacesAndNewlines)
                let keyName: String
                if trimmedPath.hasPrefix("$.") {
                    let segments = trimmedPath.dropFirst(2).split(separator: ".").map(String.init)
                    keyName = segments.count == 1 ? segments[0] : "query"
                } else {
                    keyName = "query"
                }
                _ = ctx.store.updateLocalState([keyName: .string(text)], key: binding.projectionKey)
            }
            ctx.onInteract?(ctx.node.id, "query", ["query": .string(text)])
        case .contact(let option, let kind, let subject, let body):
            let args: [String: PolyglotJSONValue] = [
                "option": .string(option),
                "kind": .string(kind.rawValue),
                "subject": .string(subject),
                "body": .string(body),
            ]
            if let command = ctx.node.command {
                ctx.dispatchTrigger(command, args)
            }
            ctx.onInteract?(ctx.node.id, "contact", args)
        }
    }

    private static func parsePanelOptions(from value: PolyglotJSONValue?) -> [PluginPanel.Option] {
        guard let arr = value?.arrayValue else { return [] }
        return arr.enumerated().compactMap { index, entry in
            if let obj = entry.objectValue {
                return parsePanelOption(from: obj, fallbackID: "opt-\(index)", fallbackLabel: "Option \(index + 1)", fallbackDetail: nil)
            }
            if let s = entry.stringValue, !s.isEmpty {
                return PluginPanel.Option(id: "opt-\(index)", label: s)
            }
            return nil
        }
    }

    private static func parseSinglePersonOption(from node: PolyglotPanelNode) -> PluginPanel.Option {
        let props = node.props ?? [:]
        return parsePanelOption(
            from: props,
            fallbackID: node.id,
            fallbackLabel: node.title ?? node.text ?? node.id,
            fallbackDetail: node.text
        )
    }

    private static func parsePanelOption(
        from obj: [String: PolyglotJSONValue],
        fallbackID: String,
        fallbackLabel: String,
        fallbackDetail: String?
    ) -> PluginPanel.Option {
        let id = obj["id"]?.stringValue ?? fallbackID
        let label = obj["label"]?.stringValue ?? obj["name"]?.stringValue ?? fallbackLabel
        let detail = obj["detail"]?.stringValue ?? obj["role"]?.stringValue ?? fallbackDetail
        let statusPair: (PluginPanel.Light, String)?
        if let statusRaw = obj["status"]?.stringValue, !statusRaw.isEmpty {
            let light = statusLight(for: PolyglotTone.parse(statusRaw), state: statusRaw)
            let statusText = obj["statusText"]?.stringValue ?? statusRaw
            statusPair = (light, statusText)
        } else {
            statusPair = nil
        }
        let card: PluginPanel.Card?
        if let handle = obj["handle"]?.stringValue, !handle.isEmpty {
            let contacts: [PluginPanel.Contact] = (obj["contacts"]?.arrayValue ?? [])
                .compactMap { $0.stringValue.flatMap(PluginPanel.Contact.init(rawValue:)) }
            card = PluginPanel.Card(handle: handle, rows: [], contacts: contacts)
        } else {
            card = nil
        }
        return PluginPanel.Option(
            id: id,
            label: label,
            detail: detail,
            status: statusPair.map { .init($0.0, $0.1) },
            card: card
        )
    }

    private static func legacyTone(_ tone: PolyglotTone?) -> PluginPanel.Tone {
        switch tone {
        case .primary: .primary
        case .secondary, .neutral, .none: .secondary
        case .accent: .accent
        case .success: .success
        case .warning: .warning
        case .danger: .danger
        }
    }
}

public struct PolyglotPanelNodeView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme

    public let node: PolyglotPanelNode
    public let store: PanelProjectionStore
    public let dispatcher: (any PanelCommandDispatching)?
    public let replyDispatcher: (any PanelReplyDispatching)?
    public let blockID: String?
    public let sourceThreadID: String?
    public let registry: PanelNodeRendererRegistry
    public let onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)?
    public let ownerPluginID: String?
    public let enforceConfirmForThirdParty: Bool

    public init(
        node: PolyglotPanelNode,
        store: PanelProjectionStore,
        dispatcher: (any PanelCommandDispatching)? = nil,
        replyDispatcher: (any PanelReplyDispatching)? = nil,
        blockID: String? = nil,
        sourceThreadID: String? = nil,
        registry: PanelNodeRendererRegistry = .shared,
        onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)? = nil,
        ownerPluginID: String? = nil,
        enforceConfirmForThirdParty: Bool = false
    ) {
        self.node = node
        self.store = store
        self.dispatcher = dispatcher
        self.replyDispatcher = replyDispatcher
        self.blockID = blockID
        self.sourceThreadID = sourceThreadID
        self.registry = registry
        self.onInteract = onInteract
        self.ownerPluginID = ownerPluginID
        self.enforceConfirmForThirdParty = enforceConfirmForThirdParty
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.polyglot-node.\(node.id)",
            name: node.title ?? node.id,
            atomicLevel: .molecule,
            kind: .surface
        )
    }

    public var componentBody: some View {
        let _ = registry.revision
        registry.render(
            PanelNodeRenderContext(
                node: node,
                theme: theme,
                store: store,
                dispatcher: dispatcher,
                replyDispatcher: replyDispatcher,
                blockID: blockID,
                sourceThreadID: sourceThreadID,
                registry: registry,
                onInteract: onInteract,
                ownerPluginID: ownerPluginID,
                enforceConfirmForThirdParty: enforceConfirmForThirdParty
            )
        )
    }
}

// MARK: - Stateful Button & Toggle Controls (Molecules)

public struct PanelButtonView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    public let node: PolyglotPanelNode
    public let onDispatchAsync: (@MainActor (PanelCommandTrigger, [String: PolyglotJSONValue], String?) async -> PanelCommandExecutionResult?)?
    public let onDispatchReply: (@MainActor (String, String, [String: PolyglotJSONValue], String?) async -> PanelReplyDeliveryResult?)?
    public let onCancelConfirmation: (@MainActor (String) -> Void)?
    public let onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)?

    @State private var lastCommandResult: PanelCommandExecutionResult?
    @State private var pendingConfirmation: PanelPendingConfirmationState?

    public init(
        node: PolyglotPanelNode,
        onDispatchAsync: (@MainActor (PanelCommandTrigger, [String: PolyglotJSONValue], String?) async -> PanelCommandExecutionResult?)? = nil,
        onDispatchReply: (@MainActor (String, String, [String: PolyglotJSONValue], String?) async -> PanelReplyDeliveryResult?)? = nil,
        onCancelConfirmation: (@MainActor (String) -> Void)? = nil,
        onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)? = nil
    ) {
        self.node = node
        self.onDispatchAsync = onDispatchAsync
        self.onDispatchReply = onDispatchReply
        self.onCancelConfirmation = onCancelConfirmation
        self.onInteract = onInteract
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.panel-button.\(node.id)",
            name: node.title ?? node.text ?? "Button",
            atomicLevel: .molecule,
            kind: .control
        )
    }

    private var label: String {
        node.title ?? node.text ?? "Action"
    }

    private var isPrimary: Bool {
        node.props?["primary"]?.boolValue ?? false
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s1_5) {
            Button(label) { invoke() }
                .buttonStyle(.workshop(isPrimary ? .primary : .default, size: .small))
            if lastCommandResult != nil || pendingConfirmation != nil {
                PanelCommandFeedbackBar(
                    nodeID: node.id,
                    result: lastCommandResult,
                    pendingConfirmation: pendingConfirmation,
                    onConfirm: { confirmPending() },
                    onCancel: {
                        if let token = pendingConfirmation?.token {
                            onCancelConfirmation?(token)
                        }
                        pendingConfirmation = nil
                        lastCommandResult = nil
                    }
                )
            }
        }
    }

    private func invoke() {
        onInteract?(node.id, "press", [:])
        if let replyActionID = node.props?["replyActionID"]?.stringValue,
           !replyActionID.isEmpty,
           let onDispatchReply {
            let payload = node.props?["replyPayload"]?.objectValue ?? [:]
            let summary = node.props?["replySummary"]?.stringValue ?? label
            Task { @MainActor in
                if let replyResult = await onDispatchReply(replyActionID, label, payload, summary) {
                    let status: PanelCommandExecutionStatus = switch replyResult.status {
                    case .sent: .executed
                    case .queued: .queued
                    case .refused: .denied
                    case .unavailable: .failed
                    }
                    lastCommandResult = PanelCommandExecutionResult(
                        correlationID: replyResult.correlationID,
                        commandID: replyActionID,
                        status: status,
                        message: replyResult.message
                    )
                    pendingConfirmation = nil
                }
            }
            return
        }
        guard let command = node.command, let onDispatchAsync else { return }
        Task { @MainActor in
            if let result = await onDispatchAsync(command, [:], nil) {
                applyResult(result, trigger: command)
            }
        }
    }

    private func applyResult(_ result: PanelCommandExecutionResult, trigger: PanelCommandTrigger) {
        lastCommandResult = result
        if result.status == .confirmationRequired {
            pendingConfirmation = PanelPendingConfirmationState(
                trigger: trigger,
                arguments: [:],
                token: result.confirmationToken,
                prompt: result.message
            )
        } else {
            pendingConfirmation = nil
        }
    }

    private func confirmPending() {
        guard let pending = pendingConfirmation, let onDispatchAsync else { return }
        pendingConfirmation = nil
        Task { @MainActor in
            if let result = await onDispatchAsync(pending.trigger, pending.arguments, pending.token) {
                applyResult(result, trigger: pending.trigger)
            }
        }
    }
}

public struct PanelToggleView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    public let node: PolyglotPanelNode
    public let store: PanelProjectionStore
    public let onDispatchAsync: (@MainActor (PanelCommandTrigger, [String: PolyglotJSONValue], String?) async -> PanelCommandExecutionResult?)?
    public let onCancelConfirmation: (@MainActor (String) -> Void)?
    public let onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)?

    @State private var isOn: Bool
    @State private var lastCommandResult: PanelCommandExecutionResult?
    @State private var pendingConfirmation: PanelPendingConfirmationState?

    public init(
        node: PolyglotPanelNode,
        store: PanelProjectionStore,
        onDispatchAsync: (@MainActor (PanelCommandTrigger, [String: PolyglotJSONValue], String?) async -> PanelCommandExecutionResult?)? = nil,
        onCancelConfirmation: (@MainActor (String) -> Void)? = nil,
        onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)? = nil
    ) {
        self.node = node
        self.store = store
        self.onDispatchAsync = onDispatchAsync
        self.onCancelConfirmation = onCancelConfirmation
        self.onInteract = onInteract
        let boundInitial = node.binding.flatMap { store.resolve($0)?.boolValue }
        self._isOn = State(initialValue: boundInitial ?? node.props?["value"]?.boolValue ?? false)
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.panel-toggle.\(node.id)",
            name: node.title ?? node.text ?? "Toggle",
            atomicLevel: .molecule,
            kind: .control
        )
    }

    /// Applies a toggle mutation to `store` (updating only the targeted `binding.jsonPath` leaf key while
    /// preserving all sibling fields in the projection slot) and emits the `"toggle"` interaction callback.
    public static func applyToggleMutation(
        newValue: Bool,
        node: PolyglotPanelNode,
        store: PanelProjectionStore,
        onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)?
    ) {
        if let binding = node.binding {
            let slot = store.slot(for: binding.projectionKey)
            var merged = slot.value.objectValue ?? [:]
            let targetKey: String
            let trimmedPath = binding.jsonPath.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedPath.hasPrefix("$.") {
                let segments = trimmedPath.dropFirst(2).split(separator: ".").map(String.init)
                targetKey = segments.count == 1 ? segments[0] : "value"
            } else {
                targetKey = "value"
            }
            merged[targetKey] = .bool(newValue)
            store.apply(PanelProjectionPatch(
                projectionKey: binding.projectionKey,
                revision: slot.revision + 1,
                value: merged
            ))
        }
        onInteract?(node.id, "toggle", ["value": .bool(newValue)])
    }

    private var externalBoundValue: Bool? {
        node.binding.flatMap { store.resolve($0)?.boolValue }
    }

    public var componentBody: some View {
        let bound = externalBoundValue
        VStack(alignment: .leading, spacing: theme.space.s1_5) {
            ToggleRow(
                node.title ?? node.text ?? node.id,
                isOn: Binding(
                    get: { bound ?? isOn },
                    set: { newValue in
                        isOn = newValue
                        Self.applyToggleMutation(
                            newValue: newValue,
                            node: node,
                            store: store,
                            onInteract: onInteract
                        )
                        if let command = node.command, let onDispatchAsync {
                            let args: [String: PolyglotJSONValue] = ["value": .bool(newValue)]
                            Task { @MainActor in
                                if let result = await onDispatchAsync(command, args, nil) {
                                    applyResult(result, trigger: command, arguments: args)
                                }
                            }
                        }
                    }
                )
            )
            if lastCommandResult != nil || pendingConfirmation != nil {
                PanelCommandFeedbackBar(
                    nodeID: node.id,
                    result: lastCommandResult,
                    pendingConfirmation: pendingConfirmation,
                    onConfirm: { confirmPending() },
                    onCancel: {
                        if let token = pendingConfirmation?.token {
                            onCancelConfirmation?(token)
                        }
                        pendingConfirmation = nil
                        lastCommandResult = nil
                    }
                )
            }
        }
        .onChange(of: bound) { _, updated in
            if let updated {
                isOn = updated
            }
        }
        .onChange(of: node.props?["value"]?.boolValue) { _, updated in
            if node.binding == nil, let updated {
                isOn = updated
            }
        }
    }

    private func applyResult(
        _ result: PanelCommandExecutionResult,
        trigger: PanelCommandTrigger,
        arguments: [String: PolyglotJSONValue]
    ) {
        lastCommandResult = result
        if result.status == .confirmationRequired {
            pendingConfirmation = PanelPendingConfirmationState(
                trigger: trigger,
                arguments: arguments,
                token: result.confirmationToken,
                prompt: result.message
            )
        } else {
            pendingConfirmation = nil
        }
    }

    private func confirmPending() {
        guard let pending = pendingConfirmation, let onDispatchAsync else { return }
        pendingConfirmation = nil
        Task { @MainActor in
            if let result = await onDispatchAsync(pending.trigger, pending.arguments, pending.token) {
                applyResult(result, trigger: pending.trigger, arguments: pending.arguments)
            }
        }
    }
}

public struct PanelUnsupportedNodeFallbackView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    public let node: PolyglotPanelNode
    public let detailMessage: String?

    public init(node: PolyglotPanelNode, detailMessage: String? = nil) {
        self.node = node
        self.detailMessage = detailMessage
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.panel-unsupported.\(node.id)",
            name: node.title ?? node.kind.rawValue,
            atomicLevel: .molecule,
            kind: .surface
        )
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s1) {
            Text(verbatim: node.title ?? node.kind.rawValue)
                .font(theme.font(\.caption, weight: .semibold))
                .foregroundStyle(theme.colors.text200.color)
            if let message = detailMessage ?? node.text, !message.isEmpty {
                Text(verbatim: message)
                    .font(theme.font(\.small))
                    .foregroundStyle(theme.colors.text100.color)
            }
        }
        .padding(theme.space.s2_5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.sm)
                .fill(theme.colors.bg100.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.sm)
                .stroke(theme.colors.line200.color, lineWidth: 1)
        )
    }
}

// MARK: - Native OpenUI Components (chart, kpiGrid, tabs, accordion, callout, timeline, actionBar)

public struct PanelChartView: InspectableComponent {
    public let node: PolyglotPanelNode

    public init(node: PolyglotPanelNode) {
        self.node = node
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.panel-chart.\(node.id)",
            name: node.title ?? "Chart",
            atomicLevel: .organism,
            kind: .surface
        )
    }

    public var componentBody: some View {
        PanelChartsV2View(node: node)
    }
}

public struct PanelKPIGridView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    public let node: PolyglotPanelNode
    public let store: PanelProjectionStore
    public let dispatcher: (any PanelCommandDispatching)?
    public let replyDispatcher: (any PanelReplyDispatching)?
    public let blockID: String?
    public let sourceThreadID: String?
    public let registry: PanelNodeRendererRegistry
    public let onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)?
    public let ownerPluginID: String?
    public let enforceConfirmForThirdParty: Bool

    @State private var containerWidth: CGFloat = 0

    public init(
        node: PolyglotPanelNode,
        store: PanelProjectionStore,
        dispatcher: (any PanelCommandDispatching)? = nil,
        replyDispatcher: (any PanelReplyDispatching)? = nil,
        blockID: String? = nil,
        sourceThreadID: String? = nil,
        registry: PanelNodeRendererRegistry = .shared,
        onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)? = nil,
        ownerPluginID: String? = nil,
        enforceConfirmForThirdParty: Bool = false
    ) {
        self.node = node
        self.store = store
        self.dispatcher = dispatcher
        self.replyDispatcher = replyDispatcher
        self.blockID = blockID
        self.sourceThreadID = sourceThreadID
        self.registry = registry
        self.onInteract = onInteract
        self.ownerPluginID = ownerPluginID
        self.enforceConfirmForThirdParty = enforceConfirmForThirdParty
    }

    /// Computes flexible column count so cards fill 100% of available width with zero dead right-hand space
    /// and collapse cleanly down to 1 column at narrow widths.
    nonisolated public static func columnCount(
        forChildCount childCount: Int,
        availableWidth: CGFloat,
        minCardWidth: CGFloat = 160,
        spacing: CGFloat = 8
    ) -> Int {
        let safeChildren = max(1, childCount)
        guard availableWidth > 0 else {
            return min(safeChildren, 3)
        }
        let fitting = max(1, Int(((availableWidth + spacing) / (minCardWidth + spacing)).rounded(.down)))
        return max(1, min(safeChildren, min(fitting, 4)))
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.panel-kpi-grid.\(node.id)",
            name: node.title ?? "KPI Grid",
            atomicLevel: .organism,
            kind: .panel
        )
    }

    public var componentBody: some View {
        let children = node.children ?? []
        let count = Self.columnCount(
            forChildCount: children.count,
            availableWidth: containerWidth,
            minCardWidth: 160,
            spacing: theme.space.s2
        )
        let columns = Array(
            repeating: GridItem(.flexible(minimum: 80), spacing: theme.space.s2, alignment: .top),
            count: count
        )
        VStack(alignment: .leading, spacing: theme.space.s2) {
            if let title = node.title, !title.isEmpty {
                Text(verbatim: title)
                    .font(theme.font(\.small, weight: .semibold))
                    .foregroundStyle(theme.colors.text100.color)
            }
            LazyVGrid(columns: columns, alignment: .leading, spacing: theme.space.s2) {
                ForEach(children) { child in
                    PolyglotPanelNodeView(
                        node: child,
                        store: store,
                        dispatcher: dispatcher,
                        replyDispatcher: replyDispatcher,
                        blockID: blockID,
                        sourceThreadID: sourceThreadID,
                        registry: registry,
                        onInteract: onInteract,
                        ownerPluginID: ownerPluginID,
                        enforceConfirmForThirdParty: enforceConfirmForThirdParty
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            if newWidth > 0, abs(newWidth - containerWidth) >= 2 {
                containerWidth = newWidth
            }
        }
    }
}

public struct PanelTabsView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    public let node: PolyglotPanelNode
    public let store: PanelProjectionStore
    public let dispatcher: (any PanelCommandDispatching)?
    public let replyDispatcher: (any PanelReplyDispatching)?
    public let blockID: String?
    public let sourceThreadID: String?
    public let registry: PanelNodeRendererRegistry
    public let onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)?
    public let ownerPluginID: String?
    public let enforceConfirmForThirdParty: Bool

    @State private var selectedIndex = 0

    public init(
        node: PolyglotPanelNode,
        store: PanelProjectionStore,
        dispatcher: (any PanelCommandDispatching)? = nil,
        replyDispatcher: (any PanelReplyDispatching)? = nil,
        blockID: String? = nil,
        sourceThreadID: String? = nil,
        registry: PanelNodeRendererRegistry = .shared,
        onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)? = nil,
        ownerPluginID: String? = nil,
        enforceConfirmForThirdParty: Bool = false
    ) {
        self.node = node
        self.store = store
        self.dispatcher = dispatcher
        self.replyDispatcher = replyDispatcher
        self.blockID = blockID
        self.sourceThreadID = sourceThreadID
        self.registry = registry
        self.onInteract = onInteract
        self.ownerPluginID = ownerPluginID
        self.enforceConfirmForThirdParty = enforceConfirmForThirdParty
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.panel-tabs.\(node.id)",
            name: node.title ?? "Tabs",
            atomicLevel: .organism,
            kind: .panel
        )
    }

    public var componentBody: some View {
        let tabs = node.children ?? []
        let clampedIndex = min(max(0, selectedIndex), max(0, tabs.count - 1))
        VStack(alignment: .leading, spacing: theme.space.s2) {
            if !tabs.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: theme.space.s1_5) {
                        ForEach(Array(tabs.enumerated()), id: \.element.id) { index, tab in
                            let isSelected = index == clampedIndex
                            Button {
                                selectedIndex = index
                                onInteract?(node.id, "selectTab", ["tabID": .string(tab.id)])
                            } label: {
                                Text(verbatim: tab.title ?? tab.id)
                                    .font(theme.font(\.caption, weight: isSelected ? .semibold : .regular))
                                    .foregroundStyle(isSelected ? theme.colors.accentText.color : theme.colors.text200.color)
                                    .padding(.horizontal, theme.space.s2_5)
                                    .padding(.vertical, theme.space.s1)
                                    .background(
                                        RoundedRectangle(cornerRadius: theme.radius.sm)
                                            .fill(isSelected ? theme.colors.accentSoft.color : theme.colors.bg100.color)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                PolyglotPanelNodeView(
                    node: tabs[clampedIndex],
                    store: store,
                    dispatcher: dispatcher,
                    replyDispatcher: replyDispatcher,
                    blockID: blockID,
                    sourceThreadID: sourceThreadID,
                    registry: registry,
                    onInteract: onInteract,
                    ownerPluginID: ownerPluginID,
                    enforceConfirmForThirdParty: enforceConfirmForThirdParty
                )
            }
        }
    }
}

public struct PanelAccordionView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    public let node: PolyglotPanelNode
    public let store: PanelProjectionStore
    public let dispatcher: (any PanelCommandDispatching)?
    public let replyDispatcher: (any PanelReplyDispatching)?
    public let blockID: String?
    public let sourceThreadID: String?
    public let registry: PanelNodeRendererRegistry
    public let onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)?
    public let ownerPluginID: String?
    public let enforceConfirmForThirdParty: Bool

    @State private var isExpanded: Bool

    public init(
        node: PolyglotPanelNode,
        store: PanelProjectionStore,
        dispatcher: (any PanelCommandDispatching)? = nil,
        replyDispatcher: (any PanelReplyDispatching)? = nil,
        blockID: String? = nil,
        sourceThreadID: String? = nil,
        registry: PanelNodeRendererRegistry = .shared,
        onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)? = nil,
        ownerPluginID: String? = nil,
        enforceConfirmForThirdParty: Bool = false
    ) {
        self.node = node
        self.store = store
        self.dispatcher = dispatcher
        self.replyDispatcher = replyDispatcher
        self.blockID = blockID
        self.sourceThreadID = sourceThreadID
        self.registry = registry
        self.onInteract = onInteract
        self.ownerPluginID = ownerPluginID
        self.enforceConfirmForThirdParty = enforceConfirmForThirdParty
        self._isExpanded = State(initialValue: node.props?["expanded"]?.boolValue ?? false)
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.panel-accordion.\(node.id)",
            name: node.title ?? "Accordion",
            atomicLevel: .molecule,
            kind: .panel
        )
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s2) {
            Button {
                withAnimation(theme.animation(\.fast, reduceMotion: reduceMotion)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: theme.space.s1_5) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(theme.font(\.axis, weight: .semibold))
                        .foregroundStyle(theme.colors.text300.color)
                    Text(verbatim: node.title ?? node.id)
                        .font(theme.font(\.small, weight: .medium))
                        .foregroundStyle(theme.colors.text100.color)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                VStack(alignment: .leading, spacing: theme.space.s2) {
                    ForEach(node.children ?? []) { child in
                        PolyglotPanelNodeView(
                            node: child,
                            store: store,
                            dispatcher: dispatcher,
                            replyDispatcher: replyDispatcher,
                            blockID: blockID,
                            sourceThreadID: sourceThreadID,
                            registry: registry,
                            onInteract: onInteract,
                            ownerPluginID: ownerPluginID,
                            enforceConfirmForThirdParty: enforceConfirmForThirdParty
                        )
                    }
                }
                .padding(.leading, theme.space.s3)
            }
        }
        .padding(theme.space.s2_5)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.sm)
                .fill(theme.colors.bg100.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.sm)
                .stroke(theme.colors.line200.color, lineWidth: 1)
        )
    }
}

public struct PanelCalloutView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    public let node: PolyglotPanelNode
    public let store: PanelProjectionStore
    public let onTriggerCommand: ((PanelCommandTrigger, [String: PolyglotJSONValue]) -> Void)?

    public init(
        node: PolyglotPanelNode,
        store: PanelProjectionStore,
        onTriggerCommand: ((PanelCommandTrigger, [String: PolyglotJSONValue]) -> Void)? = nil
    ) {
        self.node = node
        self.store = store
        self.onTriggerCommand = onTriggerCommand
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.panel-callout.\(node.id)",
            name: node.title ?? "Callout",
            atomicLevel: .molecule,
            kind: .surface
        )
    }

    public var componentBody: some View {
        let tone = node.tone ?? .neutral
        let accent = tone.color(in: theme)
        let message = node.binding.map { store.resolveText($0, default: node.text ?? "") } ?? (node.text ?? "")

        HStack(alignment: .top, spacing: theme.space.s2) {
            RoundedRectangle(cornerRadius: theme.radius.xs)
                .fill(accent)
                .frame(width: 3)
            VStack(alignment: .leading, spacing: theme.space.s1) {
                if let title = node.title, !title.isEmpty {
                    Text(verbatim: title)
                        .font(theme.font(\.small, weight: .semibold))
                        .foregroundStyle(theme.colors.text100.color)
                }
                if !message.isEmpty {
                    Text(verbatim: message)
                        .font(theme.font(\.small))
                        .foregroundStyle(theme.colors.text200.color)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let command = node.command, let actionLabel = node.props?["actionLabel"]?.stringValue, !actionLabel.isEmpty {
                    Button(actionLabel) {
                        onTriggerCommand?(command, ["nodeID": .string(node.id)])
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(theme.space.s2_5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .fill(theme.colors.bg100.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .stroke(theme.colors.line200.color, lineWidth: 1)
        )
    }
}

public struct PanelTimelineView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    public let node: PolyglotPanelNode

    private struct Item: Identifiable {
        let id: String
        let title: String
        let detail: String?
        let tone: PolyglotTone
    }

    public init(node: PolyglotPanelNode) {
        self.node = node
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.panel-timeline.\(node.id)",
            name: node.title ?? "Timeline",
            atomicLevel: .organism,
            kind: .surface
        )
    }

    private var items: [Item] {
        let raw = node.props?["items"]?.arrayValue ?? []
        return raw.enumerated().compactMap { index, entry in
            guard let obj = entry.objectValue else { return nil }
            let title = obj["title"]?.displayString ?? "Step \(index + 1)"
            let detail = obj["detail"]?.stringValue
            let tone = obj["tone"]?.stringValue.flatMap(PolyglotTone.parse) ?? .neutral
            return Item(id: "\(index)-\(title)", title: title, detail: detail, tone: tone)
        }
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s2) {
            if let title = node.title, !title.isEmpty {
                Text(verbatim: title)
                    .font(theme.font(\.small, weight: .semibold))
                    .foregroundStyle(theme.colors.text100.color)
            }
            VStack(alignment: .leading, spacing: theme.space.s1_5) {
                ForEach(items) { item in
                    HStack(alignment: .firstTextBaseline, spacing: theme.space.s2) {
                        Circle()
                            .fill(item.tone.color(in: theme))
                            .frame(width: 7, height: 7)
                        VStack(alignment: .leading, spacing: theme.space.s0_5) {
                            Text(verbatim: item.title)
                                .font(theme.font(\.small, weight: .medium))
                                .foregroundStyle(theme.colors.text100.color)
                            if let detail = item.detail, !detail.isEmpty {
                                Text(verbatim: detail)
                                    .font(theme.font(\.caption))
                                    .foregroundStyle(theme.colors.text300.color)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .padding(theme.space.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .fill(theme.colors.bg100.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .stroke(theme.colors.line200.color, lineWidth: 1)
        )
    }
}

public struct PanelActionBarView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    public let node: PolyglotPanelNode
    public let ownerPluginID: String?
    public let enforceConfirmForThirdParty: Bool
    public let onTriggerCommand: ((PanelCommandTrigger, [String: PolyglotJSONValue]) -> Void)?
    public let onDispatchAsync: (@MainActor (PanelCommandTrigger, [String: PolyglotJSONValue], String?) async -> PanelCommandExecutionResult?)?
    public let onDispatchReply: (@MainActor (String, String, [String: PolyglotJSONValue], String?) async -> PanelReplyDeliveryResult?)?
    public let onCancelConfirmation: (@MainActor (String) -> Void)?
    public let onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)?

    @State private var lastCommandResult: PanelCommandExecutionResult?
    @State private var pendingConfirmation: PanelPendingConfirmationState?

    private struct ActionItem: Identifiable {
        let id: String
        let label: String
        let isPrimary: Bool
        let commandID: String?
        let replyActionID: String?
        let replySummary: String?
        let safety: PanelCommandSafety?
        let arguments: [String: PolyglotJSONValue]
    }

    public init(
        node: PolyglotPanelNode,
        ownerPluginID: String? = nil,
        enforceConfirmForThirdParty: Bool = false,
        onTriggerCommand: ((PanelCommandTrigger, [String: PolyglotJSONValue]) -> Void)? = nil,
        onDispatchAsync: (@MainActor (PanelCommandTrigger, [String: PolyglotJSONValue], String?) async -> PanelCommandExecutionResult?)? = nil,
        onDispatchReply: (@MainActor (String, String, [String: PolyglotJSONValue], String?) async -> PanelReplyDeliveryResult?)? = nil,
        onCancelConfirmation: (@MainActor (String) -> Void)? = nil,
        onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)? = nil
    ) {
        self.node = node
        self.ownerPluginID = ownerPluginID
        self.enforceConfirmForThirdParty = enforceConfirmForThirdParty
        self.onTriggerCommand = onTriggerCommand
        self.onDispatchAsync = onDispatchAsync
        self.onDispatchReply = onDispatchReply
        self.onCancelConfirmation = onCancelConfirmation
        self.onInteract = onInteract
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.panel-action-bar.\(node.id)",
            name: node.title ?? "Action Bar",
            atomicLevel: .molecule,
            kind: .control
        )
    }

    private var actions: [ActionItem] {
        let raw = node.props?["actions"]?.arrayValue ?? []
        var sawPrimary = false
        return raw.enumerated().compactMap { index, entry in
            guard let obj = entry.objectValue else { return nil }
            let id = obj["id"]?.stringValue ?? "action-\(index)"
            let label = obj["label"]?.stringValue ?? id
            // Anti-AI-Slop CTA discipline: at most 1 primary CTA per action bar.
            let requestedPrimary = obj["primary"]?.boolValue ?? false
            let isPrimary = requestedPrimary && !sawPrimary
            if isPrimary { sawPrimary = true }
            let args = obj["arguments"]?.objectValue ?? [:]
            let safety = obj["safety"]?.stringValue.flatMap(PanelCommandSafety.init(rawValue:))
            return ActionItem(
                id: id,
                label: label,
                isPrimary: isPrimary,
                commandID: obj["commandID"]?.stringValue,
                replyActionID: obj["replyActionID"]?.stringValue,
                replySummary: obj["replySummary"]?.stringValue,
                safety: safety,
                arguments: args
            )
        }
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s1_5) {
            FlowLayout(spacing: theme.space.s2) {
                ForEach(actions) { action in
                    Button(action.label) { invoke(action) }
                        .buttonStyle(.workshop(action.isPrimary ? .primary : .default, size: .small))
                }
            }

            if lastCommandResult != nil || pendingConfirmation != nil {
                PanelCommandFeedbackBar(
                    nodeID: node.id,
                    result: lastCommandResult,
                    pendingConfirmation: pendingConfirmation,
                    onConfirm: { confirmPending() },
                    onCancel: {
                        if let token = pendingConfirmation?.token {
                            onCancelConfirmation?(token)
                        }
                        pendingConfirmation = nil
                        lastCommandResult = nil
                    }
                )
            }
        }
    }

    private func invoke(_ action: ActionItem) {
        onInteract?(node.id, "action", ["actionID": .string(action.id)])
        if let replyActionID = action.replyActionID, !replyActionID.isEmpty, let onDispatchReply {
            let summary = action.replySummary ?? action.label
            Task { @MainActor in
                if let replyResult = await onDispatchReply(replyActionID, action.label, action.arguments, summary) {
                    lastCommandResult = Self.commandFeedback(from: replyResult, actionID: replyActionID)
                    pendingConfirmation = nil
                }
            }
            return
        }
        guard let commandID = action.commandID, !commandID.isEmpty else { return }
        let resolvedPluginID: String
        if let ownerPluginID, !ownerPluginID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            resolvedPluginID = ownerPluginID
        } else {
            resolvedPluginID = node.command?.pluginID ?? "helms.assistant"
        }
        let safety: PanelCommandSafety = enforceConfirmForThirdParty
            ? .confirmRequired
            : (action.safety ?? node.command?.safety ?? .standard)
        let trigger = PanelCommandTrigger(
            commandID: commandID,
            pluginID: resolvedPluginID,
            surfaceID: node.command?.surfaceID ?? node.id,
            safety: safety
        )
        var mergedArgs = action.arguments
        if mergedArgs["actionID"] == nil {
            mergedArgs["actionID"] = .string(action.id)
        }
        if let onDispatchAsync {
            Task { @MainActor in
                if let result = await onDispatchAsync(trigger, mergedArgs, nil) {
                    applyResult(result, trigger: trigger, arguments: mergedArgs)
                }
            }
        } else {
            onTriggerCommand?(trigger, mergedArgs)
        }
    }

    private func applyResult(
        _ result: PanelCommandExecutionResult,
        trigger: PanelCommandTrigger,
        arguments: [String: PolyglotJSONValue]
    ) {
        lastCommandResult = result
        if result.status == .confirmationRequired {
            pendingConfirmation = PanelPendingConfirmationState(
                trigger: trigger,
                arguments: arguments,
                token: result.confirmationToken,
                prompt: result.message
            )
        } else {
            pendingConfirmation = nil
        }
    }

    private func confirmPending() {
        guard let pending = pendingConfirmation, let onDispatchAsync else { return }
        pendingConfirmation = nil
        Task { @MainActor in
            if let result = await onDispatchAsync(pending.trigger, pending.arguments, pending.token) {
                applyResult(result, trigger: pending.trigger, arguments: pending.arguments)
            }
        }
    }

    private static func commandFeedback(
        from replyResult: PanelReplyDeliveryResult,
        actionID: String
    ) -> PanelCommandExecutionResult {
        let status: PanelCommandExecutionStatus = switch replyResult.status {
        case .sent: .executed
        case .queued: .queued
        case .refused: .denied
        case .unavailable: .failed
        }
        return PanelCommandExecutionResult(
            correlationID: replyResult.correlationID,
            commandID: actionID,
            status: status,
            message: replyResult.message
        )
    }
}

private struct DataTablePropsBox: Decodable {
    let columns: [PanelDataTableColumnSpec]?
    let rows: [PanelDataTableRowData]?
}

private struct DiffPropsBox: Decodable {
    let filePath: String?
    let leftLabel: String?
    let rightLabel: String?
    let hunks: [PanelDiffHunk]?
}

private struct FormPropsBox: Decodable {
    let submitLabel: String?
    let cancelLabel: String?
    let fields: [PanelFormFieldSpec]?
}

private struct StreamLogPropsBox: Decodable {
    let runID: String?
    let followTail: Bool?
    let maxVisibleLines: Int?
    let entries: [PanelStreamLogEntry]?
}

// MARK: - 4-Theme Previews (Helms Default, Helms Light, Helms Dark, Ink Studio)

#if DEBUG
private enum PolyglotPreviewSample {
    static let metric = PanelMetricCardModel(
        label: "P95 Latency",
        value: "42 ms",
        delta: "-6%",
        trend: .down,
        tone: .success,
        categoryTag: "Runtime",
        detail: "Environment: staging"
    )
}

#Preview("Helms Default") {
    PanelMetricCardView(nodeID: "preview", model: PolyglotPreviewSample.metric, store: PanelProjectionStore())
        .frame(width: 320)
        .padding()
        .environment(\.workshopTheme, .helms)
}

#Preview("Helms Light") {
    PanelMetricCardView(nodeID: "preview", model: PolyglotPreviewSample.metric, store: PanelProjectionStore())
        .frame(width: 320)
        .padding()
        .environment(\.workshopTheme, .helmsLight)
}

#Preview("Helms Dark") {
    PanelMetricCardView(nodeID: "preview", model: PolyglotPreviewSample.metric, store: PanelProjectionStore())
        .frame(width: 320)
        .padding()
        .environment(\.workshopTheme, .helmsDark)
}

#Preview("Ink Studio") {
    PanelMetricCardView(nodeID: "preview", model: PolyglotPreviewSample.metric, store: PanelProjectionStore())
        .frame(width: 320)
        .padding()
        .environment(\.workshopTheme, .ink)
}
#endif
