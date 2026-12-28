import Foundation
import SwiftUI
import WorkshopContracts
import WorkshopTheme
import WorkshopUI

/// Wire contract identifiers for `ade/panel@0.4` (canonical `@helms-ai/panel@0.4`) and legacy versions.
public enum PolyglotPanelContractID {
    public static let canonical = "@helms-ai/panel@0.4"
    public static let legacyAlias = "ade/panel@0.4"
    public static let supportedLegacy: Set<String> = [
        "ade/panel@0.1",
        "ade/panel@0.2",
        "ade/panel@0.3",
    ]
    public static let supportedV4: Set<String> = [canonical, legacyAlias]

    public static func isSupported(_ id: String) -> Bool {
        supportedV4.contains(id) || supportedLegacy.contains(id)
    }

    public static func isV4(_ id: String) -> Bool {
        supportedV4.contains(id)
    }
}

/// Strictly typed, `Sendable`, `Equatable`, `Hashable`, `Codable` recursive JSON value (zero `Any`).
public enum PolyglotJSONValue: Sendable, Equatable, Hashable, Codable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case array([PolyglotJSONValue])
    case object([String: PolyglotJSONValue])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int.self) {
            self = .int(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([PolyglotJSONValue].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: PolyglotJSONValue].self) {
            self = .object(value)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported JSON value"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var intValue: Int? {
        if case .int(let value) = self { return value }
        if case .double(let value) = self { return Int(value) }
        return nil
    }

    public var doubleValue: Double? {
        if case .double(let value) = self { return value }
        if case .int(let value) = self { return Double(value) }
        return nil
    }

    public var boolValue: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    public var arrayValue: [PolyglotJSONValue]? {
        if case .array(let value) = self { return value }
        return nil
    }

    public var objectValue: [String: PolyglotJSONValue]? {
        if case .object(let value) = self { return value }
        return nil
    }

    public var displayString: String {
        switch self {
        case .string(let value): return value
        case .int(let value): return String(value)
        case .double(let value): return String(value)
        case .bool(let value): return value ? "true" : "false"
        case .null: return ""
        case .array(let values): return "\(values.count) items"
        case .object(let map): return "\(map.count) fields"
        }
    }

    /// Evaluates a simple `$.a.b` JSON path against this value.
    public func resolve(jsonPath: String) -> PolyglotJSONValue? {
        let trimmed = jsonPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed == "$" || trimmed.hasPrefix("$.") else { return nil }
        if trimmed == "$" { return self }
        let segments = trimmed.dropFirst(2).split(separator: ".").map(String.init)
        var current: PolyglotJSONValue = self
        for segment in segments {
            switch current {
            case .object(let dict):
                guard let next = dict[segment] else { return nil }
                current = next
            case .array(let arr):
                guard let idx = Int(segment), idx >= 0, idx < arr.count else { return nil }
                current = arr[idx]
            default:
                return nil
            }
        }
        return current
    }
}

public enum PolyglotTone: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case primary, secondary, accent, success, warning, danger, neutral

    /// Parses canonical `PolyglotTone` raw values as well as common LLM/OpenUI tone aliases.
    public static func parse(_ raw: String) -> PolyglotTone? {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let canonical = PolyglotTone(rawValue: normalized) {
            return canonical
        }
        switch normalized {
        case "ok", "green", "pass", "passed", "healthy":
            return .success
        case "warn", "amber", "yellow", "caution":
            return .warning
        case "info", "blue", "running", "active":
            return .accent
        case "error", "fail", "failed", "red", "critical":
            return .danger
        case "muted", "gray", "grey", "subtle", "default":
            return .neutral
        default:
            return nil
        }
    }

    public func color(in theme: ThemeTokens) -> Color {
        switch self {
        case .primary: theme.colors.text100.color
        case .secondary: theme.colors.text200.color
        case .accent: theme.colors.accentText.color
        case .success: theme.colors.success.color
        case .warning: theme.colors.warning.color
        case .danger: theme.colors.rose.color
        case .neutral: theme.colors.text200.color
        }
    }

    public var tagTone: TagTone {
        switch self {
        case .danger: .danger
        case .warning: .warning
        case .success: .success
        case .accent: .accent
        case .primary, .secondary, .neutral: .neutral
        }
    }
}

public enum PanelProjectionScope: String, Sendable, Equatable, Codable {
    case global, project, worktree, session
}

public struct PanelProjectionBinding: Sendable, Equatable, Codable, Hashable {
    public let projectionKey: String
    public let scope: PanelProjectionScope
    public let jsonPath: String
    public let fallbackText: String?
    public let debounceMs: Int?

    public init(
        projectionKey: String,
        scope: PanelProjectionScope = .project,
        jsonPath: String = "$",
        fallbackText: String? = nil,
        debounceMs: Int? = nil
    ) {
        self.projectionKey = projectionKey
        self.scope = scope
        self.jsonPath = jsonPath
        self.fallbackText = fallbackText
        self.debounceMs = debounceMs
    }
}

public struct PanelProjectionPatch: Sendable, Equatable, Codable {
    public let projectionKey: String
    public let revision: Int
    public let value: [String: PolyglotJSONValue]

    public init(projectionKey: String, revision: Int, value: [String: PolyglotJSONValue]) {
        self.projectionKey = projectionKey
        self.revision = revision
        self.value = value
    }
}

public enum PanelCommandSafety: String, Sendable, Equatable, Hashable, Codable {
    case readOnly
    case standard
    case confirmRequired
}

public struct PanelCommandTrigger: Sendable, Equatable, Hashable, Codable {
    public let commandID: String
    public let pluginID: String
    public let surfaceID: String
    public let safety: PanelCommandSafety
    public let staticArguments: [String: PolyglotJSONValue]?
    public let expectedRevision: Int?

    public init(
        commandID: String,
        pluginID: String,
        surfaceID: String,
        safety: PanelCommandSafety = .standard,
        staticArguments: [String: PolyglotJSONValue]? = nil,
        expectedRevision: Int? = nil
    ) {
        self.commandID = commandID
        self.pluginID = pluginID
        self.surfaceID = surfaceID
        self.safety = safety
        self.staticArguments = staticArguments
        self.expectedRevision = expectedRevision
    }
}

public enum PanelCommandExecutionStatus: String, Sendable, Equatable, Codable {
    case queued
    case confirmationRequired
    case denied
    case executed
    case failed
}

public struct PanelCommandInvocationEnvelope: Sendable, Equatable, Codable {
    public let correlationID: String
    public let commandID: String
    public let pluginID: String
    public let surfaceID: String
    public let safety: PanelCommandSafety
    public let arguments: [String: PolyglotJSONValue]
    public let approvedByUser: Bool
    public let confirmationToken: String?

    public init(
        correlationID: String,
        commandID: String,
        pluginID: String,
        surfaceID: String,
        safety: PanelCommandSafety,
        arguments: [String: PolyglotJSONValue] = [:],
        approvedByUser: Bool = false,
        confirmationToken: String? = nil
    ) {
        self.correlationID = correlationID
        self.commandID = commandID
        self.pluginID = pluginID
        self.surfaceID = surfaceID
        self.safety = safety
        self.arguments = arguments
        self.approvedByUser = approvedByUser
        self.confirmationToken = confirmationToken
    }
}

public struct PanelCommandExecutionResult: Sendable, Equatable, Codable {
    public let correlationID: String
    public let commandID: String
    public let status: PanelCommandExecutionStatus
    public let message: String
    public let projectionPatches: [PanelProjectionPatch]?
    public let confirmationToken: String?

    public init(
        correlationID: String,
        commandID: String,
        status: PanelCommandExecutionStatus,
        message: String,
        projectionPatches: [PanelProjectionPatch]? = nil,
        confirmationToken: String? = nil
    ) {
        self.correlationID = correlationID
        self.commandID = commandID
        self.status = status
        self.message = message
        self.projectionPatches = projectionPatches
        self.confirmationToken = confirmationToken
    }
}

// MARK: - v0.4 Declarative Component Models

public enum PanelColumnAlignment: String, Sendable, Equatable, Codable {
    case leading, center, trailing

    public var horizontalAlignment: HorizontalAlignment {
        switch self {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }
}

public struct PanelDataTableColumnSpec: Identifiable, Sendable, Equatable, Codable {
    public let id: String
    public let title: String
    public let minWidth: Int
    public let priority: Int
    public let sortable: Bool
    public let alignment: PanelColumnAlignment?

    public init(
        id: String,
        title: String,
        minWidth: Int = 120,
        priority: Int = 1,
        sortable: Bool = false,
        alignment: PanelColumnAlignment? = .leading
    ) {
        self.id = id
        self.title = title
        self.minWidth = minWidth
        self.priority = priority
        self.sortable = sortable
        self.alignment = alignment
    }
}

public struct PanelDataTableRowData: Identifiable, Sendable, Equatable, Codable {
    public let id: String
    public let cells: [String: PolyglotJSONValue]
    public let statusLabel: String?
    public let statusTone: PolyglotTone?
    public let categoryTag: String?

    public init(
        id: String,
        cells: [String: PolyglotJSONValue],
        statusLabel: String? = nil,
        statusTone: PolyglotTone? = nil,
        categoryTag: String? = nil
    ) {
        self.id = id
        self.cells = cells
        self.statusLabel = statusLabel
        self.statusTone = statusTone
        self.categoryTag = categoryTag
    }
}

public struct PanelDataTableModel: Sendable, Equatable, Codable {
    public let title: String?
    public let columns: [PanelDataTableColumnSpec]
    public let rows: [PanelDataTableRowData]
    public let selectedRowID: String?
    public let sortColumnID: String?
    public let sortDirection: String?
    public let emptyTitle: String?
    public let emptyMessage: String?

    public init(
        title: String? = nil,
        columns: [PanelDataTableColumnSpec],
        rows: [PanelDataTableRowData],
        selectedRowID: String? = nil,
        sortColumnID: String? = nil,
        sortDirection: String? = nil,
        emptyTitle: String? = nil,
        emptyMessage: String? = nil
    ) {
        self.title = title
        self.columns = columns
        self.rows = rows
        self.selectedRowID = selectedRowID
        self.sortColumnID = sortColumnID
        self.sortDirection = sortDirection
        self.emptyTitle = emptyTitle
        self.emptyMessage = emptyMessage
    }
}

public enum PanelSplitOrientation: String, Sendable, Equatable, Codable {
    case horizontal, vertical
}

public struct PanelSplitPaneModel: Sendable, Equatable, Codable {
    public let orientation: PanelSplitOrientation
    public let secondaryWidth: Double
    public let minSecondaryWidth: Double
    public let maxSecondaryWidth: Double
    public let mainMinWidth: Double
    public let collapsible: Bool

    public init(
        orientation: PanelSplitOrientation = .horizontal,
        secondaryWidth: Double = 320,
        minSecondaryWidth: Double = 240,
        maxSecondaryWidth: Double = 520,
        mainMinWidth: Double = 480,
        collapsible: Bool = true
    ) {
        self.orientation = orientation
        self.secondaryWidth = secondaryWidth
        self.minSecondaryWidth = minSecondaryWidth
        self.maxSecondaryWidth = maxSecondaryWidth
        self.mainMinWidth = max(mainMinWidth, 240)
        self.collapsible = collapsible
    }
}

public enum PanelDiffLineKind: String, Sendable, Equatable, Codable {
    case context, added, removed
}

public struct PanelDiffLine: Identifiable, Sendable, Equatable, Codable {
    public let id: String
    public let kind: PanelDiffLineKind
    public let oldLine: Int?
    public let newLine: Int?
    public let text: String

    public init(
        id: String? = nil,
        kind: PanelDiffLineKind,
        oldLine: Int? = nil,
        newLine: Int? = nil,
        text: String
    ) {
        self.id = id ?? "\(kind.rawValue)-\(oldLine ?? 0)-\(newLine ?? 0)-\(text.prefix(24))"
        self.kind = kind
        self.oldLine = oldLine
        self.newLine = newLine
        self.text = text
    }

    private enum CodingKeys: String, CodingKey {
        case kind, oldLine, newLine, text
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(PanelDiffLineKind.self, forKey: .kind)
        let oldLine = try container.decodeIfPresent(Int.self, forKey: .oldLine)
        let newLine = try container.decodeIfPresent(Int.self, forKey: .newLine)
        let text = try container.decode(String.self, forKey: .text)
        self.init(kind: kind, oldLine: oldLine, newLine: newLine, text: text)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encodeIfPresent(oldLine, forKey: .oldLine)
        try container.encodeIfPresent(newLine, forKey: .newLine)
        try container.encode(text, forKey: .text)
    }
}

public struct PanelDiffHunk: Identifiable, Sendable, Equatable, Codable {
    public var id: String { header }
    public let header: String
    public let lines: [PanelDiffLine]

    public init(header: String, lines: [PanelDiffLine]) {
        self.header = header
        self.lines = lines
    }
}

public struct PanelDiffViewModel: Sendable, Equatable, Codable {
    public let title: String?
    public let filePath: String
    public let leftLabel: String?
    public let rightLabel: String?
    public let hunks: [PanelDiffHunk]

    public init(
        title: String? = nil,
        filePath: String,
        leftLabel: String? = nil,
        rightLabel: String? = nil,
        hunks: [PanelDiffHunk]
    ) {
        self.title = title
        self.filePath = filePath
        self.leftLabel = leftLabel
        self.rightLabel = rightLabel
        self.hunks = hunks
    }
}

public enum PanelFormFieldKind: String, Sendable, Equatable, Codable {
    case text, select, toggle
}

public struct PanelFormOption: Identifiable, Sendable, Equatable, Codable {
    public let id: String
    public let label: String

    public init(id: String, label: String) {
        self.id = id
        self.label = label
    }
}

public struct PanelFormFieldSpec: Identifiable, Sendable, Equatable, Codable {
    public static let maxPlaceholderLength = 40

    public let id: String
    public let label: String
    public let kind: PanelFormFieldKind
    public let value: String?
    public let boolValue: Bool?
    public let placeholder: String?
    public let required: Bool
    public let hint: String?
    public let validationPattern: String?
    public let validationMessage: String?
    public let error: String?
    public let options: [PanelFormOption]?

    public init(
        id: String,
        label: String,
        kind: PanelFormFieldKind,
        value: String? = nil,
        boolValue: Bool? = nil,
        placeholder: String? = nil,
        required: Bool = false,
        hint: String? = nil,
        validationPattern: String? = nil,
        validationMessage: String? = nil,
        error: String? = nil,
        options: [PanelFormOption]? = nil
    ) {
        self.id = id
        self.label = label
        self.kind = kind
        self.value = value
        self.boolValue = boolValue
        self.placeholder = placeholder
        self.required = required
        self.hint = hint
        self.validationPattern = validationPattern
        self.validationMessage = validationMessage
        self.error = error
        self.options = options
    }
}

public struct PanelFormModel: Sendable, Equatable, Codable {
    public let title: String?
    public let submitLabel: String
    public let cancelLabel: String?
    public let fields: [PanelFormFieldSpec]

    public init(
        title: String? = nil,
        submitLabel: String = "Submit",
        cancelLabel: String? = nil,
        fields: [PanelFormFieldSpec]
    ) {
        self.title = title
        self.submitLabel = submitLabel
        self.cancelLabel = cancelLabel
        self.fields = fields
    }
}

public enum PanelFormValidator {
    /// Returns field-id -> error message map. Empty map means valid.
    public static func validate(
        fields: [PanelFormFieldSpec],
        textValues: [String: String],
        boolValues: [String: Bool]
    ) -> [String: String] {
        var errors: [String: String] = [:]
        for field in fields {
            if let explicitError = field.error, !explicitError.trimmingCharacters(in: .whitespaces).isEmpty {
                errors[field.id] = explicitError
                continue
            }
            switch field.kind {
            case .text, .select:
                let current = (textValues[field.id] ?? field.value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if field.required && current.isEmpty {
                    errors[field.id] = "\(field.label) is required."
                    continue
                }
                if let pattern = field.validationPattern, !pattern.isEmpty, !current.isEmpty {
                    if current.range(of: pattern, options: .regularExpression) == nil {
                        errors[field.id] = field.validationMessage ?? "\(field.label) format is invalid."
                    }
                }
                if field.kind == .select, let options = field.options, !options.isEmpty, !current.isEmpty {
                    if !options.contains(where: { $0.id == current }) {
                        errors[field.id] = "\(field.label) selection is unavailable."
                    }
                }
            case .toggle:
                if field.required && !(boolValues[field.id] ?? field.boolValue ?? false) {
                    errors[field.id] = "\(field.label) must be enabled."
                }
            }
        }
        return errors
    }
}

public enum PanelMetricTrend: String, Sendable, Equatable, Codable {
    case up, down, flat

    public var symbol: String {
        switch self {
        case .up: "arrow.up.right"
        case .down: "arrow.down.right"
        case .flat: "minus"
        }
    }
}

public struct PanelMetricCardModel: Sendable, Equatable, Codable {
    public let label: String
    public let value: String
    public let delta: String?
    public let trend: PanelMetricTrend?
    public let tone: PolyglotTone
    public let categoryTag: String?
    public let detail: String?
    public let actionLabel: String?

    public init(
        label: String,
        value: String,
        delta: String? = nil,
        trend: PanelMetricTrend? = nil,
        tone: PolyglotTone = .neutral,
        categoryTag: String? = nil,
        detail: String? = nil,
        actionLabel: String? = nil
    ) {
        self.label = label
        self.value = value
        self.delta = delta
        self.trend = trend
        self.tone = tone
        self.categoryTag = categoryTag
        self.detail = detail
        self.actionLabel = actionLabel
    }
}

public enum PanelStreamLogLevel: String, Sendable, Equatable, Codable {
    case debug, info, warn, error

    public func color(in theme: ThemeTokens) -> Color {
        switch self {
        case .debug: theme.colors.text300.color
        case .info: theme.colors.text100.color
        case .warn: theme.colors.warning.color
        case .error: theme.colors.rose.color
        }
    }
}

public struct PanelStreamLogEntry: Identifiable, Sendable, Equatable, Codable {
    public var id: Int { seq }
    public let seq: Int
    public let timestamp: String?
    public let level: PanelStreamLogLevel
    public let text: String

    public init(seq: Int, timestamp: String? = nil, level: PanelStreamLogLevel = .info, text: String) {
        self.seq = seq
        self.timestamp = timestamp
        self.level = level
        self.text = text
    }
}

public struct PanelStreamLogModel: Sendable, Equatable, Codable {
    public let title: String?
    public let runID: String
    public let followTail: Bool
    public let maxVisibleLines: Int
    public let entries: [PanelStreamLogEntry]

    public init(
        title: String? = nil,
        runID: String,
        followTail: Bool = true,
        maxVisibleLines: Int = 12,
        entries: [PanelStreamLogEntry]
    ) {
        self.title = title
        self.runID = runID
        self.followTail = followTail
        self.maxVisibleLines = max(1, min(maxVisibleLines, 200))
        self.entries = entries
    }
}

// MARK: - Declarative Panel Tree & Document

/// Open, string-backed component kind for `PolyglotPanelDocument` nodes (replaces closed Swift enum).
/// Plugins may contribute custom component kinds dynamically via `PanelNodeRendererRegistry`.
public struct PolyglotPanelComponentKind: RawRepresentable, Sendable, Equatable, Hashable, Codable, ExpressibleByStringLiteral, CaseIterable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        self.rawValue = value
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.rawValue = try container.decode(String.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    // Core layout & v0.1–v0.3 primitives
    public static let column: Self = "column"
    public static let row: Self = "row"
    public static let section: Self = "section"
    public static let slot: Self = "slot"
    public static let label: Self = "label"
    public static let badge: Self = "badge"
    public static let button: Self = "button"
    public static let toggle: Self = "toggle"
    public static let light: Self = "light"
    public static let choice: Self = "choice"
    public static let confirm: Self = "confirm"
    public static let search: Self = "search"
    public static let person: Self = "person"

    // Declarative v0.4 workbench organisms
    public static let dataTable: Self = "dataTable"
    public static let splitPane: Self = "splitPane"
    public static let diffView: Self = "diffView"
    public static let form: Self = "form"
    public static let metricCard: Self = "metricCard"
    public static let streamLog: Self = "streamLog"

    // Native OpenUI / Generative UI components
    public static let chart: Self = "chart"
    public static let kpiGrid: Self = "kpiGrid"
    public static let tabs: Self = "tabs"
    public static let accordion: Self = "accordion"
    public static let callout: Self = "callout"
    public static let timeline: Self = "timeline"
    public static let actionBar: Self = "actionBar"
    public static let generativeCanvas: Self = "generativeCanvas"

    // Phase 3 full-spectrum native primitives (workflows, hierarchy, code/markdown, workspace-jailed media)
    public static let checklist: Self = "checklist"
    public static let stepper: Self = "stepper"
    public static let keyValue: Self = "keyValue"
    public static let progress: Self = "progress"
    public static let treeView: Self = "treeView"
    public static let kanban: Self = "kanban"
    public static let codeBlock: Self = "codeBlock"
    public static let markdown: Self = "markdown"
    public static let image: Self = "image"
    public static let beforeAfter: Self = "beforeAfter"
    public static let carousel: Self = "carousel"
    public static let documentPreview: Self = "documentPreview"

    public static let allCases: [Self] = [
        .column, .row, .section, .slot,
        .label, .badge, .button, .toggle, .light, .choice, .confirm, .search, .person,
        .dataTable, .splitPane, .diffView, .form, .metricCard, .streamLog,
        .chart, .kpiGrid, .tabs, .accordion, .callout, .timeline, .actionBar, .generativeCanvas,
        .checklist, .stepper, .keyValue, .progress,
        .treeView, .kanban, .codeBlock, .markdown,
        .image, .beforeAfter, .carousel, .documentPreview,
    ]
}

public struct PolyglotPanelNode: Identifiable, Sendable, Equatable, Hashable, Codable {
    public let id: String
    public let kind: PolyglotPanelComponentKind
    public let title: String?
    public let text: String?
    public let tone: PolyglotTone?
    public let binding: PanelProjectionBinding?
    public let command: PanelCommandTrigger?
    public let props: [String: PolyglotJSONValue]?
    public let children: [PolyglotPanelNode]?

    public init(
        id: String,
        kind: PolyglotPanelComponentKind,
        title: String? = nil,
        text: String? = nil,
        tone: PolyglotTone? = nil,
        binding: PanelProjectionBinding? = nil,
        command: PanelCommandTrigger? = nil,
        props: [String: PolyglotJSONValue]? = nil,
        children: [PolyglotPanelNode]? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.text = text
        self.tone = tone
        self.binding = binding
        self.command = command
        self.props = props
        self.children = children
    }

    /// Decodes a strongly typed model from `props` using `JSONEncoder` + `JSONDecoder`.
    public func decodeProps<T: Decodable>(_ type: T.Type) -> T? {
        guard let props else { return nil }
        guard let data = try? JSONEncoder().encode(props) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}

public struct PolyglotPanelDocument: Sendable, Equatable, Hashable, Codable {
    public let contract: String
    public let panelID: String
    public let title: String?
    public let subtitle: String?
    public let revision: Int
    public let root: PolyglotPanelNode
    public let bindings: [PanelProjectionBinding]?
    public let commands: [PanelCommandTrigger]?

    public init(
        contract: String = PolyglotPanelContractID.canonical,
        panelID: String,
        title: String? = nil,
        subtitle: String? = nil,
        revision: Int,
        root: PolyglotPanelNode,
        bindings: [PanelProjectionBinding]? = nil,
        commands: [PanelCommandTrigger]? = nil
    ) {
        self.contract = contract
        self.panelID = panelID
        self.title = title
        self.subtitle = subtitle
        self.revision = revision
        self.root = root
        self.bindings = bindings
        self.commands = commands
    }

    public var validationErrors: [String] {
        var errors: [String] = []
        if !PolyglotPanelContractID.isSupported(contract) {
            errors.append("Unsupported contract: \(contract)")
        }
        if panelID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors.append("panelID must not be empty")
        }
        if revision < 1 {
            errors.append("revision must be >= 1")
        }
        var seenNodeIDs = Set<String>()
        validateNode(root, seenIDs: &seenNodeIDs, errors: &errors)
        return errors
    }

    public var isValid: Bool { validationErrors.isEmpty }

    private func validateNode(
        _ node: PolyglotPanelNode,
        seenIDs: inout Set<String>,
        errors: inout [String]
    ) {
        if node.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors.append("Node ID must not be empty")
        } else if !seenIDs.insert(node.id).inserted {
            errors.append("Duplicate node ID: \(node.id)")
        }
        let v4Kinds: Set<PolyglotPanelComponentKind> = [
            .dataTable, .splitPane, .diffView, .form, .metricCard, .streamLog,
            .chart, .kpiGrid, .tabs, .accordion, .callout, .timeline, .actionBar, .generativeCanvas,
            .checklist, .stepper, .keyValue, .progress,
            .treeView, .kanban, .codeBlock, .markdown,
            .image, .beforeAfter, .carousel, .documentPreview,
        ]
        if v4Kinds.contains(node.kind) && !PolyglotPanelContractID.isV4(contract) {
            errors.append("Node \(node.id) (\(node.kind.rawValue)) requires ade/panel@0.4 or @helms-ai/panel@0.4")
        }
        if node.kind == .form, let fields = node.props?["fields"]?.arrayValue {
            var fieldIDs = Set<String>()
            for fieldVal in fields {
                guard let obj = fieldVal.objectValue else { continue }
                if let fid = obj["id"]?.stringValue, !fieldIDs.insert(fid).inserted {
                    errors.append("Form \(node.id) has duplicate field ID: \(fid)")
                }
                if let placeholder = obj["placeholder"]?.stringValue,
                   placeholder.count > PanelFormFieldSpec.maxPlaceholderLength {
                    errors.append("Form \(node.id) placeholder exceeds \(PanelFormFieldSpec.maxPlaceholderLength) chars")
                }
            }
        }
        if node.kind == .dataTable, let cols = node.props?["columns"]?.arrayValue {
            var colIDs = Set<String>()
            for colVal in cols {
                if let cid = colVal.objectValue?["id"]?.stringValue, !colIDs.insert(cid).inserted {
                    errors.append("DataTable \(node.id) has duplicate column ID: \(cid)")
                }
            }
        }
        for child in node.children ?? [] {
            validateNode(child, seenIDs: &seenIDs, errors: &errors)
        }
    }
}

public struct PolyglotPanelDescriptor: Sendable, Equatable, Codable {
    public let panelID: String
    public let providerID: String
    public let title: String
    public let subtitle: String?
    public let contract: String
    public let supportedComponents: [PolyglotPanelComponentKind]
    public let projectionKeys: [String]
    public let commandIDs: [String]
}
