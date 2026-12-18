import WorkshopContracts
import WorkshopKit
import Foundation
import Testing

struct ProjectCommandTests {
    @Test func everyStepHasATitle() {
        let titles = ProjectCommand.Step.allCases.map(\.title)
        #expect(Set(titles).count == ProjectCommand.Step.allCases.count)
        #expect(ProjectCommand.Step.room.title == "Show project room")
        #expect(ProjectCommand.Step.sessions.title == "Show remote sessions")
    }

    @Test func titlesAndStepsAreBounded() throws {
        let command = try ProjectCommand(title: "  Review   pass ", steps: [.source, .diff])
        #expect(command.title == "Review pass")
        #expect(command.id == "project.review-pass")
        #expect(command.contract == ProjectCommand.schema)
        for title in ["a", String(repeating: "a", count: 41), "Review!"] {
            #expect(throws: ProjectCommand.Issue.invalidName) { try ProjectCommand(title: title, steps: [.source]) }
        }
        #expect(throws: ProjectCommand.Issue.invalidSteps) { try ProjectCommand(title: "Review", steps: []) }
        #expect(throws: ProjectCommand.Issue.invalidSteps) { try ProjectCommand(title: "Review", steps: [.source, .source]) }
        #expect(throws: ProjectCommand.Issue.invalidSteps) {
            try ProjectCommand(title: "Review", steps: [.source, .split, .debug, .shell, .tools, .plugins, .theme])
        }
    }

    @Test func decodingRevalidatesTheSchema() throws {
        let command = try ProjectCommand(title: "Review", steps: [.shell])
        let data = try JSONEncoder().encode(command)
        #expect(try JSONDecoder().decode(ProjectCommand.self, from: data) == command)
        let forged = String(decoding: data, as: UTF8.self).replacingOccurrences(of: ProjectCommand.schema, with: "ade.other@0.1")
        #expect(throws: ProjectCommand.Issue.incompatible) { try JSONDecoder().decode(ProjectCommand.self, from: Data(forged.utf8)) }
    }
}

struct CommandBuilderTests {
    private func request(_ text: String, op: String = "compose", contract: String = CommandBuilder.descriptor.contract) -> Request<String> {
        Request(id: "r1", contract: contract, op: op, params: text)
    }

    @Test func composesAliasesAndRawSteps() throws {
        let command = try CommandBuilder.compose(request("Debug pass that opens the debugger and open terminal + diff"))
        #expect(command.title == "Debug pass")
        #expect(command.steps == [.debug, .shell, .diff])
        #expect(try CommandBuilder.compose(request("Split=split the editor")).steps == [.split])
    }

    @Test func refusesForeignRequestsAndUnknownSteps() {
        #expect(throws: BindingIssue.incompatible) { try CommandBuilder.compose(request("A=diff", op: "run")) }
        #expect(throws: BindingIssue.incompatible) { try CommandBuilder.compose(request("A=diff", contract: "ade/other@0.1")) }
        #expect(throws: BindingIssue.incompatible) { try CommandBuilder.compose(request(String(repeating: "a", count: 513))) }
        #expect(throws: BindingIssue.incompatible) {
            try CommandBuilder.compose(Request(id: "", contract: CommandBuilder.descriptor.contract, op: "compose", params: "A=diff"))
        }
        #expect(throws: ProjectCommand.Issue.invalidSteps) { try CommandBuilder.compose(request("Review diff")) }
        #expect(throws: ProjectCommand.Issue.invalidSteps) { try CommandBuilder.compose(request("Review=diff=source")) }
        #expect(throws: ProjectCommand.Issue.invalidSteps) { try CommandBuilder.compose(request("Review=launch rockets")) }
    }
}

struct PanelDraftContentTests {
    @Test func panelOutputRoundTripsThroughItsCatalog() throws {
        let revision = UUID()
        let output = #"{"name":"Notes","summary":"Team notes","sections":[{"heading":"Why","text":"Keep notes"}]}"#
        let draft = try PanelDraft(output: Data(output.utf8), revision: revision)
        #expect(draft.marketplace.id == "draft-" + revision.uuidString.lowercased())
        #expect(draft.marketplace.plugins.first?.id == "panel")
        let imported = try PanelDraft(catalog: draft.marketplace.encoded())
        #expect(imported.marketplace == draft.marketplace)
    }

    @Test func panelOutputIsBounded() throws {
        let sections = (0..<7).map { #"{"heading":"H\#($0)","text":"T"}"# }.joined(separator: ",")
        let output = #"{"name":"Notes","summary":"Team notes","sections":[\#(sections)]}"#
        #expect(throws: Marketplace.Issue.format) { try PanelDraft(output: Data(output.utf8), revision: UUID()) }
    }

    @Test func importsRefuseForeignCatalogShapes() throws {
        let revision = UUID().uuidString.lowercased()
        func catalog(id: String = "draft-" + revision, plugin: String = "panel", sections: Int = 1) -> Data {
            let items = (0..<sections).map { #"{"heading":"H\#($0)","text":"T"}"# }.joined(separator: ",")
            return Data(#"{"contract":"ade/marketplace@1","id":"\#(id)","name":"Workshop project","version":"1.0.0","plugins":[{"id":"\#(plugin)","name":"Notes","version":"1.0.0","author":"Workshop project","summary":"S","license":"Private","interface":"ade/panel@0.1","sections":[\#(items)]}]}"#.utf8)
        }
        #expect(try PanelDraft(catalog: catalog()).marketplace.plugins.count == 1)
        #expect(throws: Marketplace.Issue.format) { try PanelDraft(catalog: catalog(sections: 7)) }
        #expect(throws: Marketplace.Issue.invalid) { try PanelDraft(catalog: catalog(plugin: "other")) }
        #expect(throws: Marketplace.Issue.invalid) { try PanelDraft(catalog: catalog(id: "draft-not-a-uuid")) }
        #expect(throws: Marketplace.Issue.invalid) { try PanelDraft(catalog: catalog(plugin: "text-tool-v1")) }
    }
}
