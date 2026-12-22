import Foundation
import Testing
import WorkshopContracts
import WorkshopKit

struct AuthoringTests {
    @Test func panelBuildersPreserveFeatureLevels() throws {
        #expect(Panel.descriptor.version == WorkshopSDKRelease.version)
        #expect(CommandBuilder.descriptor.version == WorkshopSDKRelease.version)
        let root = Panel.column("root", [
            Panel.section("section", "Plan", [
                Panel.label("title", "Title"), Panel.badge("count", "3"),
                Panel.row("actions", [Panel.button("open", "Open"), Panel.toggle("show", "Show", isOn: true)]),
            ]),
            Panel.slot("details")
        ])
        let first = try Panel.build(revision: 1, root: root)
        #expect(first.contract == PluginPanel.contractID)
        #expect(first.offers(slot: "details"))
        let sample = Panel.Option(id: "a", label: "Sample")
        let second = try Panel.build(revision: 2, root: Panel.column("options", [
            Panel.light("status", .ok, "Ready"),
            Panel.choice("choose", prompt: "Item", options: [sample], action: "Choose"),
            Panel.confirm("delete", "Delete", question: "Delete this item?", verb: "Delete"),
        ]))
        #expect(second.contract == PluginPanel.currentID)
        let third = try Panel.build(revision: 3, root: Panel.column("search", [
            Panel.search("lookup", prompt: "Name", query: "", options: [sample], action: "Add"),
            Panel.person("author", sample),
        ]))
        #expect(third.contract == PluginPanel.latestID)
        let fourth = try Panel.build(revision: 4, root: Panel.text("summary", "First line\nSecond line"))
        #expect(fourth.contract == PluginPanel.textID)
        #expect(throws: BindingIssue.incompatible) { try Panel.build(revision: 5, root: Panel.text("summary", " ")) }
        #expect(throws: BindingIssue.incompatible) { try Panel.build(revision: -1, root: root) }
    }

    @MainActor @Test func publicationChecksBeforeInvoking() throws {
        let point = ExtensionPoint<String, Int>(contract: "example/length@0.1", operation: "length")
        var calls = 0
        let publication = SPIPublication(point) { text in
            calls += 1
            return text.count
        }
        let reply = try publication.receive(.init(id: "r", contract: point.contract, op: "length", params: "hello"))
        #expect(reply.id == "r")
        #expect(reply.value == 5)
        for (id, contract, operation) in [("", point.contract, "length"), ("r", "other", "length"), ("r", point.contract, "copy")] {
            #expect(throws: BindingIssue.incompatible) {
                try publication.receive(.init(id: id, contract: contract, op: operation, params: "hello"))
            }
        }
        #expect(calls == 1)
    }

    @Test func declarativeTextToolsRoundTripAndBoundData() throws {
        let data = Data(#"{"name":"Tidy","summary":"Normalize","operations":["trim","removeEmpty","deduplicate","sort","uppercase","lowercase"]}"#.utf8)
        let draft = try PanelDraft(textTool: data, revision: UUID())
        let restored = try PanelDraft(catalog: draft.marketplace.encoded())
        #expect(restored.marketplace == draft.marketplace)
        let listing = try #require(restored.marketplace.plugins.first)
        let recipe = try #require(TextRecipe(listing: listing))
        #expect(try recipe.transform("Bea  \n \nAda\nBea") == "ada\nbea")
        #expect(throws: Marketplace.Issue.invalid) { try TextRecipe(operations: [.trim, .trim]) }
        #expect(throws: Marketplace.Issue.invalid) { try TextRecipe(operations: []) }
        #expect(throws: Marketplace.Issue.size) { try recipe.transform(String(repeating: "a", count: Marketplace.byteLimit + 1)) }
        #expect(throws: Marketplace.Issue.size) { try PanelDraft(output: Data(count: Marketplace.byteLimit + 1), revision: UUID()) }
        let extra = Data(#"{"name":"Test","summary":"Extra","operations":["trim"],"extra":true}"#.utf8)
        #expect(throws: Marketplace.Issue.format) { try PanelDraft(textTool: extra, revision: UUID()) }
    }

    @Test func legacyLintDoesNotAcceptMismatchedClaims() throws {
        func lint(schema: String = WorkshopPluginPackageManifest.schemaID, id: String = "example.notes",
                  version: String = "1.0.0", stamp: WorkshopPluginBuildStamp = .init(),
                  offers: [ProvidedSpiContractSpec] = [], owner: String = "example.notes",
                  stageID: String = "notes", slash: String = "/notes", slashOwner: String = "example.notes") throws {
            try WorkshopPluginBuilder.validateManifest(.init(
                schema: schema, id: id, name: "Notes", version: version, summary: "Edit notes",
                repositoryURL: "https://example.org/notes", buildStamp: stamp, providedContracts: offers,
                stages: [.init(id: stageID, pluginID: owner, title: "Notes", iconSystemName: "note", breadcrumbLabel: "Notes")],
                slashCommands: [.init(command: slash, pluginID: slashOwner, summary: "Notes")]
            ))
        }
        try lint(offers: [.init(contract: "@example/notes@1", version: "1.0.1")])
        #expect(throws: WorkshopPluginBuildError.invalidSchema("old")) { try lint(schema: "old") }
        for invalid in ["", ".", "../etc", "a..b", "a.", "c/d", "sp ace"] {
            #expect(throws: WorkshopPluginBuildError.invalidPluginID(invalid)) { try lint(id: invalid) }
        }
        #expect(throws: WorkshopPluginBuildError.invalidVersion("1.2")) { try lint(version: "1.2") }
        #expect(throws: WorkshopPluginBuildError.missingSdkInterfaceDigest) { try lint(stamp: .init(sdkInterfaceSHA256: "")) }
        for stamp in [WorkshopPluginBuildStamp(sdkVersion: "0.0.1"), .init(sdkAbiEpoch: -1), .init(sdkInterfaceSHA256: "changed")] {
            #expect(throws: WorkshopPluginBuildError.incompatibleSDK) { try lint(stamp: stamp) }
        }
        #expect(throws: WorkshopPluginBuildError.invalidContractNamespace("missing")) {
            try lint(offers: [.init(contract: "missing", version: "1.0.0")])
        }
        #expect(throws: WorkshopPluginBuildError.invalidVersion("1")) {
            try lint(offers: [.init(contract: "sample@1", version: "1")])
        }
        let mismatch = WorkshopPluginBuildError.mismatchedContributionOwner(expected: "example.notes", actual: "other")
        #expect(throws: mismatch) { try lint(owner: "other") }
        #expect(throws: mismatch) { try lint(slashOwner: "other") }
        #expect(throws: WorkshopPluginBuildError.invalidContractNamespace("")) { try lint(stageID: "") }
        #expect(throws: WorkshopPluginBuildError.invalidSlashCommand("bad")) { try lint(slash: "bad") }
    }
}
