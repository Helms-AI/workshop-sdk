import SwiftUI

/// How a table column lines up its cells.
enum StreamTableAlignment: Sendable, Equatable {
    case leading, center, trailing

    /// Where a cell sits in its column.
    var frame: Alignment {
        switch self {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }

    /// How a cell lines up its own wrapped lines.
    var text: TextAlignment {
        switch self {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }
}

/// A Markdown pipe table read into cells. The parser is pure.
///
/// The first of two or more rows is the header, with or without a delimiter row such as `|:--|--:|` under it.
/// The delimiter row sets each column's alignment. Short rows are padded, so every row has ``columnCount`` cells.
struct StreamTable: Sendable, Equatable {
    /// The header cells, or empty for a table of one row.
    let header: [String]
    /// One alignment per column.
    let alignments: [StreamTableAlignment]
    let rows: [[String]]
    /// Whether each column holds only short cells. A compact column keeps its text on one line; the others wrap
    /// when the table is too wide.
    let compactColumns: [Bool]

    /// The longest cell, in characters, that still counts as short.
    static let compactLimit = 16

    var columnCount: Int { alignments.count }

    /// What the table is, for assistive technology: "Table, 3 columns, 2 rows".
    var summary: String {
        "Table, \(Self.count(columnCount, "column")), \(Self.count(rows.count, "row"))"
    }

    /// - Parameter text: The table's lines, each starting with `|`.
    init(_ text: String) {
        var lines = text.split(separator: "\n", omittingEmptySubsequences: true)
            .map { Self.cells(in: $0) }
            .filter { !$0.isEmpty }
        var head: [String] = []
        var marked: [StreamTableAlignment] = []
        if lines.count >= 2 {
            head = lines.removeFirst()
            if let found = Self.alignments(in: lines[0]) {
                marked = found
                lines.removeFirst()
            }
        }
        let count = max(head.count, lines.map(\.count).max() ?? 0)
        let body = lines.map { Self.padded($0, to: count, with: "") }
        let top = head.isEmpty ? [] : Self.padded(head, to: count, with: "")
        header = top
        alignments = Self.padded(Array(marked.prefix(count)), to: count, with: .leading)
        rows = body
        compactColumns = (0..<count).map { column in
            ([top] + body).allSatisfy { $0.isEmpty || $0[column].count <= Self.compactLimit }
        }
    }

    /// The trimmed cells of one row. `\|` is a pipe inside a cell; the row's own closing pipe is optional.
    static func cells(in line: Substring) -> [String] {
        var rest = line.drop { $0 == " " }
        if rest.first == "|" {
            rest = rest.dropFirst()
        }
        var cells: [String] = []
        var current = ""
        var isEscaped = false
        for character in rest {
            if isEscaped {
                if character != "|" {
                    current.append("\\")
                }
                current.append(character)
                isEscaped = false
            } else if character == "\\" {
                isEscaped = true
            } else if character == "|" {
                cells.append(current)
                current = ""
            } else {
                current.append(character)
            }
        }
        if isEscaped {
            current.append("\\")
        }
        // What follows the last pipe is a cell only when it holds something; otherwise that pipe closed the row.
        if !current.allSatisfy(\.isWhitespace) {
            cells.append(current)
        }
        return cells.map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// The alignments a delimiter row such as `:--`, `--:` or `:-:` sets, or nil when the cells are not one.
    static func alignments(in cells: [String]) -> [StreamTableAlignment]? {
        guard !cells.isEmpty else { return nil }
        var result: [StreamTableAlignment] = []
        for cell in cells {
            var dashes = Substring(cell)
            let opens = dashes.first == ":"
            if opens {
                dashes = dashes.dropFirst()
            }
            let closes = dashes.last == ":"
            if closes {
                dashes = dashes.dropLast()
            }
            guard !dashes.isEmpty, dashes.allSatisfy({ $0 == "-" }) else { return nil }
            result.append(closes ? (opens ? .center : .trailing) : .leading)
        }
        return result
    }

    private static func padded<Cell>(_ cells: [Cell], to count: Int, with filler: Cell) -> [Cell] {
        cells + Array(repeating: filler, count: max(0, count - cells.count))
    }

    private static func count(_ value: Int, _ noun: String) -> String {
        "\(value) \(noun)\(value == 1 ? "" : "s")"
    }
}
