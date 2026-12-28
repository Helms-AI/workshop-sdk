import AppKit
import Foundation
import SwiftUI
import UIBase
import WorkshopTheme
import WorkshopUI

extension SystemClipboard {
    /// Writes to a Mac pasteboard so `CopyButton` and `StreamingReply` copy actions work inside `WorkshopPanelsV4`.
    @MainActor static func pasteboard(_ pasteboard: NSPasteboard = .general) -> SystemClipboard {
        SystemClipboard { text in
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
        }
    }
}

// MARK: - 1. TreeView (Organism)

/// Recursive file/AST/dependency node rendered by `PanelTreeView`.
public struct PanelTreeItem: Identifiable, Sendable, Equatable, Codable {
    public let id: String
    public let label: String
    public let detail: String?
    public let icon: String?
    public let badge: String?
    public let tone: PolyglotTone?
    public let expanded: Bool
    public let children: [PanelTreeItem]

    public init(
        id: String,
        label: String,
        detail: String? = nil,
        icon: String? = nil,
        badge: String? = nil,
        tone: PolyglotTone? = nil,
        expanded: Bool = false,
        children: [PanelTreeItem] = []
    ) {
        self.id = id
        self.label = label
        self.detail = detail
        self.icon = icon
        self.badge = badge
        self.tone = tone
        self.expanded = expanded
        self.children = children
    }
}

/// Strictly typed model for `PanelTreeView`.
public struct PanelTreeModel: Sendable, Equatable, Codable {
    public let title: String?
    public let items: [PanelTreeItem]
    public let selectedID: String?

    public init(title: String? = nil, items: [PanelTreeItem], selectedID: String? = nil) {
        self.title = title
        self.items = items
        self.selectedID = selectedID
    }

    public static func from(node: PolyglotPanelNode) -> PanelTreeModel {
        let props = node.props ?? [:]
        let rawItems = props["items"]?.arrayValue ?? props["nodes"]?.arrayValue ?? []
        let items = parseItems(rawItems, prefix: "n")
        return PanelTreeModel(
            title: node.title ?? props["title"]?.stringValue,
            items: items,
            selectedID: props["selectedID"]?.stringValue
        )
    }

    private static func parseItems(_ raw: [PolyglotJSONValue], prefix: String) -> [PanelTreeItem] {
        raw.enumerated().compactMap { index, entry in
            if let obj = entry.objectValue {
                let id = obj["id"]?.stringValue ?? "\(prefix)-\(index)"
                let label = obj["label"]?.stringValue ?? obj["name"]?.stringValue ?? id
                let detail = obj["detail"]?.stringValue ?? obj["meta"]?.stringValue
                let icon = obj["icon"]?.stringValue
                let badge = obj["badge"]?.stringValue ?? obj["tag"]?.stringValue
                let tone = obj["tone"]?.stringValue.flatMap(PolyglotTone.parse)
                let expanded = obj["expanded"]?.boolValue ?? false
                let children = parseItems(obj["children"]?.arrayValue ?? [], prefix: id)
                return PanelTreeItem(
                    id: id,
                    label: label,
                    detail: detail,
                    icon: icon,
                    badge: badge,
                    tone: tone,
                    expanded: expanded,
                    children: children
                )
            }
            if let str = entry.stringValue, !str.isEmpty {
                return PanelTreeItem(id: "\(prefix)-\(index)", label: str)
            }
            return nil
        }
    }
}

/// Pure, testable lazy tree flattener supporting expand/collapse and depth limits.
public enum PanelTreeFlattener: Sendable {
    public struct Row: Identifiable, Sendable, Equatable {
        public let id: String
        public let item: PanelTreeItem
        public let depth: Int
        public let hasChildren: Bool
        public let isExpanded: Bool

        public init(id: String, item: PanelTreeItem, depth: Int, hasChildren: Bool, isExpanded: Bool) {
            self.id = id
            self.item = item
            self.depth = depth
            self.hasChildren = hasChildren
            self.isExpanded = isExpanded
        }
    }

    public static func defaultExpandedIDs(in items: [PanelTreeItem]) -> Set<String> {
        var result = Set<String>()
        func visit(_ list: [PanelTreeItem], depth: Int) {
            guard depth < 16 else { return }
            for item in list {
                if item.expanded && !item.children.isEmpty {
                    result.insert(item.id)
                }
                visit(item.children, depth: depth + 1)
            }
        }
        visit(items, depth: 0)
        return result
    }

    public static func flatten(
        _ items: [PanelTreeItem],
        expandedIDs: Set<String>,
        maxDepth: Int = 12
    ) -> [Row] {
        var rows: [Row] = []
        func visit(_ list: [PanelTreeItem], depth: Int) {
            guard depth <= maxDepth else { return }
            for item in list {
                let hasChildren = !item.children.isEmpty
                let isExpanded = hasChildren && expandedIDs.contains(item.id)
                rows.append(Row(
                    id: item.id,
                    item: item,
                    depth: depth,
                    hasChildren: hasChildren,
                    isExpanded: isExpanded
                ))
                if isExpanded {
                    visit(item.children, depth: depth + 1)
                }
            }
        }
        visit(items, depth: 0)
        return rows
    }
}

/// Expandable lazy file/AST/dependency hierarchy with disclosure chevrons (`chevron.down`/`chevron.right`)
/// and exact technical-casing fidelity.
public struct PanelTreeView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let node: PolyglotPanelNode
    public let model: PanelTreeModel
    public let onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)?
    public let onTriggerCommand: ((PanelCommandTrigger, [String: PolyglotJSONValue]) -> Void)?

    @State private var expandedIDs: Set<String>
    @State private var selectedID: String?

    public init(
        node: PolyglotPanelNode,
        onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)? = nil,
        onTriggerCommand: ((PanelCommandTrigger, [String: PolyglotJSONValue]) -> Void)? = nil
    ) {
        self.node = node
        let parsed = PanelTreeModel.from(node: node)
        self.model = parsed
        self.onInteract = onInteract
        self.onTriggerCommand = onTriggerCommand
        self._expandedIDs = State(initialValue: PanelTreeFlattener.defaultExpandedIDs(in: parsed.items))
        self._selectedID = State(initialValue: parsed.selectedID)
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.panel-tree.\(node.id)",
            name: model.title ?? "Tree View",
            atomicLevel: .organism,
            kind: .panel
        )
    }

    public var componentBody: some View {
        let rows = PanelTreeFlattener.flatten(model.items, expandedIDs: expandedIDs)

        VStack(alignment: .leading, spacing: theme.space.s2) {
            if let title = model.title, !title.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: theme.space.s2) {
                    Text(verbatim: title)
                        .font(theme.font(\.small, weight: .semibold))
                        .foregroundStyle(theme.colors.text100.color)
                    Spacer(minLength: theme.space.s1)
                    Text(verbatim: "\(rows.count) shown")
                        .font(theme.font(\.caption))
                        .foregroundStyle(theme.colors.text300.color)
                }
            }

            if rows.isEmpty {
                Text(verbatim: "Empty hierarchy.")
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.colors.text300.color)
            } else {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(rows) { row in
                        treeRowView(row)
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

    private func treeRowView(_ row: PanelTreeFlattener.Row) -> some View {
        let isSelected = selectedID == row.id
        return HStack(spacing: theme.space.s1_5) {
            if row.hasChildren {
                Button {
                    withAnimation(reduceMotion ? nil : theme.animation(\.fast, reduceMotion: false)) {
                        if expandedIDs.contains(row.id) {
                            expandedIDs.remove(row.id)
                        } else {
                            expandedIDs.insert(row.id)
                        }
                    }
                    onInteract?(node.id, "toggleTreeNode", [
                        "itemID": .string(row.id),
                        "expanded": .bool(expandedIDs.contains(row.id)),
                    ])
                } label: {
                    Image(systemName: row.isExpanded ? "chevron.down" : "chevron.right")
                        .font(theme.font(\.axis, weight: .semibold))
                        .foregroundStyle(theme.colors.text300.color)
                        .frame(width: 14, height: 14)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(row.isExpanded ? "Collapse \(row.item.label)" : "Expand \(row.item.label)")
            } else {
                Image(systemName: row.item.icon ?? "doc.text")
                    .font(theme.font(\.axis))
                    .foregroundStyle(theme.colors.text300.color)
                    .frame(width: 14, height: 14)
                    .accessibilityHidden(true)
            }

            Button {
                selectedID = row.id
                onInteract?(node.id, "selectTreeNode", ["itemID": .string(row.id)])
                if let command = node.command {
                    onTriggerCommand?(command, ["itemID": .string(row.id), "label": .string(row.item.label)])
                }
            } label: {
                HStack(spacing: theme.space.s1_5) {
                    Text(verbatim: row.item.label)
                        .font(theme.monospaced(\.caption, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? theme.colors.accentText.color : theme.colors.text100.color)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    if let detail = row.item.detail, !detail.isEmpty {
                        Text(verbatim: detail)
                            .font(theme.font(\.caption))
                            .foregroundStyle(theme.colors.text300.color)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }

                    Spacer(minLength: theme.space.s1)

                    if let badge = row.item.badge, !badge.isEmpty {
                        Tag(badge, tone: (row.item.tone ?? .neutral).tagTone, preserveCase: true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, CGFloat(row.depth) * theme.space.s3)
        .padding(.horizontal, theme.space.s1_5)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.xs)
                .fill(isSelected ? theme.colors.accentSoft.color : .clear)
        )
    }
}

// MARK: - 2. Kanban Board (Organism)

/// Single card inside a `PanelKanbanColumn` (enforces Anti-AI-Slop <= 2 badges per card).
public struct PanelKanbanCard: Identifiable, Sendable, Equatable, Codable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let statusLabel: String?
    public let statusTone: PolyglotTone?
    public let categoryTag: String?
    public let assignee: String?

    public init(
        id: String,
        title: String,
        subtitle: String? = nil,
        statusLabel: String? = nil,
        statusTone: PolyglotTone? = nil,
        categoryTag: String? = nil,
        assignee: String? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.statusLabel = statusLabel
        self.statusTone = statusTone
        self.categoryTag = categoryTag
        self.assignee = assignee
    }

    /// Count of visual badges rendered on this card (guaranteed <= 2).
    public var badgeCount: Int {
        var count = 0
        if let statusLabel, !statusLabel.isEmpty { count += 1 }
        if let categoryTag, !categoryTag.isEmpty { count += 1 }
        return count
    }
}

/// Column inside a `PanelKanbanView`.
public struct PanelKanbanColumn: Identifiable, Sendable, Equatable, Codable {
    public let id: String
    public let title: String
    public let tone: PolyglotTone?
    public let cards: [PanelKanbanCard]

    public init(id: String, title: String, tone: PolyglotTone? = nil, cards: [PanelKanbanCard]) {
        self.id = id
        self.title = title
        self.tone = tone
        self.cards = cards
    }
}

/// Strictly typed model for `PanelKanbanView`.
public struct PanelKanbanModel: Sendable, Equatable, Codable {
    public let title: String?
    public let columns: [PanelKanbanColumn]

    public init(title: String? = nil, columns: [PanelKanbanColumn]) {
        self.title = title
        self.columns = columns
    }

    public static func from(node: PolyglotPanelNode) -> PanelKanbanModel {
        let props = node.props ?? [:]
        let rawColumns = props["columns"]?.arrayValue ?? []
        let columns: [PanelKanbanColumn] = rawColumns.enumerated().compactMap { colIdx, entry in
            guard let obj = entry.objectValue else { return nil }
            let colID = obj["id"]?.stringValue ?? "col-\(colIdx)"
            let colTitle = obj["title"]?.stringValue ?? obj["name"]?.stringValue ?? colID
            let colTone = obj["tone"]?.stringValue.flatMap(PolyglotTone.parse)
            let rawCards = obj["cards"]?.arrayValue ?? obj["items"]?.arrayValue ?? []
            let cards: [PanelKanbanCard] = rawCards.enumerated().compactMap { cardIdx, cardVal in
                if let cObj = cardVal.objectValue {
                    let cid = cObj["id"]?.stringValue ?? "\(colID)-card-\(cardIdx)"
                    let title = cObj["title"]?.stringValue ?? cObj["label"]?.stringValue ?? cid
                    return PanelKanbanCard(
                        id: cid,
                        title: title,
                        subtitle: cObj["subtitle"]?.stringValue ?? cObj["detail"]?.stringValue,
                        statusLabel: cObj["statusLabel"]?.stringValue ?? cObj["status"]?.stringValue,
                        statusTone: (cObj["statusTone"]?.stringValue ?? cObj["tone"]?.stringValue).flatMap(PolyglotTone.parse),
                        categoryTag: cObj["categoryTag"]?.stringValue ?? cObj["tag"]?.stringValue,
                        assignee: cObj["assignee"]?.stringValue ?? cObj["owner"]?.stringValue
                    )
                }
                if let str = cardVal.stringValue, !str.isEmpty {
                    return PanelKanbanCard(id: "\(colID)-card-\(cardIdx)", title: str)
                }
                return nil
            }
            return PanelKanbanColumn(id: colID, title: colTitle, tone: colTone, cards: cards)
        }
        return PanelKanbanModel(
            title: node.title ?? props["title"]?.stringValue,
            columns: columns
        )
    }
}

/// Responsive multi-column Kanban board enforcing <= 2 badges/card and collapsing cleanly
/// to fewer columns on narrow widths without horizontal clipping.
public struct PanelKanbanView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme

    public let node: PolyglotPanelNode
    public let model: PanelKanbanModel
    public let onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)?
    public let onTriggerCommand: ((PanelCommandTrigger, [String: PolyglotJSONValue]) -> Void)?

    @State private var containerWidth: CGFloat = 0
    @State private var selectedCardID: String?

    public init(
        node: PolyglotPanelNode,
        onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)? = nil,
        onTriggerCommand: ((PanelCommandTrigger, [String: PolyglotJSONValue]) -> Void)? = nil
    ) {
        self.node = node
        self.model = PanelKanbanModel.from(node: node)
        self.onInteract = onInteract
        self.onTriggerCommand = onTriggerCommand
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.panel-kanban.\(node.id)",
            name: model.title ?? "Kanban Board",
            atomicLevel: .organism,
            kind: .panel
        )
    }

    nonisolated public static func responsiveColumnCount(
        columnCount: Int,
        availableWidth: CGFloat,
        minColumnWidth: CGFloat = 210,
        spacing: CGFloat = 10
    ) -> Int {
        let safeTotal = max(1, columnCount)
        guard availableWidth > 0 else { return min(safeTotal, 3) }
        let fitting = max(1, Int(((availableWidth + spacing) / (minColumnWidth + spacing)).rounded(.down)))
        return max(1, min(safeTotal, min(fitting, 4)))
    }

    public var componentBody: some View {
        let colCount = Self.responsiveColumnCount(
            columnCount: model.columns.count,
            availableWidth: containerWidth,
            minColumnWidth: 210,
            spacing: theme.space.s2_5
        )
        let gridCols = Array(
            repeating: GridItem(.flexible(minimum: 160), spacing: theme.space.s2_5, alignment: .top),
            count: colCount
        )

        VStack(alignment: .leading, spacing: theme.space.s2) {
            if let title = model.title, !title.isEmpty {
                Text(verbatim: title)
                    .font(theme.font(\.small, weight: .semibold))
                    .foregroundStyle(theme.colors.text100.color)
            }

            if model.columns.isEmpty {
                Text(verbatim: "No board columns.")
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.colors.text300.color)
            } else {
                LazyVGrid(columns: gridCols, alignment: .leading, spacing: theme.space.s2_5) {
                    ForEach(model.columns) { column in
                        kanbanColumnView(column)
                    }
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

    private func kanbanColumnView(_ column: PanelKanbanColumn) -> some View {
        VStack(alignment: .leading, spacing: theme.space.s2) {
            HStack(spacing: theme.space.s1_5) {
                Circle()
                    .fill((column.tone ?? .neutral).color(in: theme))
                    .frame(width: 7, height: 7)
                Text(verbatim: column.title)
                    .font(theme.font(\.caption, weight: .semibold))
                    .foregroundStyle(theme.colors.text100.color)
                    .lineLimit(1)
                Spacer(minLength: theme.space.s1)
                Text(verbatim: "\(column.cards.count)")
                    .font(theme.monospaced(\.axis))
                    .foregroundStyle(theme.colors.text300.color)
            }

            if column.cards.isEmpty {
                Text(verbatim: "No items")
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.colors.text300.color)
                    .padding(.vertical, theme.space.s1_5)
            } else {
                VStack(alignment: .leading, spacing: theme.space.s1_5) {
                    ForEach(column.cards) { card in
                        kanbanCardView(card, columnID: column.id)
                    }
                }
            }
        }
        .padding(theme.space.s2_5)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .fill(theme.colors.bg100.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .stroke(theme.colors.line200.color, lineWidth: 1)
        )
    }

    private func kanbanCardView(_ card: PanelKanbanCard, columnID: String) -> some View {
        let isSelected = selectedCardID == card.id
        return Button {
            selectedCardID = card.id
            let args: [String: PolyglotJSONValue] = [
                "cardID": .string(card.id),
                "columnID": .string(columnID),
            ]
            onInteract?(node.id, "selectKanbanCard", args)
            if let command = node.command {
                onTriggerCommand?(command, args)
            }
        } label: {
            VStack(alignment: .leading, spacing: theme.space.s1) {
                Text(verbatim: card.title)
                    .font(theme.font(\.small, weight: .medium))
                    .foregroundStyle(theme.colors.text100.color)
                    .fixedSize(horizontal: false, vertical: true)

                if let subtitle = card.subtitle, !subtitle.isEmpty {
                    Text(verbatim: subtitle)
                        .font(theme.font(\.caption))
                        .foregroundStyle(theme.colors.text200.color)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                // Anti-AI-Slop strict badge cap: at most 1 status indicator + 1 category tag.
                if card.badgeCount > 0 {
                    HStack(spacing: theme.space.s1_5) {
                        if let statusLabel = card.statusLabel, !statusLabel.isEmpty {
                            Tag(statusLabel, tone: (card.statusTone ?? .neutral).tagTone, preserveCase: true)
                        }
                        if let categoryTag = card.categoryTag, !categoryTag.isEmpty {
                            Tag(categoryTag, tone: .neutral, preserveCase: true)
                        }
                        Spacer(minLength: 0)
                    }
                }

                if let assignee = card.assignee, !assignee.isEmpty {
                    Text(verbatim: assignee)
                        .font(theme.font(\.axis))
                        .foregroundStyle(theme.colors.text300.color)
                        .lineLimit(1)
                }
            }
            .padding(theme.space.s2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: theme.radius.sm)
                    .fill(isSelected ? theme.colors.accentSoft.color : theme.colors.bg000.color)
            )
            .overlay(
                RoundedRectangle(cornerRadius: theme.radius.sm)
                    .stroke(isSelected ? theme.colors.accent.color : theme.colors.line100.color, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 3. Syntax-Highlighted Code Block (Organism)

/// Strictly typed model for `PanelCodeBlockView`.
public struct PanelCodeBlockModel: Sendable, Equatable, Codable {
    public let title: String?
    public let code: String
    public let language: String
    public let showLineNumbers: Bool
    public let wrapLines: Bool
    public let maxLines: Int?

    public init(
        title: String? = nil,
        code: String,
        language: String = "",
        showLineNumbers: Bool = true,
        wrapLines: Bool = false,
        maxLines: Int? = nil
    ) {
        self.title = title
        self.code = code
        self.language = language
        self.showLineNumbers = showLineNumbers
        self.wrapLines = wrapLines
        self.maxLines = maxLines.map { max(1, $0) }
    }

    public static func from(node: PolyglotPanelNode) -> PanelCodeBlockModel {
        let props = node.props ?? [:]
        return PanelCodeBlockModel(
            title: node.title ?? props["title"]?.stringValue,
            code: props["code"]?.stringValue ?? node.text ?? "",
            language: props["language"]?.stringValue ?? props["lang"]?.stringValue ?? "",
            showLineNumbers: props["showLineNumbers"]?.boolValue ?? props["lineNumbers"]?.boolValue ?? true,
            wrapLines: props["wrapLines"]?.boolValue ?? false,
            maxLines: props["maxLines"]?.intValue
        )
    }
}

/// Token kinds colored with semantic `WorkshopTheme` roles for `PanelCodeBlockView`.
public enum PanelCodeTokenKind: Sendable, Equatable, CaseIterable {
    case plain
    case keyword
    case type
    case string
    case number
    case comment

    public func color(in theme: ThemeTokens) -> Color {
        switch self {
        case .plain: theme.colors.text100.color
        case .keyword: theme.colors.info.color
        case .type: theme.colors.accentText.color
        case .string: theme.colors.success.color
        case .number: theme.colors.warning.color
        case .comment: theme.colors.text300.color
        }
    }
}

/// Pure, theme-aware syntax highlighter splitting tokenized spans across lines so multi-line
/// strings and block comments preserve accurate colors alongside line numbers.
public enum PanelCodeHighlighterSupport: Sendable {
    public struct Token: Sendable, Equatable {
        public let text: String
        public let kind: PanelCodeTokenKind

        public init(text: String, kind: PanelCodeTokenKind) {
            self.text = text
            self.kind = kind
        }
    }

    private static let byteLimit = 65_536

    private static let sharedKeywords: Set<String> = [
        "as", "async", "await", "break", "case", "catch", "class", "const", "continue",
        "def", "default", "defer", "do", "else", "enum", "export", "extends", "extension",
        "false", "final", "finally", "fn", "for", "from", "func", "function", "go", "guard",
        "if", "impl", "import", "in", "init", "interface", "internal", "is", "let", "match",
        "mut", "new", "nil", "none", "null", "override", "package", "private", "protocol",
        "pub", "public", "raise", "return", "self", "Self", "some", "static", "struct",
        "super", "switch", "throw", "throws", "trait", "true", "try", "type", "typealias",
        "use", "var", "void", "where", "while", "with", "yield",
        "select", "insert", "update", "delete", "into", "values", "order", "group", "by", "limit",
    ]

    private static let builtinTypes: Set<String> = [
        "Any", "AnyView", "Array", "Bool", "CGFloat", "CGImage", "Color", "Data", "Date",
        "Dictionary", "Double", "Error", "Float", "Int", "Int32", "Int64", "NSImage", "Never",
        "Object", "Option", "Promise", "Result", "Set", "String", "URL", "UUID", "View",
        "bool", "char", "error", "f32", "f64", "i32", "i64", "int", "number", "str", "string",
        "u32", "u64", "usize", "void",
    ]

    public static func tokens(in code: String, language: String) -> [Token] {
        guard !code.isEmpty else { return [] }
        let normalizedLang = language.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalizedLang.isEmpty, code.utf8.count <= byteLimit else {
            return [Token(text: code, kind: .plain)]
        }

        let usesHashComment = ["py", "python", "python3", "sh", "bash", "zsh", "shell", "yaml", "yml", "toml", "rb", "ruby"].contains(normalizedLang)
        let usesDashComment = ["sql", "postgresql", "sqlite"].contains(normalizedLang)
        let usesSlashComment = !usesHashComment && !usesDashComment
        let caseInsensitiveKeywords = usesDashComment

        var result: [Token] = []
        func appendToken(_ text: String, _ kind: PanelCodeTokenKind) {
            guard !text.isEmpty else { return }
            if let last = result.last, last.kind == kind {
                result[result.count - 1] = Token(text: last.text + text, kind: kind)
            } else {
                result.append(Token(text: text, kind: kind))
            }
        }

        let chars = Array(code)
        let count = chars.count
        var i = 0

        while i < count {
            let ch = chars[i]

            // Block comment /* ... */
            if usesSlashComment && ch == "/" && i + 1 < count && chars[i + 1] == "*" {
                let start = i
                i += 2
                while i + 1 < count && !(chars[i] == "*" && chars[i + 1] == "/") {
                    i += 1
                }
                i = min(count, i + 2)
                appendToken(String(chars[start..<i]), .comment)
                continue
            }

            // Line comment // ...
            if usesSlashComment && ch == "/" && i + 1 < count && chars[i + 1] == "/" {
                let start = i
                while i < count && chars[i] != "\n" { i += 1 }
                appendToken(String(chars[start..<i]), .comment)
                continue
            }

            // Hash comment # ...
            if usesHashComment && ch == "#" {
                let start = i
                while i < count && chars[i] != "\n" { i += 1 }
                appendToken(String(chars[start..<i]), .comment)
                continue
            }

            // SQL -- comment
            if usesDashComment && ch == "-" && i + 1 < count && chars[i + 1] == "-" {
                let start = i
                while i < count && chars[i] != "\n" { i += 1 }
                appendToken(String(chars[start..<i]), .comment)
                continue
            }

            // String literals ("...", '...', `...`)
            if ch == "\"" || ch == "'" || ch == "`" {
                let quote = ch
                let start = i
                i += 1
                var escaped = false
                while i < count {
                    let cur = chars[i]
                    if escaped {
                        escaped = false
                    } else if cur == "\\" {
                        escaped = true
                    } else if cur == quote {
                        i += 1
                        break
                    } else if cur == "\n" && quote != "`" {
                        break
                    }
                    i += 1
                }
                appendToken(String(chars[start..<i]), .string)
                continue
            }

            // Numbers
            if ch.isNumber && (i == 0 || !(chars[i - 1].isLetter || chars[i - 1] == "_")) {
                let start = i
                while i < count && (chars[i].isNumber || chars[i] == "." || chars[i] == "_" || chars[i] == "x" || chars[i] == "X" || ("a"..."f").contains(chars[i]) || ("A"..."F").contains(chars[i])) {
                    i += 1
                }
                appendToken(String(chars[start..<i]), .number)
                continue
            }

            // Attributes / directives (@MainActor, #if)
            if (ch == "@" || ch == "#") && i + 1 < count && chars[i + 1].isLetter {
                let start = i
                i += 1
                while i < count && (chars[i].isLetter || chars[i].isNumber || chars[i] == "_") {
                    i += 1
                }
                appendToken(String(chars[start..<i]), .keyword)
                continue
            }

            // Identifiers, keywords & types
            if ch.isLetter || ch == "_" {
                let start = i
                while i < count && (chars[i].isLetter || chars[i].isNumber || chars[i] == "_") {
                    i += 1
                }
                let word = String(chars[start..<i])
                let lookup = caseInsensitiveKeywords ? word.lowercased() : word
                if sharedKeywords.contains(lookup) {
                    appendToken(word, .keyword)
                } else if builtinTypes.contains(word) || (word.first?.isUppercase == true && word.count > 1) {
                    appendToken(word, .type)
                } else {
                    appendToken(word, .plain)
                }
                continue
            }

            appendToken(String(ch), .plain)
            i += 1
        }

        return result
    }

    public static func highlightedLines(
        code: String,
        language: String,
        theme: ThemeTokens
    ) -> [AttributedString] {
        let allTokens = tokens(in: code, language: language)
        var lines: [[Token]] = [[]]
        for token in allTokens {
            let parts = token.text.split(separator: "\n", omittingEmptySubsequences: false)
            for (idx, part) in parts.enumerated() {
                if idx > 0 {
                    lines.append([])
                }
                if !part.isEmpty {
                    lines[lines.count - 1].append(Token(text: String(part), kind: token.kind))
                }
            }
        }
        return lines.map { lineTokens in
            guard !lineTokens.isEmpty else { return AttributedString(" ") }
            var output = AttributedString()
            for tok in lineTokens {
                var run = AttributedString(tok.text)
                run.foregroundColor = tok.kind.color(in: theme)
                output.append(run)
            }
            return output
        }
    }
}

/// Syntax-highlighted code block powered by `WorkshopUI.CodeHighlighter`, preserving exact
/// language casing, optional line numbers, and a live `CopyButton`.
public struct PanelCodeBlockView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme

    public let node: PolyglotPanelNode
    public let model: PanelCodeBlockModel

    @State private var showAllLines = false

    public init(node: PolyglotPanelNode) {
        self.node = node
        self.model = PanelCodeBlockModel.from(node: node)
    }

    public init(nodeID: String, model: PanelCodeBlockModel) {
        self.node = PolyglotPanelNode(id: nodeID, kind: .codeBlock, title: model.title, text: model.code)
        self.model = model
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.panel-code-block.\(node.id)",
            name: model.title ?? (model.language.isEmpty ? "Code Block" : model.language),
            atomicLevel: .organism,
            kind: .surface
        )
    }

    public var componentBody: some View {
        let allLines = PanelCodeHighlighterSupport.highlightedLines(
            code: model.code,
            language: model.language,
            theme: theme
        )
        let cap = (!showAllLines ? model.maxLines : nil) ?? allLines.count
        let visibleLines = Array(allLines.prefix(cap))
        let hiddenCount = max(0, allLines.count - visibleLines.count)
        let gutterWidth = CGFloat(max(2, String(allLines.count).count) * 8 + 8)

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: theme.space.s2) {
                if let title = model.title, !title.isEmpty {
                    Text(verbatim: title)
                        .font(theme.monospaced(\.caption, weight: .semibold))
                        .foregroundStyle(theme.colors.text100.color)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                if !model.language.isEmpty {
                    Text(verbatim: model.language)
                        .font(theme.monospaced(\.axis))
                        .foregroundStyle(theme.colors.text300.color)
                        .lineLimit(1)
                }
                Spacer(minLength: theme.space.s1)
                CopyButton(
                    value: model.code,
                    accessibilityName: model.title ?? "code block",
                    clipboard: SystemClipboard.pasteboard()
                )
            }
            .padding(.horizontal, theme.space.s2_5)
            .padding(.vertical, theme.space.s1_5)
            .background(theme.colors.bg200.color)

            Divider()

            codeLinesContainer(visibleLines: visibleLines, gutterWidth: gutterWidth)

            if hiddenCount > 0 {
                Divider()
                HStack {
                    Button("Show all \(allLines.count) lines") {
                        showAllLines = true
                    }
                    .buttonStyle(.workshop(.quiet, size: .small))
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, theme.space.s2)
                .padding(.vertical, theme.space.s1)
                .background(theme.colors.bg100.color)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: theme.radius.md))
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .stroke(theme.colors.line200.color, lineWidth: 1)
        )
    }

    @ViewBuilder
    private func codeLinesContainer(visibleLines: [AttributedString], gutterWidth: CGFloat) -> some View {
        let content = VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(visibleLines.enumerated()), id: \.offset) { index, attributed in
                HStack(alignment: .firstTextBaseline, spacing: theme.space.s2) {
                    if model.showLineNumbers {
                        Text(verbatim: "\(index + 1)")
                            .font(theme.monospaced(\.axis))
                            .foregroundStyle(theme.colors.text300.color)
                            .frame(width: gutterWidth, alignment: .trailing)
                            .accessibilityHidden(true)
                    }
                    Text(attributed)
                        .font(theme.monospaced(\.caption))
                        .fixedSize(horizontal: !model.wrapLines, vertical: true)
                        .frame(maxWidth: model.wrapLines ? .infinity : nil, alignment: .leading)
                }
            }
        }
        .padding(theme.space.s2_5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
        .background(theme.colors.bg000.color)

        if model.wrapLines {
            content
        } else {
            ScrollView(.horizontal, showsIndicators: true) {
                content
            }
            .background(theme.colors.bg000.color)
        }
    }
}

// MARK: - 4. Inline Markdown Block (Molecule)

/// Rich inline Markdown block usable inside Tabs, Cards, and Accordions via `WorkshopUI.StreamingReply`.
public struct PanelMarkdownView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme

    public let node: PolyglotPanelNode
    public let store: PanelProjectionStore

    public init(node: PolyglotPanelNode, store: PanelProjectionStore = PanelProjectionStore()) {
        self.node = node
        self.store = store
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.panel-markdown.\(node.id)",
            name: node.title ?? "Markdown",
            atomicLevel: .molecule,
            kind: .surface
        )
    }

    private var resolvedMarkdown: String {
        let fallback = node.props?["markdown"]?.stringValue ?? node.props?["content"]?.stringValue ?? node.text ?? ""
        guard let binding = node.binding else { return fallback }
        return store.resolveText(binding, default: fallback)
    }

    private var isPlainSurface: Bool {
        node.props?["plain"]?.boolValue ?? false
    }

    public var componentBody: some View {
        let content = VStack(alignment: .leading, spacing: theme.space.s1_5) {
            if let title = node.title, !title.isEmpty {
                Text(verbatim: title)
                    .font(theme.font(\.small, weight: .semibold))
                    .foregroundStyle(theme.colors.text100.color)
            }
            StreamingReply(
                text: resolvedMarkdown,
                phase: .finished,
                motion: .still,
                clipboard: SystemClipboard.pasteboard()
            )
            .streamCodeAction(nil)
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        if isPlainSurface {
            content
        } else {
            content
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
    }
}
