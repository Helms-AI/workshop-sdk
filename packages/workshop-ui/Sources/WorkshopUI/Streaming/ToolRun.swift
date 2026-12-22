import SwiftUI
import UIBase

/// How one tool step stands.
@available(macOS 14, *)
public enum ToolStepStatus: String, Sendable, Equatable, CaseIterable {
    case running, done, failed, declined, unfinished

    /// The word shown beside a step. A finished step needs none.
    public var word: String? {
        switch self {
        case .running: "Running"
        case .done: nil
        case .failed: "Failed"
        case .declined: "Declined"
        case .unfinished: "Did not finish"
        }
    }
}

/// Text that a step or a request shows a page at a time.
@available(macOS 14, *)
public struct ToolStepOutput: Sendable, Equatable {
    public let text: String
    /// How many characters the caller left out, or 0 when the text is complete.
    public let omittedCharacters: Int

    public init(text: String, omittedCharacters: Int = 0) {
        self.text = text
        self.omittedCharacters = max(omittedCharacters, 0)
    }
}

/// One tool step, already worded by the caller.
@available(macOS 14, *)
public struct ToolStep: Identifiable, Sendable, Equatable {
    public let id: String
    /// What was done, such as "Read" or "Ran".
    public let label: String
    /// The path or command that follows the label.
    public let subject: String?
    /// The whole path or command, when `subject` holds only a part of it. It shows when the step opens.
    public let fullSubject: String?
    public let status: ToolStepStatus
    /// Replaces the status word when it would say too little, such as "Failed · exit 2".
    public let statusText: String?
    /// The answer in one sentence.
    public let reason: String?
    /// What a helper did inside this step, in one phrase.
    public let progress: String?
    public let output: ToolStepOutput?
    /// Whether the step belongs to the step above it. It is drawn indented.
    public let isNested: Bool

    public init(
        id: String, label: String, subject: String? = nil, fullSubject: String? = nil, status: ToolStepStatus,
        statusText: String? = nil, reason: String? = nil, progress: String? = nil, output: ToolStepOutput? = nil,
        isNested: Bool = false
    ) {
        self.id = id
        self.label = label
        self.subject = subject
        self.fullSubject = fullSubject
        self.status = status
        self.statusText = statusText
        self.reason = reason
        self.progress = progress
        self.output = output
        self.isNested = isNested
    }

    /// The words that say how the step ended, if there is anything to say.
    var statusWord: String? { statusText ?? status.word }

    /// The output, unless it is empty and complete.
    var shownOutput: ToolStepOutput? {
        output.flatMap { $0.text.isEmpty && $0.omittedCharacters == 0 ? nil : $0 }
    }

    /// Whether the row has something to open.
    var hasDetails: Bool { shownOutput != nil || fullSubject != nil }
}

/// What did not go well in a run, such as "1 failed".
@available(macOS 14, *)
public struct ToolRunNote: Sendable, Equatable {
    public let text: String
    public let isFailure: Bool

    public init(text: String, isFailure: Bool) {
        self.text = text
        self.isFailure = isFailure
    }
}

/// Tool steps that ran one after another, with the line that sums them up.
@available(macOS 14, *)
public struct ToolRun: Sendable, Equatable {
    /// The summary, such as "Read 7 files, ran 1 command".
    public let title: String
    /// What runs right now. It replaces the summary until the caller clears it.
    public let runningText: String?
    /// Nil when every step ended well.
    public let note: ToolRunNote?
    public let steps: [ToolStep]

    public init(title: String, runningText: String? = nil, note: ToolRunNote? = nil, steps: [ToolStep]) {
        self.title = title
        self.runningText = runningText
        self.note = note
        self.steps = steps
    }

    var headline: String { runningText ?? title }

    /// The summary line as assistive technology reads it.
    var spoken: String { [headline, note?.text].compactMap(\.self).joined(separator: ", ") }

    /// The only step, when its answer says more than its row would repeat.
    var explainedStep: ToolStep? {
        guard steps.count == 1, let step = steps.first, step.reason != nil else { return nil }
        return step
    }
}

/// Text split into pages of about the same height. A line longer than a page continues on the next one,
/// so no text is lost and what sits below the page stays in reach.
struct OutputPages: Equatable {
    struct Page: Equatable {
        let text: String
        /// The lines on this page, counted from 1.
        let lines: ClosedRange<Int>
        /// Whether the last line goes on on the next page.
        let continues: Bool
    }

    let pages: [Page]
    let lineCount: Int

    /// - Parameters:
    ///   - rows: How many rows a page holds.
    ///   - columns: About how many characters fit in one row.
    init(text: String, rows: Int, columns: Int) {
        var lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        if lines.count > 1, lines.last?.isEmpty == true { lines.removeLast() }

        var pages: [Page] = []
        var parts: [String] = []
        var first = 1
        var last = 1
        var used = 0
        func turnPage(continues: Bool) {
            pages.append(Page(text: parts.joined(separator: "\n"), lines: first...last, continues: continues))
            parts = []
            used = 0
        }
        for (index, line) in lines.enumerated() {
            var rest = line
            repeat {
                if used >= rows { turnPage(continues: last == index + 1) }
                if parts.isEmpty { first = index + 1 }
                last = index + 1
                let part = rest.prefix((rows - used) * columns)
                parts.append(String(part))
                used += max(1, (part.count + columns - 1) / columns)
                rest = rest.dropFirst(part.count)
            } while !rest.isEmpty
        }
        turnPage(continues: false)
        self.pages = pages
        lineCount = lines.count
    }
}
