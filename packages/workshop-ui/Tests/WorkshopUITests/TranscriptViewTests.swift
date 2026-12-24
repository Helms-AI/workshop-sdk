import AppKit
import SwiftUI
import Testing
import UIBase
import WorkshopTheme
@testable import WorkshopUI

/// The transcript views: a run of tool steps, one step, a marker line and a request card.
@MainActor
struct TranscriptViewTests {
    // MARK: Hosting

    @MainActor private final class Box<Value> {
        var value: Value
        init(_ value: Value) { self.value = value }
        var binding: Binding<Value> { Binding(get: { self.value }, set: { self.value = $0 }) }
    }

    @MainActor private struct Node {
        let label: String
        let value: String
        let isButton: Bool
        let press: () -> Bool
    }

    /// Holds a view in a window, so its buttons can be pressed through the accessibility tree.
    @MainActor private final class Stage {
        private let window: NSWindow
        private let host: NSHostingView<AnyView>

        init(_ view: some View, width: Double = 520, theme: ThemeTokens = .helms) {
            _ = NSApplication.shared
            host = NSHostingView(rootView: Self.dressed(view, width: width, theme: theme))
            window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: width, height: 900), styleMask: [.borderless],
                backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            settle()
        }

        private static func dressed(_ view: some View, width: Double, theme: ThemeTokens) -> AnyView {
            AnyView(
                view.frame(width: width).frame(height: 900, alignment: .top)
                    .environment(\.workshopTheme, theme)
                    .environment(\.accessibilityEnabled, true))
        }

        func show(_ view: some View, width: Double = 520) {
            host.rootView = Self.dressed(view, width: width, theme: .helms)
            settle()
        }

        func settle() {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
        }

        var nodes: [Node] {
            var found: [Node] = []
            func visit(_ object: AnyObject) {
                let role = object.accessibilityRole?()
                let readValue: (() -> Any?)? = object.accessibilityValue
                let raw = readValue?() as? String
                // Plain text speaks through its value, a control through its label.
                let spoken = object.accessibilityLabel?() ?? ""
                found.append(Node(
                    label: spoken.isEmpty ? raw ?? "" : spoken, value: raw ?? "", isButton: role == .button,
                    press: { object.accessibilityPerformPress?() ?? false }))
                for child in object.accessibilityChildren?() ?? [] { visit(child as AnyObject) }
            }
            visit(host)
            return found
        }

        func says(_ text: String) -> Bool { nodes.contains { $0.label.contains(text) } }

        func button(_ text: String) -> Node? { nodes.first { $0.isButton && $0.label.contains(text) } }

        func press(_ text: String) throws {
            let target = try #require(button(text), "No button says \(text)")
            #expect(target.press())
            settle()
        }

        func close() {
            window.contentView = nil
            window.close()
        }
    }

    private static func fitted(_ view: some View, width: Double) -> CGSize {
        NSHostingController(rootView: view.environment(\.workshopTheme, .helms))
            .sizeThatFits(in: CGSize(width: width, height: 10_000))
    }

    private static func steps(_ count: Int) -> [ToolStep] {
        (1...count).map { ToolStep(id: "s\($0)", label: "Read", subject: "Sources/File\($0).swift", status: .done) }
    }

    // MARK: A run of steps

    @Test func aRunOpensToItsStepsAndTellsItsOwner() throws {
        let isExpanded = Box(false)
        let run = ToolRun(title: "Read 7 files", steps: Self.steps(7))
        let stage = Stage(ToolRunView(run: run, isExpanded: isExpanded.binding))
        defer { stage.close() }
        #expect(stage.button("Read 7 files")?.value == "Collapsed")
        #expect(!stage.says("File1.swift"))

        try stage.press("Read 7 files")
        #expect(isExpanded.value)
        stage.show(ToolRunView(run: run, isExpanded: isExpanded.binding))
        #expect(stage.button("Read 7 files")?.value == "Expanded")
        #expect(stage.says("File1.swift"))
        #expect(stage.says("File5.swift"))
        #expect(!stage.says("File6.swift"))

        try stage.press("Next page")
        #expect(stage.says("File7.swift"))
        #expect(!stage.says("File1.swift"))
    }

    @Test func aRunSpeaksWhatRunsNowAndWhatWentWrong() {
        let note = ToolRunNote(text: "1 failed", isFailure: true)
        let run = ToolRun(title: "Ran 2 commands", runningText: "Running make check", note: note, steps: Self.steps(2))
        #expect(run.headline == "Running make check")
        #expect(run.spoken == "Running make check, 1 failed")
        #expect(ToolRun(title: "Ran 2 commands", steps: []).spoken == "Ran 2 commands")
    }

    @Test func aSingleExplainedStepShowsItsAnswerInsteadOfRepeatingItsRow() {
        let step = ToolStep(
            id: "a", label: "Opened", subject: "Settings", status: .failed, reason: "The panel was already open.",
            output: ToolStepOutput(text: "code 4"))
        let run = ToolRun(title: "Opened Settings", steps: [step])
        #expect(run.explainedStep == step)
        #expect(ToolRun(title: "Two", steps: [step, step]).explainedStep == nil)
        #expect(ToolRun(title: "Plain", steps: Self.steps(1)).explainedStep == nil)

        let stage = Stage(ToolRunView(run: run, isExpanded: .constant(true)))
        defer { stage.close() }
        #expect(stage.says("The panel was already open."))
        #expect(stage.says("Settings"))
        #expect(stage.says("code 4"))
    }

    // MARK: One step

    @Test func aStepOpensAndClosesItsOutput() throws {
        let step = ToolStep(
            id: "a", label: "Ran", subject: "make check", fullSubject: "make check --verbose", status: .done,
            output: ToolStepOutput(text: "All good", omittedCharacters: 1200))
        let stage = Stage(ToolStepRow(step: step))
        defer { stage.close() }
        #expect(!stage.says("All good"))
        try stage.press("make check")
        #expect(stage.says("All good"))
        #expect(stage.says("make check --verbose"))
        #expect(stage.says("1200 characters are not shown"))
        try stage.press("make check")
        #expect(!stage.says("All good"))
    }

    @Test func aStepWithNothingToOpenIsNotAButton() {
        let stage = Stage(ToolStepRow(step: ToolStep(id: "a", label: "Read", status: .running, progress: "3 steps so far")))
        defer { stage.close() }
        #expect(stage.nodes.filter(\.isButton).isEmpty)
        #expect(stage.says("Running"))
        #expect(stage.says("3 steps so far"))
        #expect(!ToolStep(id: "b", label: "Ran", status: .done, output: ToolStepOutput(text: "")).hasDetails)
    }

    @Test func aFailureOpensItselfAtTheEndOfItsOutput() throws {
        let text = (1...20).map { "line-\($0)-end" }.joined(separator: "\n")
        func step(_ status: ToolStepStatus) -> ToolStep {
            ToolStep(id: "a", label: "Ran", subject: "make", status: status, output: ToolStepOutput(text: text))
        }
        let stage = Stage(ToolStepRow(step: step(.running)))
        defer { stage.close() }
        #expect(!stage.says("line-20-end"))
        // The step fails while its row is on screen.
        stage.show(ToolStepRow(step: step(.failed)))
        #expect(stage.says("Failed"))
        #expect(stage.says("line-20-end"))
        #expect(!stage.says("line-1-end"))
        try stage.press("Previous page")
        #expect(stage.says("line-9-end"))
        // The reader's choice wins over the default.
        try stage.press("Ran")
        #expect(!stage.says("line-9-end"))
    }

    @Test func everyStatusHasItsWord() {
        #expect(ToolStepStatus.allCases.map(\.word) == ["Running", nil, "Failed", "Declined", "Did not finish"])
        #expect(ToolStep(id: "a", label: "Ran", status: .failed, statusText: "Failed · exit 2").statusWord == "Failed · exit 2")
        #expect(ToolStep(id: "a", label: "Ran", status: .declined).statusWord == "Declined")
    }

    // MARK: Output pages

    @Test func outputIsSplitIntoPagesWithoutLosingText() {
        let short = OutputPages(text: "a\nb\nc\n", rows: 2, columns: 10)
        #expect(short.pages.map(\.text) == ["a\nb", "c"])
        #expect(short.pages.map(\.lines) == [1...2, 3...3])
        #expect(short.lineCount == 3)

        // One long line fills several pages, so it cannot push the buttons below it away.
        let long = OutputPages(text: String(repeating: "x", count: 45), rows: 2, columns: 10)
        #expect(long.pages.map(\.text.count) == [20, 20, 5])
        #expect(long.pages.map(\.lines) == [1...1, 1...1, 1...1])

        let mixed = "short\n" + String(repeating: "y", count: 25) + "\nend"
        let pages = OutputPages(text: mixed, rows: 2, columns: 10).pages.map(\.text)
        #expect(pages == ["short\n" + String(repeating: "y", count: 10), String(repeating: "y", count: 15), "end"])
        #expect(OutputPages(text: "", rows: 2, columns: 10).pages.map(\.text) == [""])
    }

    @Test func aPageSaysWhenItsLastLineGoesOn() throws {
        let cut = OutputPages(text: String(repeating: "x", count: 45), rows: 2, columns: 10)
        #expect(cut.pages.map(\.continues) == [true, true, false])
        #expect(OutputPages(text: "a\nb\nc", rows: 2, columns: 10).pages.map(\.continues) == [false, false])

        let text = String(repeating: "word ", count: 60)
        let prompt = RequestPrompt(id: "r", title: "Run it?", preview: ToolStepOutput(text: text), actions: [])
        let stage = Stage(RequestCard(prompt: prompt) { _ in })
        defer { stage.close() }
        #expect(stage.says("The line continues on the next page"))
        try stage.press("Next page")
        #expect(!stage.says("The line continues on the next page"))
    }

    // MARK: A request

    private static let prompt = RequestPrompt(
        id: "r1", title: "Run this command?", asker: "Assistant", message: "It writes to the build folder.",
        preview: ToolStepOutput(text: "make check"),
        actions: [
            RequestAction(id: "once", title: "Allow once", role: .primary),
            RequestAction(id: "always", title: "Always allow", role: .primary),
            RequestAction(id: "no", title: "Decline", role: .quiet),
        ])

    @Test func aRequestReportsTheChosenAction() throws {
        let chosen = Box<[String]>([])
        let stage = Stage(RequestCard(prompt: Self.prompt) { chosen.value.append($0) })
        defer { stage.close() }
        #expect(stage.says("Needs your answer"))
        #expect(stage.says("Run this command?"))
        #expect(stage.says("Asked by Assistant"))
        #expect(stage.says("It writes to the build folder."))
        #expect(stage.says("make check"))
        #expect(chosen.value.isEmpty)
        try stage.press("Allow once")
        try stage.press("Decline")
        #expect(chosen.value == ["once", "no"])
    }

    @Test func onlyOneActionIsPrimary() {
        let variants = Self.prompt.actions.map { Self.prompt.variant(of: $0) }
        #expect(variants == [.primary, .default, .quiet])
        let plain = RequestPrompt(id: "r", title: "T", actions: [RequestAction(id: "a", title: "A")])
        let plainVariants = plain.actions.map { plain.variant(of: $0) }
        #expect(plainVariants == [.default])
    }

    @Test func anUnavailableActionSaysWhyAndCannotBePressed() throws {
        let chosen = Box<[String]>([])
        let prompt = RequestPrompt(id: "r", title: "Which database?", actions: [
            RequestAction(id: "send", title: "Send answer", role: .primary, unavailableReason: "Choose an answer first."),
            RequestAction(id: "skip", title: "Skip", role: .quiet, unavailableReason: "Choose an answer first."),
        ])
        #expect(prompt.unavailableReasons == ["Choose an answer first."])
        let stage = Stage(RequestCard(prompt: prompt) { chosen.value.append($0) } content: { Text("Pick one") })
        defer { stage.close() }
        #expect(stage.says("Pick one"))
        #expect(stage.says("Choose an answer first."))
        _ = stage.button("Send answer")?.press()
        stage.settle()
        #expect(chosen.value.isEmpty)
    }

    @Test func theNextRequestStartsAtItsFirstPage() throws {
        func prompt(_ id: String) -> RequestPrompt {
            RequestPrompt(
                id: id, title: id, preview: ToolStepOutput(text: (1...14).map { "\(id)-\($0)-end" }.joined(separator: "\n")),
                actions: [RequestAction(id: "ok", title: "OK")])
        }
        let stage = Stage(RequestCard(prompt: prompt("one")) { _ in })
        defer { stage.close() }
        try stage.press("Next page")
        #expect(stage.says("one-7-end"))
        stage.show(RequestCard(prompt: prompt("two")) { _ in })
        #expect(stage.says("two-1-end"))
        #expect(!stage.says("two-7-end"))
    }

    // MARK: The marker

    @Test func aMarkerSpeaksItsMeaning() {
        let stage = Stage(TranscriptMarker("Plan mode", accessibilityLabel: "Mode changed. Plan mode"))
        defer { stage.close() }
        #expect(stage.says("Mode changed. Plan mode"))
        let plain = Stage(TranscriptMarker("New session"))
        defer { plain.close() }
        #expect(plain.says("New session"))
    }

    // MARK: Size and identity

    @Test(arguments: [200.0, 240, 320, 640])
    func nothingIsWiderThanItsColumn(_ width: Double) {
        let long = "Sources/Features/Search/VeryLongFolderName/AnotherLongFolderName/SearchFieldTests.swift"
        let step = ToolStep(
            id: "a", label: "Searched the whole project", subject: long, fullSubject: long, status: .failed,
            statusText: "Failed · exit 127", reason: "No file matched the pattern.",
            output: ToolStepOutput(text: String(repeating: "word ", count: 60)))
        let run = ToolRun(
            title: "Searched \(long)", note: ToolRunNote(text: "1 failed, 2 declined", isFailure: true),
            steps: [step] + Self.steps(12))
        let prompt = RequestPrompt(
            id: "r", title: "Allow the assistant to change \(long)?", preview: ToolStepOutput(text: long),
            actions: [
                RequestAction(id: "a", title: "Yes, and allow every later change in this folder", role: .primary),
                RequestAction(id: "b", title: "No"),
            ])
        #expect(Self.fitted(ToolStepRow(step: step), width: width).width <= width)
        #expect(Self.fitted(ToolRunView(run: run, isExpanded: .constant(true)), width: width).width <= width)
        #expect(Self.fitted(ToolRunView(run: run, isExpanded: .constant(false)), width: width).width <= width)
        #expect(Self.fitted(RequestCard(prompt: prompt) { _ in }, width: width).width <= width)
        #expect(Self.fitted(TranscriptMarker("Plan mode ended · Accept edits mode"), width: width).width <= width)
    }

    @Test func aNarrowStepMovesItsPartsToTheirOwnLines() {
        let step = ToolStep(id: "a", label: "Searched the project", subject: "Sources/A.swift", status: .failed)
        #expect(Self.fitted(ToolStepRow(step: step), width: 200).height > Self.fitted(ToolStepRow(step: step), width: 600).height)
    }

    /// A row that cannot open has no other place for the end of a long path.
    @Test(arguments: [240.0, 320])
    func aLongSubjectWrapsWhenTheRowCannotOpen(_ width: Double) {
        func height(_ subject: String, full: String? = nil) -> Double {
            let step = ToolStep(id: "a", label: "Read", subject: subject, fullSubject: full, status: .done)
            return Self.fitted(ToolStepRow(step: step), width: width).height
        }
        let long = "Sources/Features/Search/Filters/AnotherLongFolder/SearchFieldTests.swift"
        #expect(height(long) > height("A.swift"))
        #expect(height(long, full: long) == height("A.swift", full: "A.swift"))
    }

    @Test func theGallerySampleCanBePressed() throws {
        let stage = Stage(ComponentGallery.requestCard.sample)
        defer { stage.close() }
        try stage.press("Skip")
    }

    @Test func aStepWithoutASubjectLeavesNoGap() {
        func height(_ subject: String?) -> Double {
            let step = ToolStep(id: "a", label: "Asked a helper", subject: subject, status: .unfinished)
            return Self.fitted(ToolStepRow(step: step), width: 120).height
        }
        #expect(height(nil) < height("x"))
    }

    @Test func viewsDeclareTheirPlaceInTheDesign() {
        let run = ToolRunView(run: ToolRun(title: "Read 2 files", steps: Self.steps(2)), isExpanded: .constant(false))
        #expect(run.componentDescriptor.id == "organism.tool-run")
        #expect(run.componentDescriptor.atomicLevel == .organism)
        let row = ToolStepRow(step: Self.steps(1)[0])
        #expect(row.componentDescriptor.id == "molecule.tool-step.s1")
        #expect(row.componentDescriptor.atomicLevel == .molecule)
        let marker = TranscriptMarker("Plan mode")
        #expect(marker.componentDescriptor.id == "molecule.transcript-marker")
        #expect(marker.componentDescriptor.atomicLevel == .molecule)
        let card = RequestCard(prompt: Self.prompt) { _ in }
        #expect(card.componentDescriptor.id == "organism.request-card.r1")
        #expect(card.componentDescriptor.atomicLevel == .organism)
    }
}
