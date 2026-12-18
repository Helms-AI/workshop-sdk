import Foundation
import Testing
import WorkshopContracts

struct InspectionTests {
    private func service(_ id: String, downstream: [String] = [], provider: String = "sample") -> ServiceNode {
        ServiceNode(id: id, name: id, plane: .channels, contract: "example/notes@1",
                    origin: .thirdParty, implementation: .live, backingSummary: "Sample",
                    providers: [provider], upstreamUINodeIDs: ["panel"], downstreamServiceIDs: downstream,
                    metrics: .init(callCount: 12, errorCount: 1, lastLatencyMs: 35), faultMode: .offline)
    }

    private func graph(_ services: [ServiceNode]) -> ADEFullStackGraph {
        let root = DebugProjection(projectName: "Example", developerLevel: .external, nodes: [])
        return .init(frontend: .init(projection: root), backend: .init(services: services))
    }

    @Test func duplicateServicesAreReported() {
        let first = service("notes")
        #expect(graph([first, first]).validateFullStackInvariants() == ["Duplicate service IDs detected in backend service graph."])
    }

    @Test func bindingSnippetEscapesProviderIdentifiers() throws {
        let value = "provider\"with\\bytes"
        let snippet = service("one", provider: value).bindingSnippet
        struct Bindings: Decodable {
            struct Binding: Decodable { let provider: String }
            let bindings: [String: Binding]
        }
        let decoded = try JSONDecoder().decode(Bindings.self, from: Data(snippet.utf8))
        #expect(decoded.bindings["example/notes@1"]?.provider == value)
    }

    @Test func missingEdgesAndActivityRemainInspectable() throws {
        let notes = service("notes", downstream: ["store"])
        let store = service("store")
        let complete = graph([notes, store])
        #expect(complete.validateFullStackInvariants().isEmpty)
        #expect(graph([notes]).validateFullStackInvariants().count == 1)
        #expect(complete.backend.liveCount == 2)
        #expect(complete.backend.mockCount == 0)
        #expect(complete.backend.stubCount == 0)
        #expect(complete.backend.openCount == 0)
        #expect(complete.backend.livePercentage == 100)
        #expect(complete.frontend.summary.livePercentage == 100)
        #expect(graph([]).backend.livePercentage == 100)
        #expect(complete.backend.services(in: .channels) == [notes, store])
        #expect(complete.backend.services(forUINodeID: "panel") == [notes, store])
        #expect(complete.backend.service(id: "store") == store)
        let inspected = notes.asDebugNode
        #expect(inspected.primaryContract == notes.contract)
        #expect(inspected.capabilities.map(\.name) == ["sample"])
        #expect(inspected.properties.map(\.name) == ["Plane", "Backing", "Providers", "UI Consumers", "Downstream", "Metrics", "Fault Active"])
        let envelope = DebugSlotEnvelope(action: "Inspect", node: inspected)
        #expect(envelope.promptSummary.contains("sample"))
        #expect(try JSONDecoder().decode(ADEFullStackGraph.self, from: JSONEncoder().encode(complete)) == complete)
    }

    @Test func filtersAndGraphChecksOperateOnSnapshots() throws {
        let provider = DebugCompatibleProvider(id: "p", name: "Provider", contract: "example/status@1", backing: .fixture, active: false)
        let trace = DebugTraceEntry(id: "1", contract: provider.contract, operation: "read", status: "ok")
        let root = DebugNode(id: "panel", name: "Panel", pluginID: "p", origin: .firstParty, kind: .panel,
                             version: "1.0.0", enabled: true, depth: 0,
                             seams: [.init(contract: provider.contract, publicContract: true)],
                             compatibleProviders: [provider], recentTraces: [trace])
        let child = DebugNode(id: "detail", name: "Detail", pluginID: "child", origin: .thirdParty,
                              kind: .openSlot, implementation: .fixture, version: "1.0.0",
                              enabled: false, depth: 1, parentID: "panel")
        let handle = ServiceLifecycleHandle(id: "sample", name: "Handle", kind: .subscription, owner: "p", active: false)
        let projection = DebugProjection(projectName: "Notes", developerLevel: .external, nodes: [root, child],
                                         serviceGraph: .init(services: [], lifecycleHandles: [handle], recentTraces: [trace]))
        #expect(projection.maxDepth == 1)
        #expect(projection.rootNodes == [root])
        #expect(projection.children(of: "panel") == [child])
        #expect(projection.node(id: "detail") == child)
        #expect(projection.ancestry(of: "detail") == [root, child])
        #expect(projection.count(for: PluginAudience.thirdParty) == 1)
        #expect(projection.count(for: DebugImplementationState.live) == 1)
        var filter = DebugFilter()
        filter.toggleOrigin(.firstParty)
        #expect(projection.visibleNodes(matching: filter) == [child])
        filter.toggleOrigin(.firstParty)
        filter.toggleImplementation(.fixture)
        #expect(projection.visibleNodes(matching: filter) == [root])
        filter.toggleImplementation(.fixture)
        filter.isolatedDepth = 1
        #expect(projection.visibleNodes(matching: filter) == [child])
        let valid = ADEWorkbenchGraph(projection: projection)
        #expect(valid.validateInvariants().isEmpty)
        #expect(valid.summary.livePercentage == 50)
        let bad = DebugNode(id: "sample", name: "Bad", pluginID: "sample", origin: .thirdParty,
                            kind: .openSlot, version: "1.0.0", enabled: true, depth: 0, parentID: "surface:toolbar")
        let broken = ADEWorkbenchGraph(projection: .init(projectName: "Notes", developerLevel: .system, nodes: [root, root, bad]))
        #expect(broken.validateInvariants().count == 5)
        #expect(DebugSlotEnvelope(action: "Read", node: bad).promptSummary.contains("render"))
        #expect(try JSONDecoder().decode(DebugProjection.self, from: JSONEncoder().encode(projection)) == projection)
    }

    @Test func profilesDescribeFeaturesWithoutModifyingGlobalState() {
        let developer = InspectorModeProfile.developerMode
        #expect(developer.features == InspectorCapabilityFeature.developerModeDefault)
        #expect(developer.adding(.faultInjection).contains(.faultInjection))
        #expect(!developer.contains(.faultInjection))
        #expect(!InspectorModeProfile.debugMode.removing(.boundaries).contains(.boundaries))
        #expect(DeveloperModeContract.descriptor.contract == developer.modeContract)
        let draft = SlotDraftPreview(id: "draft", slotID: "slot", containerName: "Panel", title: "Title",
                                     phase: .previewing, boundContracts: ["sample@1"], previewText: "Hello")
        #expect(draft.phase.badgeLabel == "PREVIEW")
        #expect(SlotDraftPhase.allCases.map(\.badgeLabel) == ["PLANNING", "WIRING", "PREVIEW", "READY"])
    }

    @Test func displayLabelsPreserveStableIdentifiers() {
        #expect(DebugDeveloperLevel.allCases.map(\.displayName) == ["External", "Internal", "System"])
        #expect(DebugDeveloperLevel.allCases.map(\.id) == DebugDeveloperLevel.allCases.map(\.rawValue))
        #expect(DebugPluginKind.allCases.map(\.displayName) == ["Surface slot", "Installed panel", "Extension seam", "Service", "Open plugin slot"])
        #expect(DebugImplementationState.allCases.map(\.shortLabel) == ["LIVE", "MOCK", "STUB", "OPEN"])
        #expect(DebugImplementationState.allCases.map(\.id) == DebugImplementationState.allCases.map(\.rawValue))
        #expect(Set(DebugImplementationState.allCases.map(\.displayName)).count == 4)
        #expect(DebugPresentationModeID.unified.id == "unified")
        #expect(DebugPresentationModeID.unified.displayName.hasSuffix(DebugPresentationModeID.unified.shortName))
        #expect(ServiceBindingKind.allCases.map(\.shortLabel) == ["DEL", "SUB", "TASK", "GRANT"])
        #expect(ServicePlane.allCases.map(\.shortLabel) == ["SPI", "HOST", "EIP", "STORE", "EDGE"])
        #expect(ServicePlane.allCases.map(\.id) == ServicePlane.allCases.map(\.rawValue))
        #expect(Set(ServicePlane.allCases.map(\.displayName)).count == 5)
        #expect(ServiceFaultMode.allCases.map(\.shortBadge) == [nil, "OFFLINE", "DENIED", "MISS"])
        #expect(ServiceFaultMode.allCases.map(\.id) == ServiceFaultMode.allCases.map(\.rawValue))
        #expect(Set(ServiceFaultMode.allCases.map(\.displayName)).count == 4)
    }
}
