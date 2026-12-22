import SwiftUI
import UIBase
import WorkshopTheme

/// One line that sums up a run of tool steps. It opens to show them.
///
/// Use `WorkedSteps` for a plain list under "Worked for 12s". Use this view when steps have subjects, output or
/// failures to read, or when there can be many of them.
@available(macOS 14, *)
public struct ToolRunView: InspectableComponent {
    static let pageSize = 5

    private let run: ToolRun
    @Binding private var isExpanded: Bool
    @State private var page = 0
    @Environment(\.workshopTheme) private var theme

    public init(run: ToolRun, isExpanded: Binding<Bool>) {
        self.run = run
        _isExpanded = isExpanded
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.tool-run",
            name: "ToolRunView",
            atomicLevel: .organism,
            kind: .panel,
            properties: [
                ComponentProperty(name: "steps", value: "\(run.steps.count)", group: "content"),
                ComponentProperty(name: "isExpanded", value: isExpanded ? "true" : "false", group: "state"),
            ]
        )
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s1_5) {
            DisclosureLine(isExpanded: $isExpanded, spoken: run.spoken, subject: "steps") { summary }
            if isExpanded { steps }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var summary: some View {
        HStack(alignment: .firstTextBaseline, spacing: theme.space.s2) {
            DisclosureChevron(isExpanded: isExpanded)
            // The note moves below the summary when both do not fit side by side.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: theme.space.s2) {
                    title.frame(minWidth: theme.size.bar * 3, idealWidth: theme.size.bar * 3, maxWidth: .infinity, alignment: .leading)
                    note.fixedSize()
                }
                VStack(alignment: .leading, spacing: theme.space.s0_5) {
                    title
                    note
                }
            }
        }
        .padding(.vertical, theme.space.s0_5)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var title: some View {
        // Closed, the line stays short. Open, it shows every word.
        Text(verbatim: run.headline)
            .font(theme.font(\.small))
            .foregroundStyle(theme.color(\.text200))
            .lineLimit(isExpanded ? nil : (run.steps.count == 1 || run.runningText != nil ? 1 : 2))
            .truncationMode(.middle)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var note: some View {
        if let note = run.note {
            Text(verbatim: note.text)
                .font(theme.font(\.caption))
                .foregroundStyle(theme.color(note.isFailure ? \.danger : \.text300))
        }
    }

    private var steps: some View {
        let slice = PagedSlice(allItems: run.steps, page: page, pageSize: Self.pageSize)
        return VStack(alignment: .leading, spacing: theme.space.s1_5) {
            if let step = run.explainedStep {
                ToolStepAnswer(step: step)
            } else {
                ForEach(slice.items) { step in
                    ToolStepRow(step: step).padding(.leading, step.isNested ? theme.space.s4 : 0)
                }
            }
            if slice.isPaginationVisible {
                PaginationBar(slice: slice, itemLabel: "steps") { page = $0 }
            }
        }
        .padding(.leading, theme.space.s3)
        .overlay(alignment: .leading) { Hairline(.vertical) }
        .padding(.leading, theme.space.s1)
    }
}

/// One tool step: what it did, to what, and how it ended. Its output opens below it.
///
/// A failure with output starts open, because that is the one result worth reading without another click.
@available(macOS 14, *)
public struct ToolStepRow: InspectableComponent {
    private let step: ToolStep
    /// What the reader chose. Until then the step's status decides.
    @State private var choice: Bool?
    @Environment(\.workshopTheme) private var theme

    public init(step: ToolStep) {
        self.step = step
    }

    private var isExpanded: Bool { choice ?? (step.status == .failed && step.shownOutput != nil) }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.tool-step.\(step.id)",
            name: "ToolStepRow",
            atomicLevel: .molecule,
            kind: .control,
            properties: [
                ComponentProperty(name: "status", value: step.status.rawValue, group: "state"),
                ComponentProperty(name: "isExpanded", value: isExpanded ? "true" : "false", group: "state"),
            ]
        )
    }

    private var spoken: String {
        [step.label, step.subject, step.statusWord, step.reason, step.progress].compactMap(\.self).joined(separator: ", ")
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s1) {
            if step.hasDetails {
                DisclosureLine(
                    isExpanded: Binding(get: { isExpanded }, set: { choice = $0 }), spoken: spoken, subject: "details"
                ) {
                    HStack(alignment: .firstTextBaseline, spacing: theme.space.s1_5) {
                        line
                        DisclosureChevron(isExpanded: isExpanded)
                    }
                }
                if isExpanded { ToolStepDetails(step: step) }
            } else {
                line.accessibilityElement(children: .ignore).accessibilityLabel(spoken)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var line: some View {
        VStack(alignment: .leading, spacing: theme.space.s0_5) {
            // In a narrow column each part takes its own line, so the label and the status are never cut.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: theme.space.s1_5) {
                    label.fixedSize()
                    if step.fullSubject == nil {
                        subject.fixedSize()
                        Spacer(minLength: 0)
                    } else {
                        subject.frame(
                            minWidth: theme.size.bar * 2, idealWidth: theme.size.bar * 2, maxWidth: .infinity,
                            alignment: .leading)
                    }
                    status.fixedSize()
                }
                VStack(alignment: .leading, spacing: theme.space.s0_5) {
                    label
                    subject
                    status
                }
            }
            if let reason = step.reason { quiet(reason) }
            if let progress = step.progress { quiet(progress) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var label: some View {
        Text(verbatim: step.label)
            .font(theme.font(\.small))
            .foregroundStyle(theme.color(\.text200))
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// A subject whose whole text shows when the row opens stays on one line and loses its middle.
    /// Any other subject wraps, because the row is the only place to read it.
    @ViewBuilder private var subject: some View {
        if let subject = step.subject {
            Text(verbatim: subject)
                .font(theme.monospaced(\.caption))
                .foregroundStyle(theme.color(\.text300))
                .lineLimit(step.fullSubject == nil ? nil : 1)
                .truncationMode(.middle)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .help(step.fullSubject ?? subject)
        }
    }

    @ViewBuilder private var status: some View {
        if let word = step.statusWord {
            Text(verbatim: word)
                .font(theme.font(\.caption))
                .foregroundStyle(theme.color(step.status == .failed ? \.danger : \.text300))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func quiet(_ text: String) -> some View {
        Text(verbatim: text)
            .font(theme.font(\.caption))
            .foregroundStyle(theme.color(\.text300))
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// What a single step answered, below the summary line that already names it.
@available(macOS 14, *)
struct ToolStepAnswer: InspectableComponent {
    let step: ToolStep
    @Environment(\.workshopTheme) private var theme

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.tool-step-answer.\(step.id)", name: "ToolStepAnswer", atomicLevel: .molecule, kind: .surface)
    }

    var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s0_5) {
            Text(verbatim: step.reason ?? "")
                .font(theme.font(\.small))
                .foregroundStyle(theme.color(\.text200))
            if step.fullSubject == nil, let subject = step.subject {
                Text(verbatim: subject)
                    .font(theme.monospaced(\.caption))
                    .foregroundStyle(theme.color(\.text300))
            }
            ToolStepDetails(step: step)
        }
        .fixedSize(horizontal: false, vertical: true)
        .textSelection(.enabled)
    }
}

/// Everything a step holds beyond its row: the whole subject, then the output.
@available(macOS 14, *)
struct ToolStepDetails: InspectableComponent {
    let step: ToolStep
    @Environment(\.workshopTheme) private var theme

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.tool-step-details.\(step.id)", name: "ToolStepDetails", atomicLevel: .molecule, kind: .surface)
    }

    var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s1_5) {
            if let subject = step.fullSubject {
                ToolOutputView(output: ToolStepOutput(text: subject))
            }
            if let output = step.shownOutput {
                ToolOutputView(output: output, startsAtEnd: step.status == .failed)
            }
        }
    }
}

/// Text from a tool, a page at a time.
@available(macOS 14, *)
struct ToolOutputView: InspectableComponent {
    let output: ToolStepOutput
    /// A failure usually gives its reason in the last lines.
    var startsAtEnd = false
    var rows = 8
    var columns = 120
    @State private var page: Int?
    @Environment(\.workshopTheme) private var theme

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(id: "molecule.tool-output", name: "ToolOutputView", atomicLevel: .molecule, kind: .surface)
    }

    var componentBody: some View {
        let split = OutputPages(text: output.text, rows: rows, columns: columns)
        let slice = PagedSlice(
            allItems: split.pages, page: page ?? (startsAtEnd ? split.pages.count - 1 : 0), pageSize: 1)
        VStack(alignment: .leading, spacing: theme.space.s1_5) {
            Text(verbatim: slice.items.first?.text ?? "")
                .font(theme.monospaced(\.caption))
                .foregroundStyle(theme.color(\.text200))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            // Without this, a cut command could read as a complete one.
            if slice.items.first?.continues == true { caption("The line continues on the next page") }
            if output.omittedCharacters > 0 { caption("\(output.omittedCharacters) characters are not shown") }
            PaginationBar(
                currentPage: slice.page, totalPages: slice.totalPages, totalItems: split.lineCount,
                displayRange: slice.items.first?.lines, itemLabel: "lines"
            ) { page = $0 }
        }
        .padding(theme.space.s2)
        .background(theme.color(\.bg000))
        .surfaceBorder(theme.colors.line100)
    }

    private func caption(_ text: String) -> some View {
        Text(verbatim: text)
            .font(theme.font(\.caption))
            .foregroundStyle(theme.color(\.text300))
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A whole line that opens and closes what is below it, by pointer or keyboard.
@available(macOS 14, *)
struct DisclosureLine<Label: View>: InspectableComponent {
    @Binding var isExpanded: Bool
    let spoken: String
    /// What the line opens, for the spoken hint.
    let subject: String
    @ViewBuilder let label: Label
    @FocusState private var isFocused: Bool
    @Environment(\.workshopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(id: "atom.disclosure-line", name: "DisclosureLine", atomicLevel: .atom, kind: .control)
    }

    var componentBody: some View {
        Button {
            withAnimation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion)) { isExpanded.toggle() }
        } label: {
            label.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused($isFocused)
        .focusRing(isFocused: isFocused)
        .workshopCursor(.pointingHand)
        .accessibilityLabel(spoken)
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
        .accessibilityHint(isExpanded ? "Hides the \(subject)" : "Shows the \(subject)")
    }
}

/// The mark of a line that opens.
@available(macOS 14, *)
struct DisclosureChevron: InspectableComponent {
    let isExpanded: Bool
    @Environment(\.workshopTheme) private var theme

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(id: "atom.disclosure-chevron", name: "DisclosureChevron", atomicLevel: .atom, kind: .surface)
    }

    var componentBody: some View {
        Image(systemName: "chevron.right")
            .font(theme.font(\.axis, weight: .semibold))
            .foregroundStyle(theme.color(\.text300))
            .rotationEffect(.degrees(isExpanded ? 90 : 0))
            .frame(width: theme.space.s2_5)
            .accessibilityHidden(true)
    }
}
