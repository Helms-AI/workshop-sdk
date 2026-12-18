import Foundation

/// What one block of a streamed reply holds.
public enum StreamBlockKind: Sendable, Equatable {
    /// Running text. It streams word by word.
    case prose
    /// A Markdown heading line, drawn whole.
    case heading(level: Int)
    /// A fenced code block. `language` is the fence's info string, or empty.
    case code(language: String)
    /// Consecutive list items.
    case list
    /// Consecutive table rows, each starting with `|`.
    case table
}

/// One block of a streamed reply. Its `id` is its position, which stays the same while the text grows.
public struct StreamBlock: Sendable, Equatable, Identifiable {
    public let id: Int
    public let kind: StreamBlockKind
    /// Prose and headings hold their text; code its body; lists and tables their lines.
    public let text: String
    /// Whether the block can no longer change. Code, lists and tables are drawn only once complete.
    public let isComplete: Bool

    public init(id: Int, kind: StreamBlockKind, text: String, isComplete: Bool) {
        self.id = id
        self.kind = kind
        self.text = text
        self.isComplete = isComplete
    }

    /// The items of a list block without their markers, such as "Siblings never match".
    public var items: [StreamListItem] {
        guard kind == .list else { return [] }
        return text.split(separator: "\n", omittingEmptySubsequences: true).compactMap { StreamListItem(line: $0) }
    }
}

/// One list item: its marker ("•" for bullets, "1." for numbers) and its text.
public struct StreamListItem: Sendable, Equatable {
    public let marker: String
    public let text: String

    init?(line: Substring) {
        guard let match = StreamBlocks.listMarker(in: line) else { return nil }
        marker = match.isOrdered ? match.marker : "•"
        text = String(line[match.end...])
    }
}

/// Splits a reply into prose, headings, code, lists and tables while it streams.
///
/// The parser is pure. Prose may end with a partial line. A partial line that could open a code fence, list, table
/// or heading is held back until its line ends, so a block never changes kind once shown.
public enum StreamBlocks {
    struct ListMarker {
        let marker: String
        let end: Substring.Index
        let isOrdered: Bool
    }

    /// The blocks in `text`. Pass `isFinal` when no more text will arrive; every block is then complete.
    public static func parse(_ text: String, isFinal: Bool) -> [StreamBlock] {
        var builder = Builder()
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        let partial = lines.removeLast()
        for line in lines {
            builder.add(line)
        }
        if !partial.isEmpty {
            if isFinal {
                builder.add(partial)
            } else {
                builder.addPartial(partial)
            }
        }
        return builder.finish(isFinal: isFinal)
    }

    /// Whether a partial line might still become a fence, list item, table row or heading.
    static func mayOpenBlock(_ line: Substring) -> Bool {
        let trimmed = line.drop { $0 == " " }
        guard let first = trimmed.first else { return false }
        return "`~|#-*+".contains(first) || first.isNumber
    }

    static func fence(_ line: Substring) -> Substring? {
        let trimmed = line.drop { $0 == " " }
        guard trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") else { return nil }
        return trimmed.dropFirst(3)
    }

    static func listMarker(in line: Substring) -> ListMarker? {
        let start = line.firstIndex { $0 != " " } ?? line.endIndex
        guard start < line.endIndex else { return nil }
        let first = line[start]
        if "-*+".contains(first) {
            let after = line.index(after: start)
            guard after < line.endIndex, line[after] == " " else { return nil }
            return ListMarker(marker: String(first), end: line.index(after: after), isOrdered: false)
        }
        let digits = line[start...].prefix { $0.isNumber }
        guard !digits.isEmpty, digits.count <= 9 else { return nil }
        let punctuation = digits.endIndex
        guard punctuation < line.endIndex, line[punctuation] == "." || line[punctuation] == ")" else { return nil }
        let space = line.index(after: punctuation)
        guard space < line.endIndex, line[space] == " " else { return nil }
        return ListMarker(marker: String(line[start...punctuation]), end: line.index(after: space), isOrdered: true)
    }

    static func headingLevel(_ line: Substring) -> Int? {
        let hashes = line.prefix { $0 == "#" }.count
        guard (1...6).contains(hashes) else { return nil }
        let rest = line.dropFirst(hashes)
        return rest.first == " " ? hashes : nil
    }

    static func isTableRow(_ line: Substring) -> Bool {
        line.drop { $0 == " " }.first == "|"
    }

    private struct Builder {
        private enum Open: Equatable {
            case none
            case prose
            case code(language: String)
            case list
            case table
        }

        private var blocks: [StreamBlock] = []
        private var open = Open.none
        private var lines: [Substring] = []

        mutating func add(_ line: Substring) {
            if case .code(let language) = open {
                if StreamBlocks.fence(line) != nil {
                    emit(.code(language: language), text: lines.joined(separator: "\n"), complete: true)
                } else {
                    lines.append(line)
                }
                return
            }
            if let info = StreamBlocks.fence(line) {
                close()
                open = .code(language: String(info.trimmingCharacters(in: .whitespaces).prefix(36)))
                return
            }
            if let level = StreamBlocks.headingLevel(line) {
                close()
                emit(.heading(level: level), text: String(line.dropFirst(level + 1)), complete: true)
                return
            }
            if StreamBlocks.listMarker(in: line) != nil {
                if open != .list { close(); open = .list }
                lines.append(line)
                return
            }
            if StreamBlocks.isTableRow(line) {
                if open != .table { close(); open = .table }
                lines.append(line)
                return
            }
            if open == .list || open == .table {
                // A blank line ends the list or table; it is not prose.
                close()
                if line.allSatisfy(\.isWhitespace) { return }
            }
            if open == .none {
                if line.allSatisfy(\.isWhitespace) { return }
                open = .prose
            }
            lines.append(line)
        }

        mutating func addPartial(_ line: Substring) {
            if case .code = open {
                return
            }
            if StreamBlocks.mayOpenBlock(line) {
                return
            }
            if open == .list || open == .table {
                close()
            }
            open = .prose
            lines.append(line)
        }

        mutating func finish(isFinal: Bool) -> [StreamBlock] {
            switch open {
            case .none:
                break
            case .prose:
                append(.prose, text: proseText(), complete: isFinal)
            case .code(let language):
                append(.code(language: language), text: lines.joined(separator: "\n"), complete: isFinal)
            case .list:
                append(.list, text: lines.joined(separator: "\n"), complete: isFinal)
            case .table:
                append(.table, text: lines.joined(separator: "\n"), complete: isFinal)
            }
            return blocks
        }

        private mutating func close() {
            switch open {
            case .none:
                return
            case .prose:
                emit(.prose, text: proseText(), complete: true)
            case .code(let language):
                emit(.code(language: language), text: lines.joined(separator: "\n"), complete: true)
            case .list:
                emit(.list, text: lines.joined(separator: "\n"), complete: true)
            case .table:
                emit(.table, text: lines.joined(separator: "\n"), complete: true)
            }
        }

        /// Prose keeps its inner blank lines and drops trailing ones, so the text only ever grows.
        private func proseText() -> String {
            var kept = lines
            while let last = kept.last, last.allSatisfy(\.isWhitespace) { kept.removeLast() }
            return kept.joined(separator: "\n")
        }

        private mutating func emit(_ kind: StreamBlockKind, text: String, complete: Bool) {
            append(kind, text: text, complete: complete)
            open = .none
            lines = []
        }

        private mutating func append(_ kind: StreamBlockKind, text: String, complete: Bool) {
            blocks.append(StreamBlock(id: blocks.count, kind: kind, text: text, isComplete: complete))
        }
    }
}
