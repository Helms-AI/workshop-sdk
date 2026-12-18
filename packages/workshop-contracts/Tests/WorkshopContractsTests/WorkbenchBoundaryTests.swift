import Foundation
import Testing
import WorkshopContracts

struct WorkbenchBoundaryTests {
    @Test func anOpenServiceHasNoProviderOrInventedLatency() throws {
        let service = ServiceNode(
            id: "outline", name: "Outline", plane: .channels, contract: "example/outline@1",
            origin: .thirdParty, implementation: .open, backingSummary: "Unbound",
            metrics: .init(errorCount: 1)
        )
        let node = service.asDebugNode
        #expect(node.kind == .openSlot)
        #expect(node.pluginID == service.id)
        #expect(node.capabilities.isEmpty)
        #expect(!node.properties.contains { $0.name == "Providers" })
        let metrics = try #require(node.properties.first { $0.name == "Metrics" })
        #expect(metrics.value == "0 calls · 1 err")

        struct Template: Decodable {
            struct Binding: Decodable { let provider: String }
            let bindings: [String: Binding]
        }
        let template = try JSONDecoder().decode(Template.self, from: Data(service.bindingSnippet.utf8))
        #expect(template.bindings[service.contract]?.provider == "my-provider-id")
    }

    @Test func aRootSlotIsDistinctFromAChildAtTheSameDepth() {
        func slot(_ id: String, parent: String? = nil, depth: Int = 0) -> DebugNode {
            DebugNode(
                id: id, name: id, pluginID: "outline", origin: .thirdParty, kind: .openSlot,
                implementation: .open, version: "1.0.0", enabled: true, depth: depth, parentID: parent
            )
        }
        let root = slot("sidebar")
        let envelope = DebugSlotEnvelope(action: "Inspect", node: root)
        #expect(envelope.parentID == nil)
        #expect(envelope.promptSummary.contains("Parent: root"))
        func graph(childDepth: Int) -> ADEWorkbenchGraph {
            let child = slot("detail", parent: root.id, depth: childDepth)
            return ADEWorkbenchGraph(projection: .init(
                projectName: "Notes", developerLevel: .external, nodes: [root, child]
            ))
        }
        #expect(graph(childDepth: 0).validateInvariants() == [
            "Depth inversion on detail (L0) under sidebar (L0)."
        ])
        #expect(graph(childDepth: 1).validateInvariants().isEmpty)
    }

    @Test func displayOnlyOptionsCanBeChosenWithoutEnablingContact() {
        let options = [
            PluginPanel.Option(id: "writer", label: "Writer"),
            PluginPanel.Option(id: "reader", label: "Reader", card: .init(rows: [.init(id: "role", label: "Reviewer")]))
        ]
        let panel = PluginPanel(revision: 2, root: .init(
            "people", .search(prompt: "Find someone", query: "", options: options, action: "Select")
        ))
        #expect(panel.valid)
        for option in options {
            #expect(panel.accepts(.init(control: "people", revision: 2, input: .choose(option.id))))
            let contact = PluginPanel.Input.contact(option: option.id, kind: .message, subject: "Review", body: "Ready")
            #expect(!panel.accepts(.init(control: "people", revision: 2, input: contact)))
        }
    }

    @Test func namingPriorityAppliesOnlyToMatchingStyles() throws {
        struct Generator: ADENameGeneratorProvider {
            let providerID: String
            let priority: Int
            let supportedStyles: Set<ADENameStyle>
            func generateName(for request: ADENameGeneratorRequest) -> String { providerID }
        }
        let port = ADENameGeneratorPort(providers: [
            Generator(providerID: "fallback", priority: 1, supportedStyles: [.callsign]),
            Generator(providerID: "editor", priority: 5, supportedStyles: [.freeform]),
            Generator(providerID: "reviewer", priority: 3, supportedStyles: [.callsign])
        ])
        #expect(try port.generate(for: .init(style: .callsign)) == "reviewer")
        #expect(try port.generate(for: .init(style: .freeform)) == "editor")
        #expect(throws: BindingIssue.unavailable) { try port.generate(for: .init(style: .oneSyllable)) }
    }

    @Test func removingAPluginPreservesOtherProjectOverrides() {
        var state = ProjectPluginPoolState(globalEnabledByDefault: ["outline": true])
        state.setEnabled(true, pluginID: "outline", in: "notes")
        state.setEnabled(true, pluginID: "search", in: "notes")
        state.removePlugin("outline")
        #expect(!state.isEnabled(pluginID: "outline", in: "notes"))
        #expect(!state.isEnabled(pluginID: "outline", in: "other"))
        #expect(state.isEnabled(pluginID: "search", in: "notes"))
        #expect(!state.isEnabled(pluginID: "search", in: "other"))
    }

    @Test func scopedLegacyContractsWithoutAChannelStillRespectTheRequiredRange() {
        let contract = "@example/outline"
        let version = "2.1.0+preview"
        #expect(WorkshopCompatibilitySolver.isValidVersion(version))
        #expect(!WorkshopCompatibilitySolver.isValidVersion("^2.0.0"))
        func evaluate(_ range: String) -> PluginUpgradeResolution {
            let package = WorkshopPluginPackageManifest(
                id: "outline", name: "Outline", version: version, summary: "Outline a document",
                repositoryURL: "https://example.org/outline", buildStamp: .init(),
                providedContracts: [.init(contract: contract, version: version)],
                consumedContracts: [.init(contract: contract, versionRange: range, isRequired: true)]
            )
            return WorkshopCompatibilitySolver.evaluate(candidate: package, host: .init())
        }
        #expect(evaluate("^2.0.0") == .readyToHotMount)
        guard case .blocked(let reasons) = evaluate("^1.0.0") else {
            Issue.record("Incompatible legacy contract was accepted")
            return
        }
        #expect(reasons.contains { $0.contains(contract) && $0.contains("^1.0.0") })
    }
}
