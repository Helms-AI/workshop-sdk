import SwiftUI
import UIBase
import WorkshopTheme

/// How a reply's text is drawn.
public enum StreamingReplyMotion: Sendable, Equatable {
    /// The reply was already complete when it appeared, for example from history. It is drawn at once.
    case still
    /// The reply arrived while the view watched. Prose streams word by word and finished blocks fade in whole.
    case live
}

/// The phase each block of a reply streams in.
public enum StreamingReplyPhases {
    /// Earlier prose blocks are finished. The last block follows the reply. A stopped reply stops every block.
    public static func phase(of block: StreamBlock, replyPhase: StreamPhase) -> StreamPhase {
        if replyPhase == .stopped { return .stopped }
        return block.isComplete ? .finished : replyPhase
    }

    /// Whether a block is drawn now. Code, lists and tables wait until they are complete; an unfinished code
    /// block shows a skeleton instead, except after Stop.
    public static func isShown(_ block: StreamBlock, replyPhase: StreamPhase) -> Bool {
        switch block.kind {
        case .prose, .heading: true
        case .code: block.isComplete || replyPhase != .stopped
        case .list, .table: block.isComplete
        }
    }
}

/// A reply split into blocks: prose streams through ``StreamingText``; headings, code, lists and tables appear
/// whole once complete. Model text stays inert: links are not clickable.
@available(macOS 14, *)
public struct StreamingReply: InspectableComponent {
    private let text: String
    private let phase: StreamPhase
    private let motion: StreamingReplyMotion
    private let clipboard: any ClipboardWriting
    @Environment(\.adeTheme) private var theme
    @Environment(\.adeTypography) private var typography
    @State private var settled: Set<Int> = []

    /// - Parameters:
    ///   - text: Everything received so far.
    ///   - phase: Streaming, finished or stopped.
    ///   - motion: Live for a reply that arrives while shown, still for history.
    ///   - clipboard: Where code copy buttons write.
    public init(
        text: String, phase: StreamPhase, motion: StreamingReplyMotion,
        clipboard: any ClipboardWriting = SystemClipboard()
    ) {
        self.text = text
        self.phase = phase
        self.motion = motion
        self.clipboard = clipboard
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "streaming-reply",
            name: "Streaming Reply",
            atomicLevel: .organism,
            kind: .panel,
            properties: [
                ComponentProperty(name: "phase", value: "\(phase)"),
                ComponentProperty(name: "motion", value: "\(motion)"),
            ]
        )
    }

    public var componentBody: some View {
        let blocks = StreamBlocks.parse(text, isFinal: phase == .finished)
        VStack(alignment: .leading, spacing: theme.space.s3) {
            ForEach(blocks) { block in
                if StreamingReplyPhases.isShown(block, replyPhase: phase) {
                    blockView(block)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func blockView(_ block: StreamBlock) -> some View {
        switch block.kind {
        case .prose:
            if motion == .live && !settled.contains(block.id) {
                let blockPhase = StreamingReplyPhases.phase(of: block, replyPhase: phase)
                StreamingText(text: block.text, phase: blockPhase) {
                    // A stopped block keeps exactly the words it showed, so it never swaps to the full text.
                    if blockPhase == .finished { settle(block.id) }
                }
            } else {
                StreamingProse(text: block.text)
            }
        case .heading(let level):
            Text(StreamingProse.inline(block.text, theme: theme))
                .font(theme.font(level == 1 ? \.input : \.ui, for: .headers, typography: typography, overrideWeight: .semibold))
                .foregroundStyle(theme.color(\.text100))
                .textSelection(.enabled)
                .accessibilityAddTraits(.isHeader)
                .modifier(LiveReveal(isLive: motion == .live))
        case .code(let language):
            if block.isComplete {
                StreamCodeBlock(language: language, code: block.text, clipboard: clipboard)
                    .modifier(LiveReveal(isLive: motion == .live))
            } else {
                StreamCodeSkeleton(language: language)
            }
        case .list:
            StreamListBlock(items: block.items)
                .modifier(LiveReveal(isLive: motion == .live))
        case .table:
            StreamTableBlock(rows: block.text)
                .equatable()
                .modifier(LiveReveal(isLive: motion == .live))
        }
    }

    private func settle(_ id: Int) {
        settled.insert(id)
    }
}

/// Fades a finished block in once, only when the reply is live.
@available(macOS 14, *)
private struct LiveReveal: ViewModifier {
    let isLive: Bool

    func body(content: Content) -> some View {
        if isLive { content.reveal() } else { content }
    }
}

/// Still prose with inline Markdown emphasis and code. Links stay plain text.
@available(macOS 14, *)
struct StreamingProse: InspectableComponent {
    let text: String
    @Environment(\.adeTheme) private var theme
    @Environment(\.adeTypography) private var typography

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "streaming-prose",
            name: "Streaming Prose",
            atomicLevel: .molecule,
            kind: .control,
            properties: [
                ComponentProperty(name: "length", value: "\(text.count)"),
            ]
        )
    }

    var componentBody: some View {
        Text(Self.inline(text, theme: theme))
            .font(theme.font(\.body, for: .chat, typography: typography))
            .foregroundStyle(theme.color(\.text100))
            .lineSpacing(typography.chat.lineSpacing)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Inline Markdown with every link removed and inline code spans styled with theme tokens.
    nonisolated static func inline(_ text: String, theme: ThemeTokens? = nil) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        var value = (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
        value.link = nil
        if let theme {
            for run in value.runs where run.inlinePresentationIntent?.contains(.code) == true {
                value[run.range].font = theme.monospaced(\.small)
                value[run.range].backgroundColor = theme.color(\.bg300)
            }
        }
        return value
    }
}

/// The words a code block and its skeleton show and speak.
enum StreamCodeChrome {
    /// The header label: the fence's language, or "Code" when it names none.
    static func title(language: String) -> String {
        language.isEmpty ? "Code" : language
    }

    /// The accessible name of a finished code block.
    static func label(language: String) -> String {
        language.isEmpty ? "Code" : "Code, \(language)"
    }

    /// The accessible name of a code block that is still arriving.
    static func writingLabel(language: String) -> String {
        language.isEmpty ? "Writing code" : "Writing code, \(language)"
    }

    /// The wrap button names what a press does next.
    static func wrapTitle(wraps: Bool) -> String {
        wraps ? "Unwrap" : "Wrap"
    }
}

/// A complete code block: its language, wrap and copy buttons, the application's own action, and the code coloured by language.
/// Long lines scroll sideways until the reader turns wrapping on.
@available(macOS 14, *)
struct StreamCodeBlock: InspectableComponent {
    let language: String
    let code: String
    let clipboard: any ClipboardWriting
    @Environment(\.adeTheme) private var theme
    @Environment(\.streamCodeAction) private var action
    @State private var wraps: Bool

    /// - Parameter wraps: Starts the block with long lines wrapped. Snapshots and tests use it.
    init(language: String, code: String, clipboard: any ClipboardWriting, wraps: Bool = false) {
        self.language = language
        self.code = code
        self.clipboard = clipboard
        _wraps = State(initialValue: wraps)
    }

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "stream-code-block",
            name: "Stream Code Block",
            atomicLevel: .molecule,
            kind: .panel,
            properties: [
                ComponentProperty(name: "language", value: StreamCodeChrome.title(language: language)),
                ComponentProperty(name: "wraps", value: wraps ? "true" : "false"),
            ]
        )
    }

    var componentBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(verbatim: StreamCodeChrome.title(language: language))
                    .font(theme.monospaced(\.caption))
                    .foregroundStyle(theme.color(\.text300))
                    .lineLimit(1)
                Spacer(minLength: theme.space.s2)
                Button(StreamCodeChrome.wrapTitle(wraps: wraps)) { wraps.toggle() }
                    .buttonStyle(.helms(.quiet, size: .small))
                    .accessibilityLabel("Wrap lines")
                    .accessibilityValue(wraps ? "On" : "Off")
                    .accessibilityAddTraits(.isToggle)
                    .help(wraps ? "Scroll long lines sideways" : "Wrap long lines")
                CopyButton(value: code, accessibilityName: "code", clipboard: clipboard)
                if let action, action.applies(language: language, code: code) {
                    StreamCodeActionButton(action: action, code: code)
                }
            }
            .padding(.leading, theme.space.s3)
            .padding(.trailing, theme.space.s1)
            Hairline()
            StreamCodeText(code: code, language: language, wraps: wraps)
                .equatable()
        }
        .background(theme.color(\.bg000))
        .helmsBorder(theme.colors.line200)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(StreamCodeChrome.label(language: language))
    }
}

/// The code itself, coloured by language. It compares by value, so a reply that is still streaming does not
/// colour a finished block again for every new word.
@available(macOS 14, *)
struct StreamCodeText: InspectableComponent, Equatable {
    let code: String
    let language: String
    let wraps: Bool
    @Environment(\.adeTheme) private var theme
    @Environment(\.adeTypography) private var typography

    nonisolated static func == (lhs: StreamCodeText, rhs: StreamCodeText) -> Bool {
        lhs.code == rhs.code && lhs.language == rhs.language && lhs.wraps == rhs.wraps
    }

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "stream-code-text",
            name: "Stream Code Text",
            atomicLevel: .atom,
            kind: .control,
            properties: [
                ComponentProperty(name: "language", value: StreamCodeChrome.title(language: language)),
                ComponentProperty(name: "wraps", value: wraps ? "true" : "false"),
            ]
        )
    }

    var componentBody: some View {
        let tokens = CodeHighlighter.tokens(in: code, language: language)
        let text = Text(CodeHighlighter.attributed(tokens, theme: theme))
            .font(theme.font(\.caption, for: .code, typography: typography))
            .lineSpacing(typography.code.lineSpacing)
            .textSelection(.enabled)
        if wraps {
            text
                .fixedSize(horizontal: false, vertical: true)
                .padding(theme.space.s3)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ScrollView(.horizontal) {
                text.padding(theme.space.s3)
            }
        }
    }
}

/// The frame of a code block while its code streams: the language, a status and bars where the lines will be.
/// It already has the finished block's header, so the code replaces it without the reply jumping far.
@available(macOS 14, *)
struct StreamCodeSkeleton: InspectableComponent {
    var language = ""
    @Environment(\.adeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A slow sweep needs no more than thirty frames a second.
    private static let frameInterval = 1.0 / 30

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "stream-code-skeleton",
            name: "Stream Code Skeleton",
            atomicLevel: .molecule,
            kind: .panel,
            properties: [
                ComponentProperty(name: "language", value: StreamCodeChrome.title(language: language)),
            ]
        )
    }

    var componentBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: theme.space.s2) {
                Text(verbatim: StreamCodeChrome.title(language: language))
                    .font(theme.monospaced(\.caption))
                    .foregroundStyle(theme.color(\.text300))
                    .lineLimit(1)
                Spacer(minLength: theme.space.s2)
                StatusLight(state: .busy, word: "Writing code")
            }
            .padding(.horizontal, theme.space.s3)
            .frame(minHeight: theme.size.controlSm)
            Hairline()
            bars.padding(theme.space.s3)
        }
        .background(theme.color(\.bg000))
        .helmsBorder(theme.colors.line200)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StreamCodeChrome.writingLabel(language: language))
    }

    @ViewBuilder private var bars: some View {
        if reduceMotion {
            StreamCodeSkeletonBars(progress: nil)
        } else {
            TimelineView(.animation(minimumInterval: Self.frameInterval)) { context in
                StreamCodeSkeletonBars(progress: ShimmerPhase.progress(
                    at: context.date.timeIntervalSinceReferenceDate, period: theme.duration.wave))
            }
        }
    }
}

/// Bars that stand in for lines of code, with a highlight that sweeps across them.
@available(macOS 14, *)
struct StreamCodeSkeletonBars: InspectableComponent {
    /// Where the highlight sits, from 0 to 1. Nil draws still bars, as under Reduce Motion.
    let progress: Double?
    @Environment(\.adeTheme) private var theme

    /// How much of the width each bar takes, so the bars read as lines of different lengths.
    static let lengths: [Double] = [0.62, 0.86, 0.44]

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "stream-code-skeleton-bars",
            name: "Stream Code Skeleton Bars",
            atomicLevel: .atom,
            kind: .control,
            properties: [
                ComponentProperty(name: "animated", value: progress == nil ? "false" : "true"),
            ]
        )
    }

    var componentBody: some View {
        bars(theme.color(\.bg300))
            .overlay {
                if let progress {
                    bars(theme.color(\.bg400))
                        .mask { ShimmerPhase.sweep(at: progress, solid: theme.color(\.bg400)) }
                }
            }
            .accessibilityHidden(true)
    }

    private func bars(_ color: Color) -> some View {
        VStack(alignment: .leading, spacing: theme.space.s2) {
            ForEach(Self.lengths, id: \.self) { length in
                Rectangle()
                    .fill(color)
                    .frame(height: theme.space.s2)
                    .scaleEffect(x: length, anchor: .leading)
            }
        }
    }
}

@available(macOS 14, *)
struct StreamListBlock: InspectableComponent {
    let items: [StreamListItem]
    @Environment(\.adeTheme) private var theme
    @Environment(\.adeTypography) private var typography

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "stream-list-block",
            name: "Stream List Block",
            atomicLevel: .molecule,
            kind: .panel,
            properties: [
                ComponentProperty(name: "items", value: "\(items.count)"),
            ]
        )
    }

    var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s1) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: theme.space.s2) {
                    Text(verbatim: item.marker)
                        .foregroundStyle(theme.color(\.text300))
                        .accessibilityHidden(true)
                    Text(StreamingProse.inline(item.text, theme: theme))
                        .foregroundStyle(theme.color(\.text100))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(theme.font(\.body, for: .chat, typography: typography))
        .lineSpacing(typography.chat.lineSpacing)
        .textSelection(.enabled)
    }
}

/// How a table's grid is fitted to the width it is given.
enum StreamTableFit: Sendable, Equatable, CaseIterable {
    /// Every cell on one line. Used when the whole table fits.
    case natural
    /// Short columns keep their width; columns of longer text share the rest and wrap.
    case wrapped
    /// Too many columns to wrap readably: longer text wraps at a set width and the table scrolls sideways.
    case scrolled
}

/// A table drawn as a grid: a header band, columns lined up as the table asks, and a rule between rows.
///
/// The table takes the first fit that suits the reply's width: its natural size, then wrapped, then scrolled.
/// It compares by its text, so a reply that is still streaming does not lay a finished table out again.
@available(macOS 14, *)
struct StreamTableBlock: InspectableComponent, Equatable {
    let rows: String
    @Environment(\.adeTheme) private var theme

    nonisolated static func == (lhs: StreamTableBlock, rhs: StreamTableBlock) -> Bool {
        lhs.rows == rhs.rows
    }

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "stream-table-block",
            name: "Stream Table Block",
            atomicLevel: .molecule,
            kind: .panel,
            properties: [
                ComponentProperty(name: "length", value: "\(rows.count)"),
            ]
        )
    }

    var componentBody: some View {
        let table = StreamTable(rows)
        if table.columnCount > 0 {
            ViewThatFits(in: .horizontal) {
                StreamTableGrid(table: table, fit: .natural)
                StreamTableGrid(table: table, fit: .wrapped)
                ScrollView(.horizontal) {
                    StreamTableGrid(table: table, fit: .scrolled)
                }
            }
            .textSelection(.enabled)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(table.summary)
        }
    }
}

/// One fitting of a table: the grid, its header band and its border.
@available(macOS 14, *)
struct StreamTableGrid: InspectableComponent {
    let table: StreamTable
    let fit: StreamTableFit
    @Environment(\.adeTheme) private var theme

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "stream-table-grid",
            name: "Stream Table Grid",
            atomicLevel: .molecule,
            kind: .panel,
            properties: [
                ComponentProperty(name: "columns", value: "\(table.columnCount)"),
                ComponentProperty(name: "rows", value: "\(table.rows.count)"),
                ComponentProperty(name: "fit", value: "\(fit)"),
            ]
        )
    }

    var componentBody: some View {
        Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
            if !table.header.isEmpty {
                GridRow {
                    ForEach(0..<table.columnCount, id: \.self) { column in
                        cell(table.header[column], column: column, isHeader: true)
                    }
                }
                rule
            }
            ForEach(Array(table.rows.enumerated()), id: \.offset) { index, row in
                if index > 0 {
                    rule
                }
                GridRow {
                    ForEach(0..<table.columnCount, id: \.self) { column in
                        cell(row[column], column: column, isHeader: false)
                    }
                }
            }
        }
        .backgroundPreferenceValue(StreamTableHeaderKey.self) { anchors in
            // The band runs behind the whole header row, however wide each column turned out.
            GeometryReader { proxy in
                theme.color(\.bg300)
                    .frame(height: anchors.map { proxy[$0].maxY }.max() ?? 0)
            }
            .accessibilityHidden(true)
        }
        .background(theme.color(\.bg000))
        .helmsBorder(theme.colors.line200)
    }

    /// A rule across every column that does not widen the grid.
    private var rule: some View {
        Hairline().gridCellUnsizedAxes(.horizontal)
    }

    /// The narrowest a wrapping column may get, and the width it wraps at when the table scrolls.
    private var wrapWidths: StreamTableWrapWidths {
        StreamTableWrapWidths(minimum: theme.size.bar * 2, scrolled: theme.size.bar * 4)
    }

    private func cell(_ text: String, column: Int, isHeader: Bool) -> some View {
        let alignment = table.alignments[column]
        let frame = StreamTableCellFrame.resolve(fit: fit, isCompact: table.compactColumns[column], widths: wrapWidths)
        return Text(StreamingProse.inline(text, theme: theme))
            .font(theme.font(\.small, weight: isHeader ? .semibold : .regular))
            .foregroundStyle(theme.color(\.text100))
            .lineSpacing(theme.space.s0_5)
            .multilineTextAlignment(alignment.text)
            .fixedSize(horizontal: !frame.wraps, vertical: true)
            .frame(minWidth: frame.minimum, idealWidth: frame.ideal, maxWidth: frame.maximum, alignment: alignment.frame)
            .padding(.horizontal, theme.space.s3)
            .padding(.vertical, theme.space.s2)
            .gridColumnAlignment(alignment.frame.horizontal)
            .accessibilityAddTraits(isHeader ? .isHeader : [])
            .anchorPreference(key: StreamTableHeaderKey.self, value: .bounds) { isHeader ? [$0] : [] }
    }
}

/// The widths a wrapping table column works within.
struct StreamTableWrapWidths: Sendable, Equatable {
    /// The narrowest a wrapping column may get before the table scrolls instead.
    let minimum: CGFloat
    /// The width a wrapping column takes in a table that scrolls.
    let scrolled: CGFloat
}

/// How wide one table cell may be. Nil leaves that bound to the text.
struct StreamTableCellFrame: Sendable, Equatable {
    let wraps: Bool
    let minimum: CGFloat?
    let ideal: CGFloat?
    let maximum: CGFloat?

    /// Text on one line, at its own width.
    static let oneLine = StreamTableCellFrame(wraps: false, minimum: nil, ideal: nil, maximum: nil)

    /// A short column, and every column of a table at its natural size, keeps its text on one line.
    /// A column of longer text shares the spare width when wrapped and takes a set width when scrolled.
    static func resolve(fit: StreamTableFit, isCompact: Bool, widths: StreamTableWrapWidths) -> StreamTableCellFrame {
        guard !isCompact else { return oneLine }
        switch fit {
        case .natural:
            return oneLine
        case .wrapped:
            return StreamTableCellFrame(wraps: true, minimum: widths.minimum, ideal: widths.minimum, maximum: .infinity)
        case .scrolled:
            return StreamTableCellFrame(wraps: true, minimum: widths.scrolled, ideal: widths.scrolled,
                                        maximum: widths.scrolled)
        }
    }
}

/// The bounds of a table's header cells, so the header band can sit behind the whole row.
@available(macOS 14, *)
private struct StreamTableHeaderKey: PreferenceKey {
    static var defaultValue: [Anchor<CGRect>] { [] }

    static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) {
        value.append(contentsOf: nextValue())
    }
}
