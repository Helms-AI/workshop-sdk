import Foundation
import SwiftUI
import UIBase
import WorkshopTheme
import WorkshopUI

// MARK: - Streaming Fence Extractor (`openui` / `a2ui`)

/// Ordered slice of assistant prose and inline generative UI fenced blocks.
public enum OpenUIMarkdownSegment: Equatable, Sendable {
    case markdown(String)
    case generativeUI(format: String, source: String, isClosed: Bool)
}

/// Splits Markdown text into alternating prose and fenced ```` ```openui ```` / ```` ```a2ui ```` blocks,
/// tolerating unclosed trailing fences during live 60Hz streaming.
public enum OpenUIFenceExtractor: Sendable {
    private static let supportedTags: Set<String> = ["openui", "a2ui", "panel-v4", "canvas"]

    public static func containsFence(_ text: String) -> Bool {
        text.contains("```openui")
            || text.contains("```a2ui")
            || text.contains("```panel-v4")
            || text.contains("```canvas")
    }

    public static func extract(from text: String) -> [OpenUIMarkdownSegment] {
        guard containsFence(text) else {
            return text.isEmpty ? [] : [.markdown(text)]
        }

        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var segments: [OpenUIMarkdownSegment] = []
        var markdownBuffer: [String] = []
        var activeFormat: String?
        var uiBuffer: [String] = []

        func flushMarkdown() {
            let joined = markdownBuffer.joined(separator: "\n")
            if !joined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                segments.append(.markdown(joined))
            }
            markdownBuffer.removeAll(keepingCapacity: true)
        }

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let format = activeFormat {
                if trimmed == "```" {
                    let source = uiBuffer.joined(separator: "\n")
                    segments.append(.generativeUI(format: format, source: source, isClosed: true))
                    activeFormat = nil
                    uiBuffer.removeAll(keepingCapacity: true)
                } else {
                    uiBuffer.append(line)
                }
            } else if trimmed.hasPrefix("```") {
                let tag = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces).lowercased()
                if supportedTags.contains(tag) {
                    flushMarkdown()
                    activeFormat = tag
                    uiBuffer.removeAll(keepingCapacity: true)
                } else {
                    markdownBuffer.append(line)
                }
            } else {
                markdownBuffer.append(line)
            }
        }

        if let format = activeFormat {
            segments.append(.generativeUI(format: format, source: uiBuffer.joined(separator: "\n"), isClosed: false))
        } else {
            flushMarkdown()
        }

        return segments
    }
}

// MARK: - Streaming OpenUI Lang v2 Translator

/// Streaming OpenUI Lang v2 -> `PolyglotPanelDocument` translator supporting multi-line balanced
/// expressions, bare single-expression roots, 2-pass forward reference resolution, typed JSON props,
/// `Tab(...)`, and all WorkshopPanelsV4 + `PanelLeaf` primitives.
/// Also accepts raw JSON `PolyglotPanelDocument` payloads directly.
public enum OpenUILangTranslator: Sendable {
    private struct ResolutionState {
        var rawBySymbol: [String: String] = [:]
        var resolvedBySymbol: [String: PolyglotPanelNode] = [:]
        var resolving: Set<String> = []
        var referencedSymbols: Set<String> = []
        var order: [String] = []
        var counter: Int = 0
    }

    public static func translate(
        _ source: String,
        panelID: String = "assistant.openui",
        revision: Int = 1
    ) -> PolyglotPanelDocument? {
        let trimmed = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Direct PolyglotPanelDocument JSON fast path.
        if trimmed.hasPrefix("{"), let data = trimmed.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(PolyglotPanelDocument.self, from: data),
           decoded.isValid {
            return decoded
        }

        // Pass 1: Accumulate multi-line balanced statements and register raw expressions.
        var state = ResolutionState()
        let statements = collectBalancedStatements(from: trimmed)
        var bareIndex = 0

        for statement in statements {
            if let (lhs, rhs) = splitAssignment(statement) {
                guard isBalancedCall(rhs) || isValidIdentifier(rhs) else { continue }
                state.rawBySymbol[lhs] = rhs
                if !state.order.contains(lhs) {
                    state.order.append(lhs)
                }
            } else if isBalancedCall(statement) {
                bareIndex += 1
                let syntheticID = statements.count == 1 ? "root" : "_expr_\(bareIndex)"
                state.rawBySymbol[syntheticID] = statement
                if !state.order.contains(syntheticID) {
                    state.order.append(syntheticID)
                }
            }
        }

        guard !state.order.isEmpty else { return nil }

        // Pass 2: Resolve all symbols lazily with 2-pass forward reference support & cycle guard.
        for name in state.order {
            _ = resolveSymbol(name, state: &state)
        }

        let resolvedOrder = state.order.filter { state.resolvedBySymbol[$0] != nil }
        guard !resolvedOrder.isEmpty else { return nil }

        let rootNode: PolyglotPanelNode
        if let explicitRoot = state.resolvedBySymbol["root"] {
            rootNode = explicitRoot
        } else if resolvedOrder.count == 1, let only = state.resolvedBySymbol[resolvedOrder[0]] {
            rootNode = only
        } else {
            let unreferenced = resolvedOrder.filter { !state.referencedSymbols.contains($0) }
            let candidates = unreferenced.isEmpty ? resolvedOrder : unreferenced
            if candidates.count == 1, let only = state.resolvedBySymbol[candidates[0]] {
                rootNode = only
            } else {
                let children = candidates.compactMap { state.resolvedBySymbol[$0] }
                rootNode = PolyglotPanelNode(id: "root", kind: .column, children: children)
            }
        }

        let uniqueRoot = ensureUniqueIDs(rootNode)
        return PolyglotPanelDocument(
            contract: PolyglotPanelContractID.canonical,
            panelID: panelID,
            revision: max(1, revision),
            root: uniqueRoot
        )
    }

    // MARK: - Statement Accumulation & Delimiter Balance

    private static func collectBalancedStatements(from source: String) -> [String] {
        let rawLines = source.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var statements: [String] = []
        var buffer = ""
        var parens = 0
        var brackets = 0
        var braces = 0
        var quoteChar: Character? = nil

        for rawLine in rawLines {
            let inStringAtLineStart = quoteChar != nil
            let uncommented = inStringAtLineStart ? rawLine : stripLineCommentOutsideStrings(rawLine)
            let lineText = inStringAtLineStart ? uncommented : uncommented.trimmingCharacters(in: .whitespaces)
            if !inStringAtLineStart {
                if buffer.isEmpty {
                    if lineText.isEmpty || lineText.hasPrefix("//") || lineText.hasPrefix("#") {
                        continue
                    }
                } else if lineText.isEmpty {
                    continue
                }
            }

            if !buffer.isEmpty {
                buffer.append("\n")
            }
            buffer.append(lineText)

            var escaped = false
            for ch in lineText {
                if let q = quoteChar {
                    if escaped {
                        escaped = false
                        continue
                    }
                    if ch == "\\" {
                        escaped = true
                        continue
                    }
                    if ch == q {
                        quoteChar = nil
                    }
                    continue
                }
                if ch == "\"" || ch == "'" {
                    quoteChar = ch
                    continue
                }
                switch ch {
                case "(": parens += 1
                case ")": parens -= 1
                case "[": brackets += 1
                case "]": brackets -= 1
                case "{": braces += 1
                case "}": braces -= 1
                default: break
                }
            }

            if parens < 0 || brackets < 0 || braces < 0 {
                // Unrecoverable imbalance on this line: reset cleanly so subsequent valid statements still parse.
                buffer.removeAll(keepingCapacity: true)
                parens = 0
                brackets = 0
                braces = 0
                quoteChar = nil
                continue
            }

            if quoteChar == nil && parens == 0 && brackets == 0 && braces == 0 {
                var finalized = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                while finalized.hasSuffix(";") {
                    finalized = String(finalized.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
                }
                if !finalized.isEmpty {
                    statements.append(finalized)
                }
                buffer.removeAll(keepingCapacity: true)
            }
        }

        return statements
    }

    private static func stripLineCommentOutsideStrings(_ line: String) -> String {
        var quoteChar: Character? = nil
        var escaped = false
        var idx = line.startIndex
        while idx < line.endIndex {
            let ch = line[idx]
            if let q = quoteChar {
                if escaped {
                    escaped = false
                } else if ch == "\\" {
                    escaped = true
                } else if ch == q {
                    quoteChar = nil
                }
            } else if ch == "\"" || ch == "'" {
                quoteChar = ch
            } else if ch == "#" {
                return String(line[..<idx])
            } else if ch == "/" {
                let next = line.index(after: idx)
                if next < line.endIndex, line[next] == "/" {
                    return String(line[..<idx])
                }
            }
            idx = line.index(after: idx)
        }
        return line
    }

    private static func splitAssignment(_ statement: String) -> (lhs: String, rhs: String)? {
        for idx in statement.indices {
            let ch = statement[idx]
            if ch == "(" || ch == "[" || ch == "{" || ch == "\"" || ch == "'" {
                return nil
            }
            if ch == "=" {
                let lhs = statement[..<idx].trimmingCharacters(in: .whitespacesAndNewlines)
                let rhs = statement[statement.index(after: idx)...].trimmingCharacters(in: .whitespacesAndNewlines)
                guard isValidIdentifier(lhs), !rhs.isEmpty else { return nil }
                return (lhs, rhs)
            }
        }
        return nil
    }

    private static func isValidIdentifier(_ text: String) -> Bool {
        guard let first = text.first, first.isLetter || first == "_" else { return false }
        return text.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
    }

    private static func isBalancedCall(_ expr: String) -> Bool {
        let trimmed = expr.trimmingCharacters(in: .whitespacesAndNewlines)
        var parens = 0
        var brackets = 0
        var braces = 0
        var quoteChar: Character? = nil
        var escaped = false
        for ch in trimmed {
            if let q = quoteChar {
                if escaped { escaped = false; continue }
                if ch == "\\" { escaped = true; continue }
                if ch == q { quoteChar = nil }
                continue
            }
            if ch == "\"" || ch == "'" { quoteChar = ch; continue }
            switch ch {
            case "(": parens += 1
            case ")": parens -= 1
            case "[": brackets += 1
            case "]": brackets -= 1
            case "{": braces += 1
            case "}": braces -= 1
            default: break
            }
            if parens < 0 || brackets < 0 || braces < 0 { return false }
        }
        return quoteChar == nil && parens == 0 && brackets == 0 && braces == 0 && trimmed.contains("(") && trimmed.hasSuffix(")")
    }

    // MARK: - 2-Pass Expression Resolver

    private static func resolveSymbol(_ name: String, state: inout ResolutionState) -> PolyglotPanelNode? {
        if let existing = state.resolvedBySymbol[name] {
            return existing
        }
        guard let rawExpr = state.rawBySymbol[name] else {
            return nil
        }
        guard state.resolving.insert(name).inserted else {
            // Break cycle cleanly without infinite recursion.
            return nil
        }
        defer { state.resolving.remove(name) }
        if let parsed = parseExpression(rawExpr, preferredID: name, state: &state) {
            state.resolvedBySymbol[name] = parsed
            return parsed
        }
        return nil
    }

    private static func parseExpression(
        _ expr: String,
        preferredID: String?,
        state: inout ResolutionState
    ) -> PolyglotPanelNode? {
        let trimmed = expr.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Forward or backward symbol reference lookup.
        if state.rawBySymbol[trimmed] != nil || state.resolvedBySymbol[trimmed] != nil {
            state.referencedSymbols.insert(trimmed)
            return resolveSymbol(trimmed, state: &state)
        }

        guard let openParen = trimmed.firstIndex(of: "("), trimmed.hasSuffix(")") else {
            return nil
        }
        let typeName = trimmed[..<openParen].trimmingCharacters(in: .whitespaces)
        let inner = String(trimmed[trimmed.index(after: openParen)..<trimmed.index(before: trimmed.endIndex)])
        let args = splitTopLevel(inner, separator: ",")
        state.counter += 1
        let nodeID = preferredID ?? "\(typeName.lowercased().replacingOccurrences(of: ".", with: "-"))-\(state.counter)"

        let lowered = typeName.lowercased()
        switch lowered {
        case "stack", "column", "vstack", "row", "hstack", "card", "section", "slot", "kpigrid", "tabs", "tab", "accordion":
            return parseLayoutNode(lowered: lowered, nodeID: nodeID, args: args, state: &state)
        case "metriccard", "metric", "callout", "notice", "chart", "timeline", "actionbar", "label", "text", "badge", "button", "toggle", "statuslight", "light", "generativecanvas", "canvas":
            return parseCoreDisplayNode(lowered: lowered, nodeID: nodeID, args: args)
        case "datatable", "table", "splitpane", "split", "diffview", "diff", "form", "streamlog", "log", "choice", "confirm", "search", "person":
            return parseInteractiveV4Node(lowered: lowered, nodeID: nodeID, args: args, state: &state)
        case "checklist", "stepper", "wizard", "keyvalue", "kv", "properties", "progress", "gauge", "treeview", "tree", "kanban", "board", "codeblock", "code", "markdown", "md":
            return parsePhase3WorkflowAndCodeNode(lowered: lowered, nodeID: nodeID, args: args, state: &state)
        case "image", "img", "beforeafter", "imagediff", "compare", "carousel", "gallery", "documentpreview", "docpreview", "preview":
            return parsePhase3MediaNode(lowered: lowered, nodeID: nodeID, args: args, state: &state)
        default:
            return parseFallbackCustomNode(typeName: typeName, nodeID: nodeID, args: args, state: &state)
        }
    }

    @inline(never)
    private static func parseLayoutNode(
        lowered: String,
        nodeID: String,
        args: [String],
        state: inout ResolutionState
    ) -> PolyglotPanelNode? {
        switch lowered {
        case "stack", "column", "vstack":
            let parsed = parseArgs(args)
            let listRaw = parsed.positional.first ?? parsed.named["children"] ?? "[]"
            let children = parseNodeOrList(listRaw, state: &state)
            return PolyglotPanelNode(id: nodeID, kind: .column, children: children)

        case "row", "hstack":
            let parsed = parseArgs(args)
            let listRaw = parsed.positional.first ?? parsed.named["children"] ?? "[]"
            let children = parseNodeOrList(listRaw, state: &state)
            return PolyglotPanelNode(id: nodeID, kind: .row, children: children)

        case "card", "section":
            let parsed = parseArgs(args)
            let title: String?
            let childrenRaw: String
            if let first = parsed.positional.first, first.trimmingCharacters(in: .whitespaces).hasPrefix("[") {
                title = parsed.named["title"].map(unquote)
                childrenRaw = first
            } else {
                let rawTitle = parsed.positional.first ?? parsed.named["title"]
                title = rawTitle.map(unquote)
                childrenRaw = parsed.positional.dropFirst().first ?? parsed.named["children"] ?? parsed.named["child"] ?? "[]"
            }
            let children = parseNodeOrList(childrenRaw, state: &state)
            let tone = parsed.named["tone"].flatMap { PolyglotTone.parse(unquote($0)) }
            return PolyglotPanelNode(
                id: nodeID,
                kind: .section,
                title: (title?.isEmpty ?? true) ? nil : title,
                tone: tone,
                children: children
            )

        case "slot":
            let parsed = parseArgs(args)
            let childrenRaw = parsed.positional.first ?? parsed.named["children"] ?? "[]"
            let children = parseNodeOrList(childrenRaw, state: &state)
            let title = parsed.named["name"].map(unquote) ?? parsed.named["title"].map(unquote)
            return PolyglotPanelNode(id: nodeID, kind: .slot, title: title, children: children)

        case "kpigrid":
            let parsed = parseArgs(args)
            let title: String?
            let listRaw: String
            if let first = parsed.positional.first, !first.trimmingCharacters(in: .whitespaces).hasPrefix("[") {
                title = unquote(first)
                listRaw = parsed.positional.dropFirst().first ?? parsed.named["children"] ?? "[]"
            } else {
                title = parsed.named["title"].map(unquote)
                listRaw = parsed.positional.first ?? parsed.named["children"] ?? "[]"
            }
            let children = parseNodeOrList(listRaw, state: &state)
            return PolyglotPanelNode(id: nodeID, kind: .kpiGrid, title: title, children: children)

        case "tabs":
            let parsed = parseArgs(args)
            let listRaw = parsed.positional.first ?? parsed.named["children"] ?? parsed.named["tabs"] ?? "[]"
            let children = parseNodeOrList(listRaw, state: &state)
            return PolyglotPanelNode(id: nodeID, kind: .tabs, title: parsed.named["title"].map(unquote), children: children)

        case "tab":
            let parsed = parseArgs(args)
            var tabID = nodeID
            let title: String
            var children: [PolyglotPanelNode] = []
            if parsed.positional.count == 3,
               isQuotedLiteral(parsed.positional[0]),
               isQuotedLiteral(parsed.positional[1]),
               !isQuotedLiteral(parsed.positional[2])
            {
                let rawID = unquote(parsed.positional[0]).trimmingCharacters(in: .whitespacesAndNewlines)
                let cleanedID = String(
                    rawID.map { ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" || $0 == ".") ? $0 : "-" }
                ).trimmingCharacters(in: CharacterSet(charactersIn: "-_."))
                tabID = cleanedID.isEmpty ? nodeID : cleanedID
                title = unquote(parsed.positional[1])
                children = parseNodeOrList(parsed.positional[2], state: &state)
            } else {
                title = unquote(parsed.positional.first ?? parsed.named["title"] ?? parsed.named["label"] ?? nodeID)
                if parsed.positional.count > 2 {
                    for rawChild in parsed.positional.dropFirst() {
                        children.append(contentsOf: parseNodeOrList(rawChild, state: &state))
                    }
                } else {
                    let bodyRaw = parsed.positional.dropFirst().first
                        ?? parsed.named["children"]
                        ?? parsed.named["child"]
                        ?? parsed.named["content"]
                        ?? "[]"
                    children = parseNodeOrList(bodyRaw, state: &state)
                    if children.isEmpty {
                        let trimmedBody = bodyRaw.trimmingCharacters(in: .whitespacesAndNewlines)
                        if isQuotedLiteral(trimmedBody) {
                            state.counter += 1
                            children = [PolyglotPanelNode(id: "\(nodeID)-text-\(state.counter)", kind: .label, text: unquote(trimmedBody))]
                        }
                    }
                }
            }
            return PolyglotPanelNode(id: tabID, kind: .column, title: title, children: children)

        case "accordion":
            let parsed = parseArgs(args)
            let title = unquote(parsed.positional.first ?? parsed.named["title"] ?? nodeID)
            let listRaw = parsed.positional.dropFirst().first ?? parsed.named["children"] ?? "[]"
            let children = parseNodeOrList(listRaw, state: &state)
            var props: [String: PolyglotJSONValue] = [:]
            if let expanded = parsed.named["expanded"], let b = parseJSONValue(expanded).boolValue {
                props["expanded"] = .bool(b)
            }
            return PolyglotPanelNode(
                id: nodeID,
                kind: .accordion,
                title: title,
                props: props.isEmpty ? nil : props,
                children: children
            )

        default:
            return nil
        }
    }

    @inline(never)
    private static func parseCoreDisplayNode(
        lowered: String,
        nodeID: String,
        args: [String]
    ) -> PolyglotPanelNode? {
        switch lowered {
        case "metriccard", "metric":
            let parsed = parseArgs(args)
            let label = unquote(parsed.positional.first ?? parsed.named["label"] ?? parsed.named["title"] ?? nodeID)
            let rawValueArg = parsed.positional.dropFirst().first ?? parsed.named["value"]
            let fallbackText = parsed.named["fallback"].map(unquote)
            let binding = parsed.named["bind"].flatMap { parseBindingExpression($0, fallback: fallbackText) }
                ?? rawValueArg.flatMap { parseBindingExpression($0, fallback: fallbackText) }
            let value = binding != nil
                ? (fallbackText ?? "—")
                : unquote(rawValueArg ?? "—")
            var props: [String: PolyglotJSONValue] = ["value": .string(value)]
            if let delta = parsed.named["delta"] { props["delta"] = .string(unquote(delta)) }
            if let trend = parsed.named["trend"] { props["trend"] = .string(unquote(trend)) }
            if let detail = parsed.named["detail"] { props["detail"] = .string(unquote(detail)) }
            if let categoryTag = parsed.named["categoryTag"] ?? parsed.named["tag"] {
                props["categoryTag"] = .string(unquote(categoryTag))
            }
            if let actionLabel = parsed.named["actionLabel"] {
                props["actionLabel"] = .string(unquote(actionLabel))
            }
            let tone = parsed.named["tone"].flatMap { PolyglotTone.parse(unquote($0)) }
            let command = parseCommandTrigger(from: parsed.named, nodeID: nodeID)
            return PolyglotPanelNode(
                id: nodeID,
                kind: .metricCard,
                title: label,
                tone: tone,
                binding: binding,
                command: command,
                props: props
            )

        case "callout", "notice":
            let parsed = parseArgs(args)
            let title = unquote(parsed.positional.first ?? parsed.named["title"] ?? "")
            let rawBody = parsed.positional.dropFirst().first ?? parsed.named["text"]
            let fallbackText = parsed.named["fallback"].map(unquote)
            let binding = parsed.named["bind"].flatMap { parseBindingExpression($0, fallback: fallbackText) }
                ?? rawBody.flatMap { parseBindingExpression($0, fallback: fallbackText) }
            let body = binding != nil ? (fallbackText ?? "") : unquote(rawBody ?? "")
            let tone = parsed.named["tone"].flatMap { PolyglotTone.parse(unquote($0)) } ?? .neutral
            var props: [String: PolyglotJSONValue] = [:]
            if let actionLabel = parsed.named["actionLabel"] {
                props["actionLabel"] = .string(unquote(actionLabel))
            }
            let command = parseCommandTrigger(from: parsed.named, nodeID: nodeID)
            return PolyglotPanelNode(
                id: nodeID,
                kind: .callout,
                title: title.isEmpty ? nil : title,
                text: body,
                tone: tone,
                binding: binding,
                command: command,
                props: props.isEmpty ? nil : props
            )

        case "chart":
            let parsed = parseArgs(args)
            let title: String
            let pointsRaw: String
            if let first = parsed.positional.first, first.trimmingCharacters(in: .whitespaces).hasPrefix("[") {
                title = unquote(parsed.named["title"] ?? "Chart")
                pointsRaw = first
            } else {
                title = unquote(parsed.positional.first ?? parsed.named["title"] ?? "Chart")
                pointsRaw = parsed.positional.dropFirst().first ?? parsed.named["points"] ?? "[]"
            }
            let points = parseChartPoints(pointsRaw)
            let tone = parsed.named["tone"].flatMap { PolyglotTone.parse(unquote($0)) } ?? .accent
            var props: [String: PolyglotJSONValue] = ["points": .array(points)]
            if let chartTypeRaw = parsed.named["chartType"] ?? parsed.named["type"] {
                props["chartType"] = .string(PanelChartType.parse(unquote(chartTypeRaw)).rawValue)
            }
            if let seriesRaw = parsed.named["series"] {
                props["series"] = parseJSONValue(seriesRaw)
            }
            if let subtitle = parsed.named["subtitle"] { props["subtitle"] = .string(unquote(subtitle)) }
            if let xLabel = parsed.named["xAxisLabel"] ?? parsed.named["xLabel"] {
                props["xAxisLabel"] = .string(unquote(xLabel))
            }
            if let yLabel = parsed.named["yAxisLabel"] ?? parsed.named["yLabel"] {
                props["yAxisLabel"] = .string(unquote(yLabel))
            }
            if let legendRaw = parsed.named["showLegend"] ?? parsed.named["legend"],
               let b = parseJSONValue(legendRaw).boolValue {
                props["showLegend"] = .bool(b)
            }
            if let unit = parsed.named["unit"] { props["unit"] = .string(unquote(unit)) }
            if let heightRaw = parsed.named["height"], let h = parseJSONValue(heightRaw).doubleValue {
                props["height"] = .double(h)
            }
            return PolyglotPanelNode(
                id: nodeID,
                kind: .chart,
                title: title,
                tone: tone,
                props: props
            )

        case "timeline":
            let parsed = parseArgs(args)
            let title: String
            let rawItems: String
            if let first = parsed.positional.first, first.trimmingCharacters(in: .whitespaces).hasPrefix("[") {
                title = unquote(parsed.named["title"] ?? "Timeline")
                rawItems = first
            } else {
                title = unquote(parsed.positional.first ?? parsed.named["title"] ?? "Timeline")
                rawItems = parsed.positional.dropFirst().first ?? parsed.named["items"] ?? "[]"
            }
            let items = parseTimelineItems(rawItems)
            return PolyglotPanelNode(id: nodeID, kind: .timeline, title: title, props: ["items": .array(items)])

        case "actionbar":
            let parsed = parseArgs(args)
            let rawActions = parsed.positional.first ?? parsed.named["actions"] ?? "[]"
            let actions = parseActionItems(rawActions)
            return PolyglotPanelNode(id: nodeID, kind: .actionBar, props: ["actions": .array(actions)])

        case "label", "text":
            let parsed = parseArgs(args)
            let rawBody = parsed.positional.first ?? parsed.named["text"]
            let fallbackText = parsed.named["fallback"].map(unquote)
            let binding = parsed.named["bind"].flatMap { parseBindingExpression($0, fallback: fallbackText) }
                ?? rawBody.flatMap { parseBindingExpression($0, fallback: fallbackText) }
            let body = binding != nil ? (fallbackText ?? "") : unquote(rawBody ?? "")
            let title = parsed.named["title"].map(unquote)
            let tone = parsed.named["tone"].flatMap { PolyglotTone.parse(unquote($0)) }
            return PolyglotPanelNode(id: nodeID, kind: .label, title: title, text: body, tone: tone, binding: binding)

        case "badge":
            let parsed = parseArgs(args)
            let rawText = parsed.positional.first ?? parsed.named["text"]
            let fallbackText = parsed.named["fallback"].map(unquote)
            let binding = parsed.named["bind"].flatMap { parseBindingExpression($0, fallback: fallbackText) }
                ?? rawText.flatMap { parseBindingExpression($0, fallback: fallbackText) }
            let text = binding != nil ? (fallbackText ?? "") : unquote(rawText ?? "")
            let tone = parsed.named["tone"].flatMap { PolyglotTone.parse(unquote($0)) }
            return PolyglotPanelNode(id: nodeID, kind: .badge, text: text, tone: tone, binding: binding)

        case "button":
            let parsed = parseArgs(args)
            let label = unquote(parsed.positional.first ?? parsed.named["label"] ?? parsed.named["title"] ?? "Action")
            let tone = parsed.named["tone"].flatMap { PolyglotTone.parse(unquote($0)) }
            let replyID = (parsed.named["reply"] ?? parsed.named["onReply"]).map(unquote)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let positionalCmd = (replyID?.isEmpty ?? true) ? parsed.positional.dropFirst().first.map(unquote) : nil
            let command = parseCommandTrigger(from: parsed.named, fallbackCommandID: positionalCmd, nodeID: nodeID)
            var props: [String: PolyglotJSONValue] = [:]
            if let primary = parsed.named["primary"], let b = parseJSONValue(primary).boolValue {
                props["primary"] = .bool(b)
            }
            if let replyID, !replyID.isEmpty {
                props["replyActionID"] = .string(replyID)
            }
            if let payloadRaw = parsed.named["payload"] ?? parsed.named["arguments"] {
                props["replyPayload"] = parseJSONValue(payloadRaw)
            }
            if let summaryRaw = parsed.named["summary"] {
                props["replySummary"] = .string(unquote(summaryRaw))
            }
            return PolyglotPanelNode(
                id: nodeID,
                kind: .button,
                title: label,
                tone: tone,
                command: command,
                props: props.isEmpty ? nil : props
            )

        case "toggle":
            let parsed = parseArgs(args)
            let label = unquote(parsed.positional.first ?? parsed.named["label"] ?? parsed.named["title"] ?? nodeID)
            let rawValueArg = parsed.positional.dropFirst().first ?? parsed.named["value"]
            let binding = parsed.named["bind"].flatMap { parseBindingExpression($0) }
                ?? rawValueArg.flatMap { parseBindingExpression($0) }
            let valueRaw = binding != nil ? (parsed.named["value"] ?? "false") : (rawValueArg ?? "false")
            let boolVal = parseJSONValue(valueRaw).boolValue ?? false
            let command = parseCommandTrigger(from: parsed.named, nodeID: nodeID)
            return PolyglotPanelNode(
                id: nodeID,
                kind: .toggle,
                title: label,
                binding: binding,
                command: command,
                props: ["value": .bool(boolVal)]
            )

        case "statuslight", "light":
            let parsed = parseArgs(args)
            let fallbackText = parsed.named["fallback"].map(unquote)
            var binding = parsed.named["bind"].flatMap { parseBindingExpression($0, fallback: fallbackText) }
            let text: String
            var stateRaw = parsed.named["state"].map(unquote)
            var tone = parsed.named["tone"].flatMap { PolyglotTone.parse(unquote($0)) }
            if parsed.positional.count >= 2,
               let firstTone = PolyglotTone.parse(unquote(parsed.positional[0])) {
                tone = tone ?? firstTone
                stateRaw = stateRaw ?? unquote(parsed.positional[0])
                let rawSecond = parsed.positional[1]
                if binding == nil, let parsedBinding = parseBindingExpression(rawSecond, fallback: fallbackText) {
                    binding = parsedBinding
                    text = fallbackText ?? ""
                } else {
                    text = unquote(rawSecond)
                }
            } else {
                let rawFirst = parsed.positional.first ?? parsed.named["text"] ?? parsed.named["label"]
                if binding == nil, let rawFirst, let parsedBinding = parseBindingExpression(rawFirst, fallback: fallbackText) {
                    binding = parsedBinding
                    text = fallbackText ?? ""
                } else {
                    text = unquote(rawFirst ?? "")
                }
            }
            var props: [String: PolyglotJSONValue] = [:]
            if let stateRaw, !stateRaw.isEmpty {
                props["state"] = .string(stateRaw)
            }
            return PolyglotPanelNode(
                id: nodeID,
                kind: .light,
                text: text,
                tone: tone,
                binding: binding,
                props: props.isEmpty ? nil : props
            )

        case "generativecanvas", "canvas":
            let parsed = parseArgs(args)
            let title = parsed.positional.first.map(unquote) ?? parsed.named["title"].map(unquote)
            let html = parsed.positional.dropFirst().first.map(unquote) ?? parsed.named["html"].map(unquote) ?? ""
            var props: [String: PolyglotJSONValue] = ["html": .string(html)]
            if let rawHeight = parsed.named["height"], let h = Double(unquote(rawHeight)) {
                props["height"] = .double(h)
            }
            return PolyglotPanelNode(
                id: nodeID,
                kind: .generativeCanvas,
                title: title,
                props: props
            )

        default:
            return nil
        }
    }

    @inline(never)
    private static func parseInteractiveV4Node(
        lowered: String,
        nodeID: String,
        args: [String],
        state: inout ResolutionState
    ) -> PolyglotPanelNode? {
        switch lowered {
        case "datatable", "table":
            let parsed = parseArgs(args)
            let title: String?
            let columnsRaw: String
            let rowsRaw: String
            if let first = parsed.positional.first, first.trimmingCharacters(in: .whitespaces).hasPrefix("[") {
                title = parsed.named["title"].map(unquote)
                columnsRaw = parsed.named["columns"] ?? first
                rowsRaw = parsed.named["rows"] ?? parsed.positional.dropFirst().first ?? "[]"
            } else {
                title = parsed.positional.first.map(unquote) ?? parsed.named["title"].map(unquote)
                columnsRaw = parsed.named["columns"] ?? parsed.positional.dropFirst().first ?? "[]"
                rowsRaw = parsed.named["rows"] ?? parsed.positional.dropFirst(2).first ?? "[]"
            }
            let columns = parseDataTableColumns(columnsRaw)
            let columnIDs = columns.compactMap { $0.objectValue?["id"]?.stringValue }
            var titleToColumnID: [String: String] = [:]
            for col in columns {
                if let obj = col.objectValue,
                   let id = obj["id"]?.stringValue,
                   let colTitle = obj["title"]?.stringValue {
                    if titleToColumnID[colTitle] == nil {
                        titleToColumnID[colTitle] = id
                    }
                    let lowered = colTitle.lowercased()
                    if titleToColumnID[lowered] == nil {
                        titleToColumnID[lowered] = id
                    }
                }
            }
            let rowsBinding = parsed.named["bind"].flatMap { parseBindingExpression($0) }
                ?? parseBindingExpression(rowsRaw)
            let rows = rowsBinding == nil
                ? parseDataTableRows(rowsRaw, columnIDs: columnIDs, titleToColumnID: titleToColumnID)
                : []
            var props: [String: PolyglotJSONValue] = [
                "columns": .array(columns),
                "rows": .array(rows),
            ]
            if let filterRaw = parsed.named["filter"], let filterBinding = parseBindingExpression(filterRaw) {
                props["filterBinding"] = .object([
                    "projectionKey": .string(filterBinding.projectionKey),
                    "scope": .string(filterBinding.scope.rawValue),
                    "jsonPath": .string(filterBinding.jsonPath),
                ])
            }
            for key in ["selectedRowID", "sortColumnID", "sortDirection", "emptyTitle", "emptyMessage"] {
                if let val = parsed.named[key] {
                    props[key] = .string(unquote(val))
                }
            }
            let command = parseCommandTrigger(from: parsed.named, nodeID: nodeID)
            return PolyglotPanelNode(
                id: nodeID,
                kind: .dataTable,
                title: title,
                binding: rowsBinding,
                command: command,
                props: props
            )

        case "splitpane", "split":
            let parsed = parseArgs(args)
            var children: [PolyglotPanelNode] = []
            if let first = parsed.positional.first, first.trimmingCharacters(in: .whitespaces).hasPrefix("[") {
                children = parseNodeList(first, state: &state)
            } else if parsed.positional.count >= 2 {
                if let left = parseExpression(parsed.positional[0], preferredID: nil, state: &state) {
                    children.append(left)
                }
                if let right = parseExpression(parsed.positional[1], preferredID: nil, state: &state) {
                    children.append(right)
                }
            } else if let childrenRaw = parsed.named["children"] {
                children = parseNodeList(childrenRaw, state: &state)
            }
            var props: [String: PolyglotJSONValue] = [:]
            if let orientation = parsed.named["orientation"] {
                props["orientation"] = .string(unquote(orientation))
            }
            for numKey in ["secondaryWidth", "minSecondaryWidth", "maxSecondaryWidth", "mainMinWidth"] {
                if let raw = parsed.named[numKey], let num = parseJSONValue(raw).doubleValue {
                    props[numKey] = .double(num)
                }
            }
            if let collapsible = parsed.named["collapsible"], let b = parseJSONValue(collapsible).boolValue {
                props["collapsible"] = .bool(b)
            }
            return PolyglotPanelNode(
                id: nodeID,
                kind: .splitPane,
                title: parsed.named["title"].map(unquote),
                props: props.isEmpty ? nil : props,
                children: children
            )

        case "diffview", "diff":
            let parsed = parseArgs(args)
            let filePath = unquote(parsed.named["filePath"] ?? parsed.positional.first ?? "diff")
            let title = parsed.named["title"].map(unquote)
            var props: [String: PolyglotJSONValue] = ["filePath": .string(filePath)]
            if let left = parsed.named["leftLabel"] { props["leftLabel"] = .string(unquote(left)) }
            if let right = parsed.named["rightLabel"] { props["rightLabel"] = .string(unquote(right)) }
            if let hunksRaw = parsed.named["hunks"] {
                props["hunks"] = parseJSONValue(hunksRaw)
            } else if let unifiedRaw = parsed.named["unified"] ?? parsed.named["patch"] ?? parsed.positional.dropFirst().first {
                props["hunks"] = .array(parseUnifiedDiffHunks(unquote(unifiedRaw)))
            } else {
                props["hunks"] = .array([])
            }
            return PolyglotPanelNode(
                id: nodeID,
                kind: .diffView,
                title: title,
                props: props
            )

        case "form":
            let parsed = parseArgs(args)
            let title: String?
            let fieldsRaw: String
            if let first = parsed.positional.first, first.trimmingCharacters(in: .whitespaces).hasPrefix("[") {
                title = parsed.named["title"].map(unquote)
                fieldsRaw = parsed.named["fields"] ?? first
            } else {
                title = parsed.positional.first.map(unquote) ?? parsed.named["title"].map(unquote)
                fieldsRaw = parsed.named["fields"] ?? parsed.positional.dropFirst().first ?? "[]"
            }
            let fields = parseFormFields(fieldsRaw)
            var props: [String: PolyglotJSONValue] = [
                "fields": .array(fields),
                "submitLabel": .string(unquote(parsed.named["submitLabel"] ?? "Submit")),
            ]
            if let cancelLabel = parsed.named["cancelLabel"] {
                props["cancelLabel"] = .string(unquote(cancelLabel))
            }
            if let replyID = (parsed.named["onReply"] ?? parsed.named["reply"]).map(unquote)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !replyID.isEmpty {
                props["replyActionID"] = .string(replyID)
            }
            if let summaryRaw = parsed.named["summary"] {
                props["replySummary"] = .string(unquote(summaryRaw))
            }
            let command = parseCommandTrigger(from: parsed.named, nodeID: nodeID)
            return PolyglotPanelNode(
                id: nodeID,
                kind: .form,
                title: title,
                command: command,
                props: props
            )

        case "streamlog", "log":
            let parsed = parseArgs(args)
            let title: String
            let entriesRaw: String
            if let first = parsed.positional.first, first.trimmingCharacters(in: .whitespaces).hasPrefix("[") {
                title = unquote(parsed.named["title"] ?? "Stream Log")
                entriesRaw = parsed.named["entries"] ?? first
            } else {
                title = unquote(parsed.positional.first ?? parsed.named["title"] ?? "Stream Log")
                entriesRaw = parsed.named["entries"] ?? parsed.positional.dropFirst().first ?? "[]"
            }
            let binding = parsed.named["bind"].flatMap { parseBindingExpression($0) }
                ?? parseBindingExpression(entriesRaw)
            let entries = binding == nil ? parseStreamLogEntries(entriesRaw) : []
            let followTail = parsed.named["followTail"].flatMap { parseJSONValue($0).boolValue } ?? true
            let maxVisibleLines = parsed.named["maxVisibleLines"].flatMap { parseJSONValue($0).intValue } ?? 12
            let props: [String: PolyglotJSONValue] = [
                "runID": .string(unquote(parsed.named["runID"] ?? nodeID)),
                "followTail": .bool(followTail),
                "maxVisibleLines": .int(max(1, min(maxVisibleLines, 200))),
                "entries": .array(entries),
            ]
            let command = parseCommandTrigger(from: parsed.named, nodeID: nodeID)
            return PolyglotPanelNode(
                id: nodeID,
                kind: .streamLog,
                title: title,
                binding: binding,
                command: command,
                props: props
            )

        case "choice":
            let parsed = parseArgs(args)
            let prompt: String
            let optionsRaw: String
            if let first = parsed.positional.first, first.trimmingCharacters(in: .whitespaces).hasPrefix("[") {
                prompt = unquote(parsed.named["prompt"] ?? parsed.named["title"] ?? "Choose")
                optionsRaw = parsed.named["options"] ?? first
            } else {
                prompt = unquote(parsed.positional.first ?? parsed.named["prompt"] ?? parsed.named["title"] ?? "Choose")
                optionsRaw = parsed.named["options"] ?? parsed.positional.dropFirst().first ?? "[]"
            }
            let options = parsePanelOptionItems(optionsRaw)
            let action = unquote(parsed.named["action"] ?? "Select")
            let command = parseCommandTrigger(from: parsed.named, nodeID: nodeID)
            return PolyglotPanelNode(
                id: nodeID,
                kind: .choice,
                title: prompt,
                command: command,
                props: [
                    "prompt": .string(prompt),
                    "options": .array(options),
                    "action": .string(action),
                ]
            )

        case "confirm":
            let parsed = parseArgs(args)
            let label = unquote(parsed.positional.first ?? parsed.named["label"] ?? parsed.named["title"] ?? "Confirm…")
            let question = unquote(parsed.positional.dropFirst().first ?? parsed.named["question"] ?? parsed.named["text"] ?? "Are you sure?")
            let verb = unquote(parsed.named["verb"] ?? "Confirm")
            let command = parseCommandTrigger(from: parsed.named, nodeID: nodeID)
            return PolyglotPanelNode(
                id: nodeID,
                kind: .confirm,
                title: label,
                text: question,
                command: command,
                props: [
                    "label": .string(label),
                    "question": .string(question),
                    "verb": .string(verb),
                ]
            )

        case "search":
            let parsed = parseArgs(args)
            let prompt: String
            let optionsRaw: String
            if let first = parsed.positional.first, first.trimmingCharacters(in: .whitespaces).hasPrefix("[") {
                prompt = unquote(parsed.named["prompt"] ?? parsed.named["title"] ?? "Search")
                optionsRaw = parsed.named["options"] ?? first
            } else {
                prompt = unquote(parsed.positional.first ?? parsed.named["prompt"] ?? parsed.named["title"] ?? "Search")
                optionsRaw = parsed.named["options"] ?? parsed.positional.dropFirst().first ?? "[]"
            }
            let options = parsePanelOptionItems(optionsRaw)
            let query = unquote(parsed.named["query"] ?? "")
            let action = unquote(parsed.named["action"] ?? "Select")
            let binding = parsed.named["bind"].flatMap { parseBindingExpression($0) }
            let command = parseCommandTrigger(from: parsed.named, nodeID: nodeID)
            return PolyglotPanelNode(
                id: nodeID,
                kind: .search,
                title: prompt,
                binding: binding,
                command: command,
                props: [
                    "prompt": .string(prompt),
                    "query": .string(query),
                    "options": .array(options),
                    "action": .string(action),
                ]
            )

        case "person":
            let parsed = parseArgs(args)
            let label = unquote(parsed.positional.first ?? parsed.named["label"] ?? parsed.named["name"] ?? nodeID)
            let detail = parsed.positional.dropFirst().first.map(unquote) ?? parsed.named["detail"].map(unquote) ?? parsed.named["role"].map(unquote)
            var props: [String: PolyglotJSONValue] = [
                "id": .string(unquote(parsed.named["id"] ?? label.lowercased().replacingOccurrences(of: " ", with: "-"))),
                "label": .string(label),
            ]
            if let detail, !detail.isEmpty { props["detail"] = .string(detail) }
            if let status = parsed.named["status"] { props["status"] = .string(unquote(status)) }
            if let statusText = parsed.named["statusText"] { props["statusText"] = .string(unquote(statusText)) }
            if let handle = parsed.named["handle"] { props["handle"] = .string(unquote(handle)) }
            if let contacts = parsed.named["contacts"] { props["contacts"] = parseJSONValue(contacts) }
            let command = parseCommandTrigger(from: parsed.named, nodeID: nodeID)
            return PolyglotPanelNode(
                id: nodeID,
                kind: .person,
                title: label,
                text: detail,
                command: command,
                props: props
            )

        default:
            return nil
        }
    }

    @inline(never)
    private static func parsePhase3WorkflowAndCodeNode(
        lowered: String,
        nodeID: String,
        args: [String],
        state: inout ResolutionState
    ) -> PolyglotPanelNode? {
        switch lowered {
        case "checklist":
            let parsed = parseArgs(args)
            let title: String?
            let itemsRaw: String
            if let first = parsed.positional.first, first.trimmingCharacters(in: .whitespaces).hasPrefix("[") {
                title = parsed.named["title"].map(unquote)
                itemsRaw = parsed.named["items"] ?? first
            } else {
                title = parsed.positional.first.map(unquote) ?? parsed.named["title"].map(unquote)
                itemsRaw = parsed.named["items"] ?? parsed.positional.dropFirst().first ?? "[]"
            }
            let items = parseChecklistItems(itemsRaw)
            var props: [String: PolyglotJSONValue] = ["items": .array(items)]
            if let bulk = parsed.named["allowBulkActions"], let b = parseJSONValue(bulk).boolValue {
                props["allowBulkActions"] = .bool(b)
            }
            if let actionLabel = parsed.named["actionLabel"] {
                props["actionLabel"] = .string(unquote(actionLabel))
            }
            let command = parseCommandTrigger(from: parsed.named, nodeID: nodeID)
            return PolyglotPanelNode(id: nodeID, kind: .checklist, title: title, command: command, props: props)

        case "stepper", "wizard":
            let parsed = parseArgs(args)
            let title: String?
            let stepsRaw: String
            if let first = parsed.positional.first, first.trimmingCharacters(in: .whitespaces).hasPrefix("[") {
                title = parsed.named["title"].map(unquote)
                stepsRaw = parsed.named["steps"] ?? first
            } else {
                title = parsed.positional.first.map(unquote) ?? parsed.named["title"].map(unquote)
                stepsRaw = parsed.named["steps"] ?? parsed.positional.dropFirst().first ?? "[]"
            }
            var props: [String: PolyglotJSONValue] = ["steps": parseJSONValue(stepsRaw)]
            for strKey in ["previousLabel", "nextLabel", "finishLabel"] {
                if let val = parsed.named[strKey] { props[strKey] = .string(unquote(val)) }
            }
            if let initial = parsed.named["currentStep"] ?? parsed.named["initialStep"],
               let idx = parseJSONValue(initial).intValue {
                props["currentStep"] = .int(idx)
            }
            let children: [PolyglotPanelNode]? = parsed.named["children"].map { parseNodeOrList($0, state: &state) }
            let command = parseCommandTrigger(from: parsed.named, nodeID: nodeID)
            return PolyglotPanelNode(
                id: nodeID,
                kind: .stepper,
                title: title,
                command: command,
                props: props,
                children: (children?.isEmpty ?? true) ? nil : children
            )

        case "keyvalue", "kv", "properties":
            let parsed = parseArgs(args)
            let title: String?
            let itemsRaw: String
            if let first = parsed.positional.first,
               first.trimmingCharacters(in: .whitespaces).hasPrefix("[") || first.trimmingCharacters(in: .whitespaces).hasPrefix("{") {
                title = parsed.named["title"].map(unquote)
                itemsRaw = parsed.named["items"] ?? parsed.named["pairs"] ?? first
            } else {
                title = parsed.positional.first.map(unquote) ?? parsed.named["title"].map(unquote)
                itemsRaw = parsed.named["items"] ?? parsed.named["pairs"] ?? parsed.positional.dropFirst().first ?? "[]"
            }
            var props: [String: PolyglotJSONValue] = [:]
            if itemsRaw.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("{") {
                props["pairs"] = parseJSONValue(itemsRaw)
            } else {
                props["items"] = .array(parseKeyValueItems(itemsRaw))
            }
            if let cols = parsed.named["columns"], let c = parseJSONValue(cols).intValue {
                props["columns"] = .int(c)
            }
            return PolyglotPanelNode(id: nodeID, kind: .keyValue, title: title, props: props)

        case "progress", "gauge":
            let parsed = parseArgs(args)
            let title = parsed.positional.first.map(unquote) ?? parsed.named["title"].map(unquote) ?? parsed.named["label"].map(unquote)
            var props: [String: PolyglotJSONValue] = [:]
            if let valRaw = parsed.named["value"] ?? parsed.positional.dropFirst().first,
               let num = parseJSONValue(valRaw).doubleValue {
                props["value"] = .double(num)
            }
            if let totalRaw = parsed.named["total"] ?? parsed.named["max"],
               let num = parseJSONValue(totalRaw).doubleValue {
                props["total"] = .double(num)
            }
            let defaultStyle = lowered == "gauge" ? "radial" : "bar"
            let styleRaw = parsed.named["style"] ?? parsed.named["variant"] ?? defaultStyle
            props["style"] = .string(PanelProgressStyle.parse(unquote(styleRaw)).rawValue)
            if let detail = parsed.named["detail"] { props["detail"] = .string(unquote(detail)) }
            if let warn = parsed.named["warningThreshold"], let n = parseJSONValue(warn).doubleValue {
                props["warningThreshold"] = .double(n)
            }
            if let danger = parsed.named["dangerThreshold"], let n = parseJSONValue(danger).doubleValue {
                props["dangerThreshold"] = .double(n)
            }
            let tone = parsed.named["tone"].flatMap { PolyglotTone.parse(unquote($0)) }
            return PolyglotPanelNode(id: nodeID, kind: .progress, title: title, tone: tone, props: props)

        case "treeview", "tree":
            let parsed = parseArgs(args)
            let title: String?
            let itemsRaw: String
            if let first = parsed.positional.first, first.trimmingCharacters(in: .whitespaces).hasPrefix("[") {
                title = parsed.named["title"].map(unquote)
                itemsRaw = parsed.named["items"] ?? parsed.named["nodes"] ?? first
            } else {
                title = parsed.positional.first.map(unquote) ?? parsed.named["title"].map(unquote)
                itemsRaw = parsed.named["items"] ?? parsed.named["nodes"] ?? parsed.positional.dropFirst().first ?? "[]"
            }
            var props: [String: PolyglotJSONValue] = ["items": parseJSONValue(itemsRaw)]
            if let selected = parsed.named["selectedID"] { props["selectedID"] = .string(unquote(selected)) }
            let command = parseCommandTrigger(from: parsed.named, nodeID: nodeID)
            return PolyglotPanelNode(id: nodeID, kind: .treeView, title: title, command: command, props: props)

        case "kanban", "board":
            let parsed = parseArgs(args)
            let title: String?
            let colsRaw: String
            if let first = parsed.positional.first, first.trimmingCharacters(in: .whitespaces).hasPrefix("[") {
                title = parsed.named["title"].map(unquote)
                colsRaw = parsed.named["columns"] ?? first
            } else {
                title = parsed.positional.first.map(unquote) ?? parsed.named["title"].map(unquote)
                colsRaw = parsed.named["columns"] ?? parsed.positional.dropFirst().first ?? "[]"
            }
            let command = parseCommandTrigger(from: parsed.named, nodeID: nodeID)
            return PolyglotPanelNode(
                id: nodeID,
                kind: .kanban,
                title: title,
                command: command,
                props: ["columns": parseJSONValue(colsRaw)]
            )

        case "codeblock", "code":
            let parsed = parseArgs(args)
            let code: String
            let language: String
            if parsed.positional.count >= 2 && parsed.named["code"] == nil {
                language = unquote(parsed.positional[0])
                code = unquote(parsed.positional[1])
            } else {
                code = unquote(parsed.named["code"] ?? parsed.positional.first ?? "")
                language = unquote(parsed.named["language"] ?? parsed.named["lang"] ?? "")
            }
            var props: [String: PolyglotJSONValue] = [
                "code": .string(code),
                "language": .string(language),
            ]
            if let nums = parsed.named["showLineNumbers"] ?? parsed.named["lineNumbers"],
               let b = parseJSONValue(nums).boolValue {
                props["showLineNumbers"] = .bool(b)
            }
            if let wrap = parsed.named["wrapLines"], let b = parseJSONValue(wrap).boolValue {
                props["wrapLines"] = .bool(b)
            }
            if let maxLines = parsed.named["maxLines"], let n = parseJSONValue(maxLines).intValue {
                props["maxLines"] = .int(n)
            }
            return PolyglotPanelNode(
                id: nodeID,
                kind: .codeBlock,
                title: parsed.named["title"].map(unquote),
                text: code,
                props: props
            )

        case "markdown", "md":
            let parsed = parseArgs(args)
            let markdown = unquote(parsed.named["markdown"] ?? parsed.named["content"] ?? parsed.positional.first ?? "")
            var props: [String: PolyglotJSONValue] = ["markdown": .string(markdown)]
            if let plain = parsed.named["plain"], let b = parseJSONValue(plain).boolValue {
                props["plain"] = .bool(b)
            }
            return PolyglotPanelNode(
                id: nodeID,
                kind: .markdown,
                title: parsed.named["title"].map(unquote),
                text: markdown,
                props: props
            )

        default:
            return nil
        }
    }

    @inline(never)
    private static func parsePhase3MediaNode(
        lowered: String,
        nodeID: String,
        args: [String],
        state: inout ResolutionState
    ) -> PolyglotPanelNode? {
        switch lowered {
        case "image", "img":
            let parsed = parseArgs(args)
            let path = unquote(parsed.named["path"] ?? parsed.named["src"] ?? parsed.named["url"] ?? parsed.positional.first ?? "")
            let caption = parsed.named["caption"].map(unquote) ?? parsed.named["title"].map(unquote) ?? parsed.positional.dropFirst().first.map(unquote)
            var props: [String: PolyglotJSONValue] = ["path": .string(path)]
            if let caption, !caption.isEmpty { props["caption"] = .string(caption) }
            if let alt = parsed.named["alt"] { props["alt"] = .string(unquote(alt)) }
            if let aspect = parsed.named["aspectMode"] { props["aspectMode"] = .string(unquote(aspect)) }
            if let maxH = parsed.named["maxHeight"] ?? parsed.named["height"], let h = parseJSONValue(maxH).doubleValue {
                props["maxHeight"] = .double(h)
            }
            return PolyglotPanelNode(id: nodeID, kind: .image, title: caption, props: props)

        case "beforeafter", "imagediff", "compare":
            let parsed = parseArgs(args)
            let beforePath = unquote(parsed.named["beforePath"] ?? parsed.named["before"] ?? parsed.positional.first ?? "")
            let afterPath = unquote(parsed.named["afterPath"] ?? parsed.named["after"] ?? parsed.positional.dropFirst().first ?? "")
            var props: [String: PolyglotJSONValue] = [
                "beforePath": .string(beforePath),
                "afterPath": .string(afterPath),
            ]
            if let bLabel = parsed.named["beforeLabel"] { props["beforeLabel"] = .string(unquote(bLabel)) }
            if let aLabel = parsed.named["afterLabel"] { props["afterLabel"] = .string(unquote(aLabel)) }
            if let split = parsed.named["initialSplit"], let s = parseJSONValue(split).doubleValue {
                props["initialSplit"] = .double(s)
            }
            if let h = parsed.named["height"], let d = parseJSONValue(h).doubleValue {
                props["height"] = .double(d)
            }
            return PolyglotPanelNode(
                id: nodeID,
                kind: .beforeAfter,
                title: parsed.named["title"].map(unquote),
                props: props
            )

        case "carousel", "gallery":
            let parsed = parseArgs(args)
            let title: String?
            let rawList: String
            if let first = parsed.positional.first, first.trimmingCharacters(in: .whitespaces).hasPrefix("[") {
                title = parsed.named["title"].map(unquote)
                rawList = first
            } else {
                title = parsed.positional.first.map(unquote) ?? parsed.named["title"].map(unquote)
                rawList = parsed.positional.dropFirst().first ?? parsed.named["children"] ?? parsed.named["items"] ?? "[]"
            }
            let parsedChildren = parseNodeList(rawList, state: &state)
            var props: [String: PolyglotJSONValue] = [:]
            if parsedChildren.isEmpty {
                props["items"] = parseJSONValue(rawList)
            }
            if let pageSize = parsed.named["pageSize"], let p = parseJSONValue(pageSize).intValue {
                props["pageSize"] = .int(p)
            }
            if let itemLabel = parsed.named["itemLabel"] {
                props["itemLabel"] = .string(unquote(itemLabel))
            }
            return PolyglotPanelNode(
                id: nodeID,
                kind: .carousel,
                title: title,
                props: props.isEmpty ? nil : props,
                children: parsedChildren.isEmpty ? nil : parsedChildren
            )

        case "documentpreview", "docpreview", "preview":
            let parsed = parseArgs(args)
            let path = unquote(parsed.named["path"] ?? parsed.named["filePath"] ?? parsed.positional.first ?? "")
            let title = parsed.named["title"].map(unquote) ?? parsed.positional.dropFirst().first.map(unquote)
            return PolyglotPanelNode(
                id: nodeID,
                kind: .documentPreview,
                title: title,
                props: ["path": .string(path)]
            )

        default:
            return nil
        }
    }

    @inline(never)
    private static func parseFallbackCustomNode(
        typeName: String,
        nodeID: String,
        args: [String],
        state: inout ResolutionState
    ) -> PolyglotPanelNode? {
        let parsed = parseArgs(args)
        let title = parsed.named["title"].map(unquote) ?? parsed.positional.first.map(unquote)
        let text = parsed.named["text"].map(unquote) ?? parsed.positional.dropFirst().first.map(unquote)
        let tone = parsed.named["tone"].flatMap { PolyglotTone.parse(unquote($0)) }
        let command = parseCommandTrigger(from: parsed.named, nodeID: nodeID)
        let children: [PolyglotPanelNode]?
        if let childrenRaw = parsed.named["children"] {
            children = parseNodeOrList(childrenRaw, state: &state)
        } else {
            children = nil
        }
        var props: [String: PolyglotJSONValue] = [:]
        let reservedKeys: Set<String> = ["title", "text", "tone", "children", "command", "commandID", "safety"]
        for (key, rawVal) in parsed.named where !reservedKeys.contains(key) {
            props[key] = parseJSONValue(rawVal)
        }
        return PolyglotPanelNode(
            id: nodeID,
            kind: PolyglotPanelComponentKind(rawValue: typeName),
            title: title,
            text: text,
            tone: tone,
            command: command,
            props: props.isEmpty ? nil : props,
            children: children
        )
    }

    // MARK: - Reactive Binding Expression Parser ($state.* / $workshop.* / $plugin.*)

    /// All 17 canonical Workshop projection keys sorted longest-first so dotted projection names
    /// (such as `workshop.monitoring.health` or `workshop.ade.review.status`) split cleanly from JSON field paths.
    public static let canonicalWorkshopProjectionKeys: [String] = [
        "workshop.plugins.capability.health",
        "workshop.saga.coordinator.health",
        "workshop.domain.events.health",
        "workshop.planner.engine.health",
        "workshop.slot.circuit.health",
        "workshop.ade.review.status",
        "workshop.turn.broker.health",
        "workshop.workbench.topology",
        "workshop.spi-feature-matrix",
        "workshop.monitoring.health",
        "workshop.verification.loop",
        "workshop.security.posture",
        "workshop.active-project",
        "workshop.terminal-wall",
        "workshop.worktrees",
        "workshop.northstar",
        "workshop.settings",
    ]

    /// Parses a reactive OpenUI Lang binding reference (`$state.<path>`, `$workshop.<projection>.<path>`,
    /// or `$plugin.<id>.<slice>.<path>`) into a `PanelProjectionBinding`.
    public static func parseBindingExpression(
        _ raw: String,
        fallback: String? = nil
    ) -> PanelProjectionBinding? {
        let candidate = unquote(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        guard candidate.hasPrefix("$") else { return nil }

        if candidate == "$state" {
            return PanelProjectionBinding(
                projectionKey: "$state",
                scope: .session,
                jsonPath: "$",
                fallbackText: fallback
            )
        }
        if candidate.hasPrefix("$state.") {
            let fieldPath = String(candidate.dropFirst("$state.".count))
            guard !fieldPath.isEmpty else { return nil }
            return PanelProjectionBinding(
                projectionKey: "$state",
                scope: .session,
                jsonPath: "$.\(fieldPath)",
                fallbackText: fallback
            )
        }
        if candidate.hasPrefix("$workshop.") {
            let withoutDollar = String(candidate.dropFirst()) // "workshop...."
            for canonicalKey in canonicalWorkshopProjectionKeys {
                if withoutDollar == canonicalKey {
                    return PanelProjectionBinding(
                        projectionKey: canonicalKey,
                        scope: .global,
                        jsonPath: "$",
                        fallbackText: fallback
                    )
                }
                if withoutDollar.hasPrefix(canonicalKey + ".") {
                    let tail = String(withoutDollar.dropFirst(canonicalKey.count + 1))
                    return PanelProjectionBinding(
                        projectionKey: canonicalKey,
                        scope: .global,
                        jsonPath: tail.isEmpty ? "$" : "$.\(tail)",
                        fallbackText: fallback
                    )
                }
            }
            let segments = withoutDollar.split(separator: ".", maxSplits: 2).map(String.init)
            guard segments.count >= 2 else { return nil }
            let key = "\(segments[0]).\(segments[1])"
            let jsonPath = segments.count == 3 && !segments[2].isEmpty ? "$.\(segments[2])" : "$"
            return PanelProjectionBinding(
                projectionKey: key,
                scope: .global,
                jsonPath: jsonPath,
                fallbackText: fallback
            )
        }
        if candidate.hasPrefix("$plugin.") {
            let withoutDollar = String(candidate.dropFirst()) // "plugin.<id>.<slice>[.<path>]"
            let segments = withoutDollar.split(separator: ".", maxSplits: 3).map(String.init)
            guard segments.count >= 3 else { return nil }
            let key = "\(segments[0]).\(segments[1]).\(segments[2])"
            let jsonPath = segments.count == 4 && !segments[3].isEmpty ? "$.\(segments[3])" : "$"
            return PanelProjectionBinding(
                projectionKey: key,
                scope: .project,
                jsonPath: jsonPath,
                fallbackText: fallback
            )
        }
        return nil
    }

    // MARK: - Child & Structured Prop Parsers

    private static func parseNodeOrList(
        _ raw: String,
        state: inout ResolutionState
    ) -> [PolyglotPanelNode] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") {
            return parseNodeList(trimmed, state: &state)
        }
        if let single = parseExpression(trimmed, preferredID: nil, state: &state) {
            return [single]
        }
        return []
    }

    private static func parseNodeList(
        _ raw: String,
        state: inout ResolutionState
    ) -> [PolyglotPanelNode] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("["), trimmed.hasSuffix("]") else { return [] }
        let inner = String(trimmed.dropFirst().dropLast())
        return splitTopLevel(inner, separator: ",").compactMap { element in
            parseExpression(element, preferredID: nil, state: &state)
        }
    }

    private static func parseCommandTrigger(
        from named: [String: String],
        fallbackCommandID: String? = nil,
        nodeID: String
    ) -> PanelCommandTrigger? {
        let rawCmd = named["command"] ?? named["commandID"]
        let commandID: String
        if let rawCmd {
            commandID = unquote(rawCmd).trimmingCharacters(in: .whitespacesAndNewlines)
        } else if let fallback = fallbackCommandID?.trimmingCharacters(in: .whitespacesAndNewlines), !fallback.isEmpty {
            commandID = fallback
        } else {
            return nil
        }
        guard !commandID.isEmpty else { return nil }
        let safety = named["safety"].flatMap { PanelCommandSafety(rawValue: unquote($0)) } ?? .standard
        return PanelCommandTrigger(
            commandID: commandID,
            pluginID: "helms.assistant",
            surfaceID: nodeID,
            safety: safety
        )
    }

    private static func parseChecklistItems(_ raw: String) -> [PolyglotJSONValue] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("["), trimmed.hasSuffix("]") else { return [] }
        let inner = String(trimmed.dropFirst().dropLast())
        return splitTopLevel(inner, separator: ",").enumerated().compactMap { index, item in
            let t = item.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.hasPrefix("{") && t.hasSuffix("}") {
                var obj = parseJSONValue(t).objectValue ?? [:]
                if obj["id"] == nil { obj["id"] = .string("item-\(index)") }
                return .object(obj)
            }
            if t.hasPrefix("(") && t.hasSuffix(")") {
                let parts = splitTopLevel(String(t.dropFirst().dropLast()), separator: ",")
                guard let first = parts.first else { return nil }
                var map: [String: PolyglotJSONValue] = [
                    "id": .string("item-\(index)"),
                    "label": .string(unquote(first)),
                ]
                if parts.count >= 2, let b = parseJSONValue(parts[1]).boolValue {
                    map["checked"] = .bool(b)
                } else if parts.count >= 2 {
                    map["detail"] = .string(unquote(parts[1]))
                }
                if parts.count >= 3 {
                    map["detail"] = .string(unquote(parts[2]))
                }
                return .object(map)
            }
            let text = unquote(t)
            guard !text.isEmpty else { return nil }
            return .object(["id": .string("item-\(index)"), "label": .string(text), "checked": .bool(false)])
        }
    }

    private static func parseKeyValueItems(_ raw: String) -> [PolyglotJSONValue] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("["), trimmed.hasSuffix("]") else { return [] }
        let inner = String(trimmed.dropFirst().dropLast())
        return splitTopLevel(inner, separator: ",").enumerated().compactMap { index, item in
            let t = item.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.hasPrefix("{") && t.hasSuffix("}") {
                return parseJSONValue(t)
            }
            if t.hasPrefix("(") && t.hasSuffix(")") {
                let parts = splitTopLevel(String(t.dropFirst().dropLast()), separator: ",")
                guard parts.count >= 2 else { return nil }
                var map: [String: PolyglotJSONValue] = [
                    "id": .string("kv-\(index)"),
                    "key": .string(unquote(parts[0])),
                    "value": .string(unquote(parts[1])),
                ]
                if parts.count >= 3 {
                    let rawTone = unquote(parts[2])
                    if let parsedTone = PolyglotTone.parse(rawTone) {
                        map["tone"] = .string(parsedTone.rawValue)
                    }
                }
                return .object(map)
            }
            return nil
        }
    }

    private static func parseChartPoints(_ raw: String) -> [PolyglotJSONValue] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("["), trimmed.hasSuffix("]") else { return [] }
        let inner = String(trimmed.dropFirst().dropLast())
        return splitTopLevel(inner, separator: ",").compactMap { item in
            let t = item.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.hasPrefix("{") && t.hasSuffix("}") {
                return parseJSONValue(t)
            }
            guard t.hasPrefix("("), t.hasSuffix(")") else { return nil }
            let pair = splitTopLevel(String(t.dropFirst().dropLast()), separator: ",")
            guard pair.count >= 2 else { return nil }
            let label = unquote(pair[0])
            let value = Double(pair[1].trimmingCharacters(in: .whitespaces)) ?? 0
            var map: [String: PolyglotJSONValue] = ["label": .string(label), "value": .double(value)]
            if pair.count >= 3 {
                map["series"] = .string(unquote(pair[2]))
            }
            return .object(map)
        }
    }

    private static func parseTimelineItems(_ raw: String) -> [PolyglotJSONValue] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("["), trimmed.hasSuffix("]") else { return [] }
        let inner = String(trimmed.dropFirst().dropLast())
        return splitTopLevel(inner, separator: ",").compactMap { item in
            let t = item.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.hasPrefix("{") && t.hasSuffix("}") {
                return parseJSONValue(t)
            }
            guard t.hasPrefix("("), t.hasSuffix(")") else {
                let text = unquote(t)
                return text.isEmpty ? nil : .object(["title": .string(text)])
            }
            let parts = splitTopLevel(String(t.dropFirst().dropLast()), separator: ",")
            guard let first = parts.first else { return nil }
            var map: [String: PolyglotJSONValue] = ["title": .string(unquote(first))]
            if parts.count >= 2 { map["detail"] = .string(unquote(parts[1])) }
            if parts.count >= 3 {
                let rawTone = unquote(parts[2])
                let resolved = PolyglotTone.parse(rawTone)?.rawValue ?? rawTone
                map["tone"] = .string(resolved)
            }
            return .object(map)
        }
    }

    private static func parseActionItems(_ raw: String) -> [PolyglotJSONValue] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("["), trimmed.hasSuffix("]") else { return [] }
        let inner = String(trimmed.dropFirst().dropLast())
        return splitTopLevel(inner, separator: ",").enumerated().compactMap { index, item in
            let t = item.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.hasPrefix("{") && t.hasSuffix("}") {
                var obj = parseJSONValue(t).objectValue ?? [:]
                if obj["id"] == nil { obj["id"] = .string("action-\(index)") }
                if obj["replyActionID"] == nil,
                   let replyStr = (obj["reply"] ?? obj["onReply"])?.stringValue,
                   !replyStr.isEmpty {
                    obj["replyActionID"] = .string(replyStr)
                }
                if obj["commandID"] == nil, let cmdStr = obj["command"]?.stringValue, !cmdStr.isEmpty {
                    obj["commandID"] = .string(cmdStr)
                }
                if obj["arguments"] == nil, let payloadVal = obj["payload"] {
                    obj["arguments"] = payloadVal
                }
                if obj["primary"] == nil {
                    obj["primary"] = .bool(index == 0)
                }
                return .object(obj)
            }
            guard t.hasPrefix("("), t.hasSuffix(")") else {
                let label = unquote(t)
                guard !label.isEmpty else { return nil }
                return .object([
                    "id": .string("action-\(index)"),
                    "label": .string(label),
                    "primary": .bool(index == 0),
                ])
            }
            let parts = splitTopLevel(String(t.dropFirst().dropLast()), separator: ",")
            let parsedTuple = parseArgs(parts)
            guard let labelRaw = parsedTuple.positional.first ?? parsedTuple.named["label"] else { return nil }
            let isPrimary = parsedTuple.named["primary"].flatMap { parseJSONValue($0).boolValue } ?? (index == 0)
            var map: [String: PolyglotJSONValue] = [
                "id": .string(parsedTuple.named["id"].map(unquote) ?? "action-\(index)"),
                "label": .string(unquote(labelRaw)),
                "primary": .bool(isPrimary),
            ]
            if let replyRaw = parsedTuple.named["reply"] ?? parsedTuple.named["onReply"] {
                let replyID = unquote(replyRaw).trimmingCharacters(in: .whitespacesAndNewlines)
                if !replyID.isEmpty {
                    map["replyActionID"] = .string(replyID)
                }
            } else if let cmdRaw = parsedTuple.named["command"] ?? parsedTuple.named["commandID"] {
                let cmdID = unquote(cmdRaw).trimmingCharacters(in: .whitespacesAndNewlines)
                if !cmdID.isEmpty {
                    map["commandID"] = .string(cmdID)
                }
            } else if parsedTuple.positional.count >= 2 {
                let second = parsedTuple.positional[1].trimmingCharacters(in: .whitespacesAndNewlines)
                if !second.hasPrefix("{") {
                    map["commandID"] = .string(unquote(second))
                }
            }
            if let safetyRaw = parsedTuple.named["safety"] {
                map["safety"] = .string(unquote(safetyRaw))
            }
            if let summaryRaw = parsedTuple.named["summary"] {
                map["replySummary"] = .string(unquote(summaryRaw))
            }
            if let argsRaw = parsedTuple.named["arguments"] ?? parsedTuple.named["payload"] {
                map["arguments"] = parseJSONValue(argsRaw)
            } else if let objectPositional = parsedTuple.positional.dropFirst().first(where: {
                let trimmedVal = $0.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmedVal.hasPrefix("{") && trimmedVal.hasSuffix("}")
            }) {
                map["arguments"] = parseJSONValue(objectPositional)
            }
            return .object(map)
        }
    }

    private static func parseDataTableColumns(_ raw: String) -> [PolyglotJSONValue] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("["), trimmed.hasSuffix("]") else { return [] }
        let inner = String(trimmed.dropFirst().dropLast())
        var usedIDs = Set<String>()
        func uniqueColumnID(_ base: String) -> String {
            var candidate = base
            var suffix = 2
            while !usedIDs.insert(candidate).inserted {
                candidate = "\(base)_\(suffix)"
                suffix += 1
            }
            return candidate
        }
        return splitTopLevel(inner, separator: ",").enumerated().compactMap { index, item in
            let t = item.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.hasPrefix("{") && t.hasSuffix("}") {
                var obj = parseJSONValue(t).objectValue ?? [:]
                let title = obj["title"]?.stringValue ?? obj["id"]?.stringValue ?? "Column \(index + 1)"
                let baseID = obj["id"]?.stringValue ?? sanitizeKey(title, fallback: "col-\(index)")
                obj["id"] = .string(uniqueColumnID(baseID))
                obj["title"] = .string(title)
                if obj["minWidth"] == nil { obj["minWidth"] = .int(120) }
                if obj["priority"] == nil { obj["priority"] = .int(1) }
                if obj["sortable"] == nil { obj["sortable"] = .bool(false) }
                return .object(obj)
            }
            if t.hasPrefix("(") && t.hasSuffix(")") {
                let parts = splitTopLevel(String(t.dropFirst().dropLast()), separator: ",")
                guard let first = parts.first else { return nil }
                let id = uniqueColumnID(unquote(first))
                let title = parts.count >= 2 ? unquote(parts[1]) : id
                return .object([
                    "id": .string(id),
                    "title": .string(title),
                    "minWidth": .int(120),
                    "priority": .int(1),
                    "sortable": .bool(true),
                ])
            }
            let title = unquote(t)
            guard !title.isEmpty else { return nil }
            return .object([
                "id": .string(uniqueColumnID(sanitizeKey(title, fallback: "col-\(index)"))),
                "title": .string(title),
                "minWidth": .int(120),
                "priority": .int(1),
                "sortable": .bool(true),
            ])
        }
    }

    private static func parseDataTableRows(
        _ raw: String,
        columnIDs: [String],
        titleToColumnID: [String: String] = [:]
    ) -> [PolyglotJSONValue] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("["), trimmed.hasSuffix("]") else { return [] }
        let inner = String(trimmed.dropFirst().dropLast())
        let knownIDs = Set(columnIDs)
        func canonicalCellKey(_ key: String) -> String {
            if knownIDs.contains(key) { return key }
            if let mapped = titleToColumnID[key] ?? titleToColumnID[key.lowercased()] {
                return mapped
            }
            return key
        }
        return splitTopLevel(inner, separator: ",").enumerated().compactMap { index, item in
            let t = item.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.hasPrefix("{") && t.hasSuffix("}") {
                var obj = parseJSONValue(t).objectValue ?? [:]
                let rowID = obj["id"]?.stringValue ?? "row-\(index)"
                obj["id"] = .string(rowID)
                if let existingCells = obj["cells"]?.objectValue {
                    var normalized: [String: PolyglotJSONValue] = [:]
                    for (k, v) in existingCells {
                        normalized[canonicalCellKey(k)] = v
                    }
                    obj["cells"] = .object(normalized)
                } else {
                    var cells: [String: PolyglotJSONValue] = [:]
                    let metaKeys: Set<String> = ["id", "statusLabel", "statusTone", "categoryTag"]
                    for (k, v) in obj where !metaKeys.contains(k) {
                        cells[canonicalCellKey(k)] = v
                    }
                    obj["cells"] = .object(cells)
                }
                if let toneRaw = obj["statusTone"]?.stringValue, let parsed = PolyglotTone.parse(toneRaw) {
                    obj["statusTone"] = .string(parsed.rawValue)
                }
                return .object(obj)
            }
            if (t.hasPrefix("[") && t.hasSuffix("]")) || (t.hasPrefix("(") && t.hasSuffix(")")) {
                let values = splitTopLevel(String(t.dropFirst().dropLast()), separator: ",").map(parseJSONValue)
                var cells: [String: PolyglotJSONValue] = [:]
                for (colIdx, val) in values.enumerated() {
                    let key = colIdx < columnIDs.count ? columnIDs[colIdx] : "col-\(colIdx)"
                    cells[key] = val
                }
                return .object([
                    "id": .string("row-\(index)"),
                    "cells": .object(cells),
                ])
            }
            return nil
        }
    }

    private static func parseUnifiedDiffHunks(_ unified: String) -> [PolyglotJSONValue] {
        let lines = unified.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var hunks: [PolyglotJSONValue] = []
        var currentHeader = "@@ -1 +1 @@"
        var currentLines: [PolyglotJSONValue] = []
        var oldNum = 1
        var newNum = 1

        func flush() {
            guard !currentLines.isEmpty else { return }
            hunks.append(.object([
                "header": .string(currentHeader),
                "lines": .array(currentLines),
            ]))
            currentLines.removeAll(keepingCapacity: true)
        }

        for line in lines {
            if line.hasPrefix("diff --git ") || line.hasPrefix("index ") || line.hasPrefix("--- ") || line.hasPrefix("+++ ") {
                continue
            } else if line.hasPrefix("@@") {
                flush()
                currentHeader = line
            } else if line.hasPrefix("+") {
                currentLines.append(.object([
                    "kind": .string("added"),
                    "newLine": .int(newNum),
                    "text": .string(String(line.dropFirst())),
                ]))
                newNum += 1
            } else if line.hasPrefix("-") {
                currentLines.append(.object([
                    "kind": .string("removed"),
                    "oldLine": .int(oldNum),
                    "text": .string(String(line.dropFirst())),
                ]))
                oldNum += 1
            } else if !line.isEmpty {
                let text = line.hasPrefix(" ") ? String(line.dropFirst()) : line
                currentLines.append(.object([
                    "kind": .string("context"),
                    "oldLine": .int(oldNum),
                    "newLine": .int(newNum),
                    "text": .string(text),
                ]))
                oldNum += 1
                newNum += 1
            }
        }
        flush()
        return hunks
    }

    private static func parseFormFields(_ raw: String) -> [PolyglotJSONValue] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("["), trimmed.hasSuffix("]") else { return [] }
        let inner = String(trimmed.dropFirst().dropLast())
        var usedIDs = Set<String>()
        func uniqueFieldID(_ base: String) -> String {
            var candidate = base
            var suffix = 2
            while !usedIDs.insert(candidate).inserted {
                candidate = "\(base)_\(suffix)"
                suffix += 1
            }
            return candidate
        }
        return splitTopLevel(inner, separator: ",").enumerated().compactMap { index, item in
            let t = item.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.hasPrefix("{") && t.hasSuffix("}") {
                var obj = parseJSONValue(t).objectValue ?? [:]
                let id = uniqueFieldID(obj["id"]?.stringValue ?? "field-\(index)")
                obj["id"] = .string(id)
                if obj["label"] == nil { obj["label"] = .string(id) }
                if obj["kind"] == nil { obj["kind"] = .string("text") }
                if obj["required"] == nil { obj["required"] = .bool(false) }
                if let rawPlaceholder = obj["placeholder"]?.stringValue,
                   rawPlaceholder.count > PanelFormFieldSpec.maxPlaceholderLength {
                    obj["placeholder"] = .string(String(rawPlaceholder.prefix(PanelFormFieldSpec.maxPlaceholderLength - 1)) + "…")
                }
                if let rawOptions = obj["options"]?.arrayValue {
                    let normalizedOptions: [PolyglotJSONValue] = rawOptions.enumerated().compactMap { optIdx, opt in
                        if let optObj = opt.objectValue {
                            let oid = optObj["id"]?.stringValue ?? optObj["label"]?.stringValue ?? "opt-\(optIdx)"
                            let olabel = optObj["label"]?.stringValue ?? oid
                            return .object(["id": .string(oid), "label": .string(olabel)])
                        }
                        if let str = opt.stringValue, !str.isEmpty {
                            return .object(["id": .string(str), "label": .string(str)])
                        }
                        return nil
                    }
                    obj["options"] = .array(normalizedOptions)
                }
                return .object(obj)
            }
            if t.hasPrefix("(") && t.hasSuffix(")") {
                let parts = splitTopLevel(String(t.dropFirst().dropLast()), separator: ",")
                guard parts.count >= 2 else { return nil }
                let id = uniqueFieldID(unquote(parts[0]))
                let label = unquote(parts[1])
                let kind = parts.count >= 3 ? unquote(parts[2]) : "text"
                return .object([
                    "id": .string(id),
                    "label": .string(label),
                    "kind": .string(kind),
                    "required": .bool(false),
                ])
            }
            return nil
        }
    }

    private static func normalizeStreamLogLevel(_ raw: String) -> String {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "debug", "trace", "verbose": return "debug"
        case "warn", "warning", "caution": return "warn"
        case "error", "err", "fail", "failed", "fatal", "critical": return "error"
        default: return "info"
        }
    }

    private static func parseStreamLogEntries(_ raw: String) -> [PolyglotJSONValue] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("["), trimmed.hasSuffix("]") else { return [] }
        let inner = String(trimmed.dropFirst().dropLast())
        return splitTopLevel(inner, separator: ",").enumerated().compactMap { index, item in
            let t = item.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.hasPrefix("{") && t.hasSuffix("}") {
                var obj = parseJSONValue(t).objectValue ?? [:]
                if obj["seq"] == nil { obj["seq"] = .int(index + 1) }
                let level = normalizeStreamLogLevel(obj["level"]?.stringValue ?? "info")
                obj["level"] = .string(level)
                if obj["text"] == nil { obj["text"] = .string("") }
                return .object(obj)
            }
            if t.hasPrefix("(") && t.hasSuffix(")") {
                let parts = splitTopLevel(String(t.dropFirst().dropLast()), separator: ",")
                guard !parts.isEmpty else { return nil }
                if parts.count == 2 {
                    return .object([
                        "seq": .int(index + 1),
                        "level": .string(normalizeStreamLogLevel(unquote(parts[0]))),
                        "text": .string(unquote(parts[1])),
                    ])
                } else if parts.count >= 3 {
                    return .object([
                        "seq": .int(index + 1),
                        "level": .string(normalizeStreamLogLevel(unquote(parts[0]))),
                        "timestamp": .string(unquote(parts[1])),
                        "text": .string(unquote(parts[2])),
                    ])
                }
            }
            let text = unquote(t)
            guard !text.isEmpty else { return nil }
            return .object([
                "seq": .int(index + 1),
                "level": .string("info"),
                "text": .string(text),
            ])
        }
    }

    private static func parsePanelOptionItems(_ raw: String) -> [PolyglotJSONValue] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("["), trimmed.hasSuffix("]") else { return [] }
        let inner = String(trimmed.dropFirst().dropLast())
        var usedIDs = Set<String>()
        func uniqueOptionID(_ base: String) -> String {
            var candidate = base
            var suffix = 2
            while !usedIDs.insert(candidate).inserted {
                candidate = "\(base)_\(suffix)"
                suffix += 1
            }
            return candidate
        }
        return splitTopLevel(inner, separator: ",").enumerated().compactMap { index, item in
            let t = item.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.hasPrefix("{") && t.hasSuffix("}") {
                var obj = parseJSONValue(t).objectValue ?? [:]
                let id = uniqueOptionID(obj["id"]?.stringValue ?? "opt-\(index)")
                obj["id"] = .string(id)
                return .object(obj)
            }
            if t.hasPrefix("(") && t.hasSuffix(")") {
                let parts = splitTopLevel(String(t.dropFirst().dropLast()), separator: ",")
                guard let first = parts.first else { return nil }
                let id = uniqueOptionID(unquote(first))
                var map: [String: PolyglotJSONValue] = [
                    "id": .string(id),
                    "label": .string(parts.count >= 2 ? unquote(parts[1]) : unquote(first)),
                ]
                if parts.count >= 3 { map["detail"] = .string(unquote(parts[2])) }
                return .object(map)
            }
            let label = unquote(t)
            guard !label.isEmpty else { return nil }
            return .object([
                "id": .string(uniqueOptionID(sanitizeKey(label, fallback: "opt-\(index)"))),
                "label": .string(label),
            ])
        }
    }

    // MARK: - Typed JSON Value Parser

    private static func parseJSONValue(_ raw: String) -> PolyglotJSONValue {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .string("") }

        if isQuotedLiteral(trimmed) {
            return .string(unquote(trimmed))
        }
        if trimmed == "true" { return .bool(true) }
        if trimmed == "false" { return .bool(false) }
        if trimmed == "null" || trimmed == "nil" { return .null }

        if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") {
            let inner = String(trimmed.dropFirst().dropLast())
            let elements = splitTopLevel(inner, separator: ",").map(parseJSONValue)
            return .array(elements)
        }
        if trimmed.hasPrefix("{") && trimmed.hasSuffix("}") {
            let inner = String(trimmed.dropFirst().dropLast())
            var dict: [String: PolyglotJSONValue] = [:]
            for pair in splitTopLevel(inner, separator: ",") {
                guard let colon = firstTopLevelColon(in: pair) else { continue }
                let rawKey = pair[..<colon].trimmingCharacters(in: .whitespacesAndNewlines)
                let rawVal = pair[pair.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
                let key = unquote(rawKey)
                guard !key.isEmpty else { continue }
                dict[key] = parseJSONValue(rawVal)
            }
            return .object(dict)
        }
        if let intVal = Int(trimmed) {
            return .int(intVal)
        }
        if let doubleVal = Double(trimmed) {
            return .double(doubleVal)
        }
        return .string(unquote(trimmed))
    }

    private struct ParsedArgs {
        var positional: [String] = []
        var named: [String: String] = [:]
    }

    private static func parseArgs(_ args: [String]) -> ParsedArgs {
        var out = ParsedArgs()
        for raw in args {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if let colon = firstTopLevelColon(in: trimmed) {
                let key = trimmed[..<colon].trimmingCharacters(in: .whitespacesAndNewlines)
                let val = trimmed[trimmed.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
                if !key.isEmpty, key.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) {
                    out.named[key] = val
                    continue
                }
            }
            out.positional.append(trimmed)
        }
        return out
    }

    private static func firstTopLevelColon(in text: String) -> String.Index? {
        var depth = 0
        var quoteChar: Character? = nil
        var escaped = false
        for idx in text.indices {
            let ch = text[idx]
            if let q = quoteChar {
                if escaped { escaped = false; continue }
                if ch == "\\" { escaped = true; continue }
                if ch == q { quoteChar = nil }
                continue
            }
            if ch == "\"" || ch == "'" { quoteChar = ch; continue }
            if ch == "(" || ch == "[" || ch == "{" { depth += 1 }
            else if ch == ")" || ch == "]" || ch == "}" { depth -= 1 }
            else if ch == ":" && depth == 0 { return idx }
        }
        return nil
    }

    private static func splitTopLevel(_ text: String, separator: Character) -> [String] {
        var parts: [String] = []
        var current = ""
        var depth = 0
        var quoteChar: Character? = nil
        var escaped = false
        for ch in text {
            if let q = quoteChar {
                current.append(ch)
                if escaped { escaped = false; continue }
                if ch == "\\" { escaped = true; continue }
                if ch == q { quoteChar = nil }
                continue
            }
            if ch == "\"" || ch == "'" {
                quoteChar = ch
                current.append(ch)
                continue
            }
            if ch == "(" || ch == "[" || ch == "{" { depth += 1 }
            else if ch == ")" || ch == "]" || ch == "}" { depth -= 1 }
            else if ch == separator && depth == 0 {
                let piece = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !piece.isEmpty { parts.append(piece) }
                current.removeAll(keepingCapacity: true)
                continue
            }
            current.append(ch)
        }
        let tail = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty { parts.append(tail) }
        return parts
    }

    private static func isQuotedLiteral(_ text: String) -> Bool {
        text.count >= 2 && ((text.hasPrefix("\"") && text.hasSuffix("\"")) || (text.hasPrefix("'") && text.hasSuffix("'")))
    }

    private static func unquote(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2,
              (trimmed.hasPrefix("\"") && trimmed.hasSuffix("\"")) || (trimmed.hasPrefix("'") && trimmed.hasSuffix("'")) else {
            return trimmed
        }
        let body = trimmed.dropFirst().dropLast()
        var out = ""
        out.reserveCapacity(body.count)
        var escaped = false
        for ch in body {
            if escaped {
                switch ch {
                case "\\": out.append("\\")
                case "\"": out.append("\"")
                case "'": out.append("'")
                case "n": out.append("\n")
                case "r": out.append("\r")
                case "t": out.append("\t")
                default:
                    out.append("\\")
                    out.append(ch)
                }
                escaped = false
            } else if ch == "\\" {
                escaped = true
            } else {
                out.append(ch)
            }
        }
        if escaped {
            out.append("\\")
        }
        return out
    }

    private static func sanitizeKey(_ raw: String, fallback: String) -> String {
        let cleaned = raw.lowercased().map { ($0.isLetter || $0.isNumber) ? $0 : "_" }
        let s = String(cleaned).trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        return s.isEmpty ? fallback : s
    }

    private static func ensureUniqueIDs(_ root: PolyglotPanelNode) -> PolyglotPanelNode {
        var seen = Set<String>()
        func visit(_ node: PolyglotPanelNode) -> PolyglotPanelNode {
            var uniqueID = node.id
            var suffix = 2
            while !seen.insert(uniqueID).inserted {
                uniqueID = "\(node.id)-\(suffix)"
                suffix += 1
            }
            let updatedChildren = node.children?.map(visit)
            return PolyglotPanelNode(
                id: uniqueID,
                kind: node.kind,
                title: node.title,
                text: node.text,
                tone: node.tone,
                binding: node.binding,
                command: node.command,
                props: node.props,
                children: updatedChildren
            )
        }
        return visit(root)
    }
}

// MARK: - A2UI v0.8 / v0.9 Translator

/// Result of translating an A2UI surface message into a `PolyglotPanelDocument` and projection patches.
public struct A2UITranslation: Equatable, Sendable {
    public let document: PolyglotPanelDocument
    public let patches: [PanelProjectionPatch]

    public init(document: PolyglotPanelDocument, patches: [PanelProjectionPatch]) {
        self.document = document
        self.patches = patches
    }
}

/// Translates Google A2UI declarative `surfaceUpdate` + `dataModelUpdate` + `beginRendering` JSON
/// into native `PolyglotPanelDocument` trees and `PanelProjectionPatch` updates.
public enum A2UITranslator: Sendable {
    public static func translate(_ jsonString: String, revision: Int = 1) -> A2UITranslation? {
        guard let data = jsonString.data(using: .utf8),
              let rootValue = try? JSONDecoder().decode(PolyglotJSONValue.self, from: data),
              let envelope = rootValue.objectValue else {
            return nil
        }

        let surfaceID = envelope["surfaceId"]?.stringValue ?? "assistant.a2ui"
        let projectionKey = "a2ui.\(surfaceID)"
        var patches: [PanelProjectionPatch] = []
        if let contents = envelope["dataModelUpdate"]?.objectValue?["contents"]?.objectValue {
            patches.append(PanelProjectionPatch(
                projectionKey: projectionKey,
                revision: max(1, revision),
                value: contents
            ))
        }

        guard let componentsArray = envelope["surfaceUpdate"]?.objectValue?["components"]?.arrayValue,
              !componentsArray.isEmpty else {
            return nil
        }

        var rawByID: [String: (kindName: String, body: [String: PolyglotJSONValue])] = [:]
        var orderedIDs: [String] = []
        for entry in componentsArray {
            guard let obj = entry.objectValue,
                  let id = obj["id"]?.stringValue,
                  let compObj = obj["component"]?.objectValue,
                  let first = compObj.first,
                  let body = first.value.objectValue else { continue }
            rawByID[id] = (first.key, body)
            orderedIDs.append(id)
        }

        let rootID = envelope["beginRendering"]?.objectValue?["root"]?.stringValue ?? orderedIDs.first ?? ""
        guard !rootID.isEmpty, rawByID[rootID] != nil else { return nil }

        var visited = Set<String>()
        func buildNode(id: String) -> PolyglotPanelNode? {
            guard visited.insert(id).inserted, let entry = rawByID[id] else { return nil }
            let kind = mapKind(entry.kindName)
            let body = entry.body
            let childIDs = body["children"]?.arrayValue?.compactMap(\.stringValue) ?? []
            let children = childIDs.compactMap(buildNode(id:))
            let binding: PanelProjectionBinding? = body["bind"]?.stringValue.map { path in
                PanelProjectionBinding(projectionKey: projectionKey, scope: .session, jsonPath: path)
            }
            let title = body["title"]?.stringValue ?? body["label"]?.stringValue
            let text = body["text"]?.stringValue ?? body["value"]?.stringValue
            let tone = body["tone"]?.stringValue.flatMap(PolyglotTone.parse)

            var props = body
            props.removeValue(forKey: "children")
            props.removeValue(forKey: "bind")
            props.removeValue(forKey: "tone")

            return PolyglotPanelNode(
                id: id,
                kind: kind,
                title: title,
                text: text,
                tone: tone,
                binding: binding,
                props: props.isEmpty ? nil : props,
                children: children.isEmpty ? nil : children
            )
        }

        guard let rootNode = buildNode(id: rootID) else { return nil }
        let doc = PolyglotPanelDocument(
            contract: PolyglotPanelContractID.canonical,
            panelID: surfaceID,
            title: envelope["title"]?.stringValue,
            revision: max(1, revision),
            root: rootNode
        )
        return A2UITranslation(document: doc, patches: patches)
    }

    private static func mapKind(_ a2uiName: String) -> PolyglotPanelComponentKind {
        switch a2uiName.lowercased() {
        case "column", "stack": .column
        case "row": .row
        case "section", "card": .section
        case "slot": .slot
        case "text", "label": .label
        case "badge": .badge
        case "button": .button
        case "toggle": .toggle
        case "light", "statuslight": .light
        case "choice": .choice
        case "confirm": .confirm
        case "search": .search
        case "person": .person
        case "metriccard", "metric": .metricCard
        case "datatable", "table": .dataTable
        case "splitpane", "split": .splitPane
        case "chart": .chart
        case "kpigrid": .kpiGrid
        case "tabs": .tabs
        case "accordion": .accordion
        case "callout": .callout
        case "timeline": .timeline
        case "actionbar": .actionBar
        case "form": .form
        case "diffview", "diff": .diffView
        case "streamlog", "log": .streamLog
        case "canvas", "generativecanvas": .generativeCanvas
        case "checklist": .checklist
        case "stepper", "wizard": .stepper
        case "keyvalue", "kv", "properties": .keyValue
        case "progress", "gauge": .progress
        case "treeview", "tree": .treeView
        case "kanban", "board": .kanban
        case "codeblock", "code": .codeBlock
        case "markdown", "md": .markdown
        case "image", "img": .image
        case "beforeafter", "imagediff", "compare": .beforeAfter
        case "carousel", "gallery": .carousel
        case "documentpreview", "docpreview", "preview": .documentPreview
        default: PolyglotPanelComponentKind(rawValue: a2uiName)
        }
    }
}

// MARK: - Translation Memoizer & Inline Transcript Generative UI View

/// Cached translation output held across SwiftUI redraws so identical `(format, source)` blocks
/// are parsed at most once.
@MainActor
public final class OpenUITranslationMemoizer {
    private struct Key: Equatable {
        let format: String
        let source: String
        let panelID: String
    }

    private var cachedKey: Key?
    private var cachedValue: (document: PolyglotPanelDocument, patches: [PanelProjectionPatch])?

    public private(set) var parseCount: Int = 0

    public init() {}

    public func resolve(
        format: String,
        source: String,
        panelID: String
    ) -> (document: PolyglotPanelDocument, patches: [PanelProjectionPatch])? {
        let normalizedFormat = format.lowercased()
        let key = Key(format: normalizedFormat, source: source, panelID: panelID)
        if cachedKey == key {
            return cachedValue
        }
        parseCount += 1
        let computed: (document: PolyglotPanelDocument, patches: [PanelProjectionPatch])?
        if normalizedFormat == "a2ui", let a2ui = A2UITranslator.translate(source, revision: 1) {
            computed = (a2ui.document, a2ui.patches)
        } else if let doc = OpenUILangTranslator.translate(source, panelID: panelID, revision: 1) {
            computed = (doc, [])
        } else {
            computed = nil
        }
        cachedKey = key
        cachedValue = computed
        return computed
    }
}

/// Lazily holds a layered `PanelProjectionStore(parent:)` keyed by parent store identity so
/// `OpenUIGenerativeBlockView` inherits `@Environment(\.panelProjectionStore)` synchronously on its first render
/// without mutating SwiftUI `@State` during `body` evaluation.
@MainActor
private final class OpenUILayeredStoreCache {
    private var cachedParentID: ObjectIdentifier?
    private var hasResolvedOnce = false
    private var cachedStore: PanelProjectionStore = PanelProjectionStore()

    func resolve(parent: PanelProjectionStore?) -> PanelProjectionStore {
        let incomingID = parent.map(ObjectIdentifier.init)
        if hasResolvedOnce && cachedParentID == incomingID {
            return cachedStore
        }
        let nextStore = PanelProjectionStore(parent: parent)
        if hasResolvedOnce {
            cachedStore.copyLocalOverlay(into: nextStore)
        }
        cachedParentID = incomingID
        cachedStore = nextStore
        hasResolvedOnce = true
        return nextStore
    }
}

/// Native SwiftUI `InspectableComponent` rendering a streaming or completed OpenUI / A2UI block
/// inside the Assistant transcript or thread cards through a layered `PanelProjectionStore`,
/// `HostAuthorizedPanelCommandDispatcher`, and `@helms-ai/panel-reply@1` `PanelReplyDispatching`.
public struct OpenUIGenerativeBlockView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    @Environment(\.panelCommandDispatcher) private var envDispatcher
    @Environment(\.panelProjectionStore) private var envProjectionStore
    @Environment(\.panelReplyDispatcher) private var envReplyDispatcher
    @Environment(\.panelReplySourceThreadID) private var envSourceThreadID

    public let blockID: String
    public let format: String
    public let source: String
    public let isStreaming: Bool
    public let dispatcher: (any PanelCommandDispatching)?
    public let replyDispatcher: (any PanelReplyDispatching)?
    public let parentStore: PanelProjectionStore?
    public let sourceThreadID: String?
    public let registry: PanelNodeRendererRegistry
    public let onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)?
    public let ownerPluginID: String?
    public let enforceConfirmForThirdParty: Bool

    @State private var storeCache = OpenUILayeredStoreCache()
    @State private var memoizer = OpenUITranslationMemoizer()

    private var effectiveDispatcher: (any PanelCommandDispatching)? {
        dispatcher ?? envDispatcher
    }

    private var effectiveReplyDispatcher: (any PanelReplyDispatching)? {
        replyDispatcher ?? envReplyDispatcher
    }

    private var effectiveParentStore: PanelProjectionStore? {
        parentStore ?? envProjectionStore
    }

    private var effectiveSourceThreadID: String? {
        sourceThreadID ?? envSourceThreadID
    }

    public init(
        blockID: String,
        format: String,
        source: String,
        isStreaming: Bool = false,
        dispatcher: (any PanelCommandDispatching)? = nil,
        replyDispatcher: (any PanelReplyDispatching)? = nil,
        parentStore: PanelProjectionStore? = nil,
        sourceThreadID: String? = nil,
        registry: PanelNodeRendererRegistry = .shared,
        onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)? = nil,
        ownerPluginID: String? = "helms.assistant",
        enforceConfirmForThirdParty: Bool = false
    ) {
        self.blockID = blockID
        self.format = format
        self.source = source
        self.isStreaming = isStreaming
        self.dispatcher = dispatcher
        self.replyDispatcher = replyDispatcher
        self.parentStore = parentStore
        self.sourceThreadID = sourceThreadID
        self.registry = registry
        self.onInteract = onInteract
        self.ownerPluginID = ownerPluginID
        self.enforceConfirmForThirdParty = enforceConfirmForThirdParty
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.openui-block.\(blockID)",
            name: "OpenUI Generative Surface",
            atomicLevel: .organism,
            kind: .panel
        )
    }

    private func resolvedDocument() -> (document: PolyglotPanelDocument, patches: [PanelProjectionPatch])? {
        memoizer.resolve(format: format, source: source, panelID: "openui.\(blockID)")
    }

    public var componentBody: some View {
        let activeDispatcher = effectiveDispatcher
        let activeReplyDispatcher = effectiveReplyDispatcher
        let activeStore = storeCache.resolve(parent: effectiveParentStore)
        let activeThreadID = effectiveSourceThreadID
        if format.lowercased() == "canvas" {
            GenerativeCanvasSurfaceView(
                surfaceID: "canvas-\(blockID)",
                title: nil,
                html: source,
                isStreaming: isStreaming,
                pluginID: ownerPluginID ?? "helms.assistant",
                ownerPluginID: ownerPluginID,
                enforceConfirmForThirdParty: enforceConfirmForThirdParty,
                dispatcher: activeDispatcher,
                replyDispatcher: activeReplyDispatcher,
                projectionStore: activeStore,
                blockID: blockID,
                sourceThreadID: activeThreadID
            )
        } else {
            let resolved = resolvedDocument()
            Group {
                if let resolved {
                    VStack(alignment: .leading, spacing: theme.space.s2) {
                        if let title = resolved.document.title, !title.isEmpty {
                            Text(verbatim: title)
                                .font(theme.font(\.small, weight: .semibold))
                                .foregroundStyle(theme.colors.text100.color)
                        }
                        PolyglotPanelNodeView(
                            node: resolved.document.root,
                            store: activeStore,
                            dispatcher: activeDispatcher,
                            replyDispatcher: activeReplyDispatcher,
                            blockID: blockID,
                            sourceThreadID: activeThreadID,
                            registry: registry,
                            onInteract: onInteract,
                            ownerPluginID: ownerPluginID,
                            enforceConfirmForThirdParty: enforceConfirmForThirdParty
                        )
                    }
                    .onAppear {
                        for patch in resolved.patches { activeStore.apply(patch) }
                    }
                    .onChange(of: "\(format.lowercased()):\(blockID):\(source)") { _, _ in
                        if let updated = resolvedDocument() {
                            for patch in updated.patches { activeStore.apply(patch) }
                        }
                    }
                } else {
                    HStack(spacing: theme.space.s2) {
                        if isStreaming {
                            ProgressView().controlSize(.small)
                        }
                        Text(verbatim: isStreaming ? "Rendering interactive view…" : "Unable to parse \(format) surface")
                            .font(theme.font(\.caption))
                            .foregroundStyle(theme.colors.text300.color)
                    }
                    .padding(theme.space.s2_5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: theme.radius.sm)
                            .fill(theme.colors.bg100.color)
                    )
                }
            }
        }
    }
}
