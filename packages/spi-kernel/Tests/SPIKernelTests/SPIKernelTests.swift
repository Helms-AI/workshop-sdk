import Foundation
import SPIKernel
import Testing

@Suite("SPIKernel")
struct SPIKernelTests {
    // MARK: - SemVer & Channel Matching

    @Test("SpiSemver parses valid versions and rejects invalid ones")
    func semverParsing() throws {
        let parsed = try #require(SpiSemver.parse("v2.3.4-beta.1+build.42"))
        #expect(parsed.major == 2)
        #expect(parsed.minor == 3)
        #expect(parsed.patch == 4)
        #expect(parsed.prerelease == ["beta", "1"])
        #expect(parsed.build == "build.42")

        #expect(SpiSemver.parse("01.0.0") == nil)
        #expect(SpiSemver.parse("1.2") == nil)
        #expect(SpiSemver.parse("1.2.3-") == nil)
    }

    @Test("SpiSemver compares versions, matches epochs, and evaluates ranges")
    func semverComparisonAndRanges() {
        #expect(SpiSemver.compare("2.0.0-alpha.1", "2.0.0") < 0)
        #expect(SpiSemver.compare("2.1.0", "2.0.9") > 0)
        #expect(SpiSemver.compare("1.2.3", "1.2.3") == 0)

        #expect(SpiSemver.epoch("2.4.1") == "2")
        #expect(SpiSemver.epoch("0.3.7") == "0.3")
        #expect(SpiSemver.contractChannelEpoch("@helms-ai/ade-harness@2") == "2")
        #expect(SpiSemver.contractChannelEpoch("rulebook-engine@0.1") == "0.1")
        #expect(SpiSemver.contractVersionMatchesChannel(contractId: "@helms-ai/ade-harness@2", version: "2.3.0"))
        #expect(!SpiSemver.contractVersionMatchesChannel(contractId: "@helms-ai/ade-harness@2", version: "1.9.0"))

        #expect(SpiSemver.satisfies("2.4.1", range: "^2.0.0"))
        #expect(!SpiSemver.satisfies("3.0.0", range: "^2.0.0"))
        #expect(SpiSemver.satisfies("1.2.5", range: "~1.2.0"))
        #expect(!SpiSemver.satisfies("1.3.0", range: "~1.2.0"))
        #expect(SpiSemver.satisfies("2.0.0", range: "^1.0.0 || ^2.0.0"))
        #expect(!SpiSemver.satisfies("2.1.0-rc.1", range: "^2.0.0"))
        #expect(SpiSemver.satisfies("2.1.0-rc.1", range: "^2.0.0", includePrerelease: true))
    }

    // MARK: - JSON Value, NDJSON, Pipeline & Collection

    @Test("SpiJsonValue encodes and decodes typed payloads cleanly")
    func jsonValueRoundTrip() throws {
        struct SamplePayload: Codable, Equatable {
            let name: String
            let count: Int
            let active: Bool
        }

        let original = SamplePayload(name: "workshop", count: 7, active: true)
        let jsonValue = try SpiJsonValue.fromEncodable(original)
        let decoded = try jsonValue.decode(SamplePayload.self)
        #expect(decoded == original)
        #expect(jsonValue.objectValue?["count"]?.isInteger == true)
        #expect(jsonValue.objectValue?["count"]?.isNumber == true)
        #expect(jsonValue.objectValue?["name"]?.isNumber == false)
    }

    @Test("SpiNdjson parses multiple responses and skips empty lines")
    func ndjsonParsing() throws {
        let r1 = SpiWireResponse(id: "req-1", ok: true, provider: "p1", result: .object(["ok": .bool(true)]))
        let r2 = SpiWireResponse(
            id: "req-2",
            ok: false,
            provider: "p2",
            error: SpiProviderError(code: "UNAVAILABLE", message: "offline", retryable: true)
        )
        let encoder = JSONEncoder()
        let raw = try [
            String(decoding: encoder.encode(r1), as: UTF8.self),
            "",
            String(decoding: encoder.encode(r2), as: UTF8.self),
        ].joined(separator: "\n")

        let parsed = try SpiNdjson.parseResponses(raw)
        #expect(parsed == [r1, r2])
    }

    @Test("SpiPipeline enforces fail-fast deny and fail-closed semantics")
    func pipelineExecution() throws {
        let allowStage = try JSONDecoder().decode(
            SpiPipelineStage.self,
            from: Data(#"{"id":"s1","ok":true,"decision":"allow"}"#.utf8)
        )
        let askStage = try JSONDecoder().decode(
            SpiPipelineStage.self,
            from: Data(#"{"id":"s2","ok":true,"decision":"ask"}"#.utf8)
        )
        let denyStage = try JSONDecoder().decode(
            SpiPipelineStage.self,
            from: Data(#"{"id":"s3","ok":true,"decision":"deny"}"#.utf8)
        )
        let failedStage = try JSONDecoder().decode(
            SpiPipelineStage.self,
            from: Data(#"{"id":"s4","ok":false,"errorCode":"CRASH"}"#.utf8)
        )

        let denyResult = SpiPipeline.executeFailFastDeny(stages: [allowStage, denyStage, askStage])
        #expect(denyResult.shortCircuited == true)
        #expect(denyResult.decision == "deny")
        #expect(denyResult.executedCount == 2)
        #expect(denyResult.failClosed == false)

        let failClosedResult = SpiPipeline.executeFailFastDeny(stages: [allowStage, failedStage, askStage], failMode: "fail-closed")
        #expect(failClosedResult.shortCircuited == true)
        #expect(failClosedResult.decision == "deny")
        #expect(failClosedResult.executedCount == 2)
        #expect(failClosedResult.failClosed == true)

        let askResult = SpiPipeline.executeFailFastDeny(stages: [allowStage, failedStage, askStage], failMode: "fail-open")
        #expect(askResult.shortCircuited == false)
        #expect(askResult.decision == "ask")
        #expect(askResult.executedCount == 3)
    }

    @Test("SpiCollection aggregates contributors in isolation")
    func collectionAggregation() throws {
        let c1 = try JSONDecoder().decode(
            SpiCollectionContributor.self,
            from: Data(#"{"id":"c1","ok":true,"items":["a"]}"#.utf8)
        )
        let c2 = try JSONDecoder().decode(
            SpiCollectionContributor.self,
            from: Data(#"{"id":"c2","ok":false,"errorCode":"TIMEOUT"}"#.utf8)
        )
        let result = SpiCollection.executeIsolated(contributors: [c1, c2])
        #expect(result.ok == true)
        #expect(result.successIds == ["c1"])
        #expect(result.errorIds == ["c2"])
    }

    // MARK: - Container, Transports & Wire Tap

    @Test("SpiContainer derives canonical env var and directory names")
    func containerNamingConventions() {
        #expect(SpiContainer.contractToEnvVar("@helms-ai/ade-harness@2") == "HARNESS_SPI_HELMS_AI_ADE_HARNESS_2_PROVIDER")
        #expect(SpiContainer.contractDirName("@helms-ai/ade-harness@2") == "@helms-ai__ade-harness@2")
    }

    @Test("SpiContainer resolves explicit builtin override and falls back cleanly when empty")
    func containerResolutionFallback() {
        let pinnedContainer = SpiContainer(
            pins: [ADEHarnessContractPort.contract: "builtin"]
        )
        let pinnedPlan = pinnedContainer.resolve(contract: ADEHarnessContractPort.contract)
        #expect(pinnedPlan.tier == "explicit")
        #expect(pinnedPlan.directive == "builtin")
        #expect(pinnedPlan.selected.isEmpty)

        let emptyContainer = SpiContainer()
        let fallbackPlan = emptyContainer.resolve(contract: ADEHarnessContractPort.contract)
        #expect(fallbackPlan.tier == "fallback")
        #expect(fallbackPlan.directive == "builtin")
        #expect(fallbackPlan.selected.isEmpty)
    }

    @Test("AuthorizedSpiTransport enforces authorization before delegating")
    func authorizedTransportEnforcement() throws {
        let descriptor = SpiProviderDescriptor(
            contract: ADEHarnessContractPort.contract,
            contractVersion: "2.0.0",
            id: "demo-harness",
            transport: "static"
        )
        let staticTransport = StaticDemoSpiTransport(handlers: [
            "demo-harness": [
                "echo": { _, params in .object(params) }
            ]
        ])
        let guarded = AuthorizedSpiTransport(wrapping: staticTransport) { _, op in
            op == "echo"
        }

        let allowed = try guarded.invoke(descriptor: descriptor, op: "echo", params: ["k": .string("v")])
        #expect(allowed.ok == true)
        #expect(allowed.result == .object(["k": .string("v")]))

        let denied = try guarded.invoke(descriptor: descriptor, op: "restricted", params: [:])
        #expect(denied.ok == false)
        #expect(denied.error?.code == "DENIED")
    }

    // MARK: - Port Descriptor & Contract Invariants

    @Test("ADEHarnessContractPort selects by priority, honors explicit override, and invokes typed payloads")
    func adeHarnessContractPortSelectionAndInvocation() throws {
        struct PingInput: Codable, Equatable {
            let workspace: String
        }
        struct PingOutput: Codable, Equatable {
            let workspace: String
            let provider: String
        }

        let lowPriority = SpiProviderDescriptor(
            contract: ADEHarnessContractPort.contract,
            contractVersion: "2.0.0",
            id: "harness-low",
            priority: 50,
            transport: "static"
        )
        let highPriority = SpiProviderDescriptor(
            contract: ADEHarnessContractPort.contract,
            contractVersion: "2.2.0",
            id: "harness-high",
            priority: 200,
            transport: "static"
        )
        let wrongChannel = SpiProviderDescriptor(
            contract: ADEHarnessContractPort.contract,
            contractVersion: "1.9.0",
            id: "harness-legacy",
            priority: 999,
            transport: "static"
        )

        let transport = StaticDemoSpiTransport(defaultHandlers: [
            "ping": { descriptor, params in
                .object([
                    "workspace": params["workspace"] ?? .string(""),
                    "provider": .string(descriptor.id),
                ])
            }
        ])
        let container = ADESpiMode.staticDemo(transport: transport).makeContainer()

        let autoPort = ADEHarnessContractPort(
            container: container,
            injectedProviders: [lowPriority, wrongChannel, highPriority]
        )
        let autoPlan = autoPort.activePlan()
        #expect(autoPlan.tier == "auto-priority")
        #expect(autoPlan.selected.map(\.id) == ["harness-high"])

        let reply = try autoPort.invoke(op: "ping", params: PingInput(workspace: "workshop"), as: PingOutput.self)
        #expect(reply.providerId == "harness-high")
        #expect(reply.value == PingOutput(workspace: "workshop", provider: "harness-high"))

        let explicitPort = ADEHarnessContractPort(
            container: container,
            injectedProviders: [lowPriority, highPriority],
            explicitProvider: "harness-low"
        )
        let explicitPlan = explicitPort.activePlan()
        #expect(explicitPlan.tier == "explicit")
        #expect(explicitPlan.selected.map(\.id) == ["harness-low"])
    }

    @Test("Wire-level SPI contract identifiers remain preserved across core ports")
    func wireLevelContractInvariants() {
        #expect(ADEHarnessContractPort.contract == "@helms-ai/ade-harness@2")
        #expect(NorthstarRoadmapPort.contract == "@helms-ai/northstar-roadmap@1")
        #expect(ProjectRegistryPort.contract == "@helms-ai/project-registry@1")
        #expect(PluginInstallerPort.contract == "@helms-ai/plugin-installer@1")
        #expect(SCMProviderPort.contract == "@helms-ai/scm-provider@1")
        #expect(HarnessAuthPort.contract == "@helms-ai/harness-auth@1")
        #expect(HarnessLifecyclePort.contract == "@helms-ai/harness-lifecycle@1")
        #expect(TerminalSurfacePort.contract == "@helms-ai/terminal-surface@1")
        #expect(TerminalProcessPort.contract == "@helms-ai/terminal-process@1")
        #expect(TerminalWallLayoutPort.contract == "@helms-ai/terminal-wall-layout@1")
        #expect(WorkspaceWindowPolicyPort.contract == "@helms-ai/workspace-window-policy@1")
        #expect(ShellSlotPort.contract == "ade/shell-slot@1")
        #expect(DebugInspectorPort.contract == "ade/debug-inspector@1")
        #expect(HotReloadPort.contract == "ade/hot-reload@1")
        #expect(AgentMessagingPort.contract == "agent-messaging@1")
        #expect(PolicyGuardPort.contract == "policy-guard@1")
        #expect(RulebookEnginePort.contract == "rulebook-engine@0.1")
        #expect(SecretProviderPort.contract == "secret-provider@0.1")
        #expect(VoiceProfilePort.contract == "voice-profile@0.1")
    }

    // MARK: - TerminalWallActiveLayout Multi-Tab & Legacy v2 Decoding

    @Test("TerminalWallActiveLayout supports multi-tab persistence and decodes legacy v2 single-tree JSON")
    func terminalWallActiveLayoutMultiTabAndLegacyDecoding() throws {
        let rootA = TerminalWallTreeOps.buildGrid(.twoByOne, workingDirectory: "/example/a")
        let rootB = TerminalWallTreeOps.buildGrid(.twoByTwo, workingDirectory: "/example/b")
        let tab1 = TerminalWallTab(id: "tab-a", title: "Frontend", root: rootA, focusedPaneID: "pane-1")
        let tab2 = TerminalWallTab(id: "tab-b", title: "Swarm", root: rootB, focusedPaneID: "pane-3", zoomedPaneID: "pane-3")

        let multiTab = TerminalWallActiveLayout(
            projectID: "workshop",
            tabs: [tab1, tab2],
            activeTabID: "tab-b",
            updatedAt: "2026-12-17T10:00:00Z"
        )
        #expect(multiTab.root == rootB)
        #expect(multiTab.focusedPaneID == "pane-3")
        #expect(multiTab.zoomedPaneID == "pane-3")

        let encodedMulti = try JSONEncoder().encode(multiTab)
        let decodedMulti = try JSONDecoder().decode(TerminalWallActiveLayout.self, from: encodedMulti)
        #expect(decodedMulti == multiTab)
        #expect(decodedMulti.tabs.count == 2)
        #expect(decodedMulti.activeTabID == "tab-b")

        // Fallback to first tab when activeTabID is nil or unknown
        let fallbackActive = TerminalWallActiveLayout(
            projectID: "workshop",
            tabs: [tab1, tab2],
            activeTabID: "missing-tab",
            updatedAt: "2026-12-17T10:01:00Z"
        )
        #expect(fallbackActive.root == rootA)
        #expect(fallbackActive.focusedPaneID == "pane-1")
        #expect(fallbackActive.zoomedPaneID == nil)

        // Legacy convenience initializer wraps in tab-1 ("Wall 1")
        let legacyInit = TerminalWallActiveLayout(
            projectID: "workshop",
            root: rootA,
            focusedPaneID: "pane-2",
            zoomedPaneID: "pane-2",
            updatedAt: "2026-12-17T10:02:00Z"
        )
        #expect(legacyInit.tabs.count == 1)
        #expect(legacyInit.tabs[0].id == "tab-1")
        #expect(legacyInit.tabs[0].title == "Wall 1")
        #expect(legacyInit.activeTabID == "tab-1")
        #expect(legacyInit.root == rootA)
        #expect(legacyInit.focusedPaneID == "pane-2")
        #expect(legacyInit.zoomedPaneID == "pane-2")

        // Decode raw legacy v2 payload (no `tabs` or `activeTabID`, only `root`/`focusedPaneID`/`zoomedPaneID`/`updatedAt`)
        struct LegacyV2ActiveLayoutWire: Encodable {
            let projectID: String
            let root: TerminalSplitNode
            let focusedPaneID: String?
            let zoomedPaneID: String?
            let updatedAt: String
        }
        let v2Wire = LegacyV2ActiveLayoutWire(
            projectID: "legacy-proj",
            root: rootB,
            focusedPaneID: "pane-4",
            zoomedPaneID: "pane-4",
            updatedAt: "2026-12-16T08:00:00Z"
        )
        let v2Data = try JSONEncoder().encode(v2Wire)
        let upgraded = try JSONDecoder().decode(TerminalWallActiveLayout.self, from: v2Data)
        #expect(upgraded.projectID == "legacy-proj")
        #expect(upgraded.tabs.count == 1)
        #expect(upgraded.tabs[0].id == "tab-1")
        #expect(upgraded.tabs[0].title == "Wall 1")
        #expect(upgraded.activeTabID == "tab-1")
        #expect(upgraded.root == rootB)
        #expect(upgraded.focusedPaneID == "pane-4")
        #expect(upgraded.zoomedPaneID == "pane-4")
        #expect(upgraded.updatedAt == "2026-12-16T08:00:00Z")
    }

    // MARK: - TerminalWallTreeOps Mutations, Grid Detection & Directional Focus

    @Test("TerminalWallTreeOps renames, swaps, detects grid presets, and resolves geometric neighbors")
    func terminalWallTreeOpsMutationsAndDirectionalFocus() throws {
        // 1. detectGridPreset across all standard presets and resized ratios
        for preset in TerminalGridPreset.allCases {
            let grid = TerminalWallTreeOps.buildGrid(preset, workingDirectory: "/example/repo")
            #expect(TerminalWallTreeOps.detectGridPreset(in: grid) == preset)
        }
        let resized2x2 = TerminalWallTreeOps.resize(
            node: TerminalWallTreeOps.buildGrid(.twoByTwo, workingDirectory: "/example/repo"),
            splitID: "grid-top",
            ratio: 0.3
        )
        #expect(TerminalWallTreeOps.detectGridPreset(in: resized2x2) == .twoByTwo)

        // Asymmetric 3-pane L-shape should not match any grid preset
        let lShape = TerminalWallTreeOps.split(
            node: TerminalWallTreeOps.buildGrid(.twoByOne, workingDirectory: "/example/repo"),
            paneID: "pane-2",
            axis: .vertical,
            newPane: TerminalPaneSpec(
                id: "pane-3",
                title: "Watcher",
                launchKind: .command,
                command: "swift test",
                workingDirectory: "/example/repo",
                worktreePath: "/example/wt",
                autoWakeEnabled: true,
                autoWakeMailbox: "architect",
                autoWakeMode: .resume,
                autoWakeMentionedOnly: true
            ),
            splitID: "s-right"
        )
        #expect(TerminalWallTreeOps.detectGridPreset(in: lShape) == nil)

        // 2. renamePane preserves all metadata and ignores unknown IDs
        let renamed = TerminalWallTreeOps.renamePane(in: lShape, paneID: "pane-3", title: "Test Watcher")
        let pane3 = try #require(TerminalWallTreeOps.allPanes(in: renamed).first(where: { $0.id == "pane-3" }))
        #expect(pane3.title == "Test Watcher")
        #expect(pane3.command == "swift test")
        #expect(pane3.worktreePath == "/example/wt")
        #expect(pane3.autoWakeEnabled == true)
        #expect(pane3.autoWakeMailbox == "architect")
        #expect(pane3.autoWakeMode == .resume)
        #expect(pane3.autoWakeMentionedOnly == true)
        #expect(TerminalWallTreeOps.renamePane(in: renamed, paneID: "nonexistent", title: "Nope") == renamed)

        // 3. swapPanes swaps positions while preserving pane IDs/specs and split structure
        let swapped = TerminalWallTreeOps.swapPanes(in: renamed, firstPaneID: "pane-1", secondPaneID: "pane-3")
        #expect(TerminalWallTreeOps.allPanes(in: swapped).map(\.id) == ["pane-3", "pane-2", "pane-1"])
        #expect(TerminalWallTreeOps.swapPanes(in: swapped, firstPaneID: "pane-1", secondPaneID: "pane-1") == swapped)
        #expect(TerminalWallTreeOps.swapPanes(in: swapped, firstPaneID: "pane-1", secondPaneID: "missing") == swapped)

        // 4. focusNeighbor in 3x2 grid and asymmetric L-shape
        let viewport = TerminalWallViewportSize(width: 1200, height: 800)
        let grid3x2 = TerminalWallTreeOps.buildGrid(.threeByTwo, workingDirectory: "/example/repo")
        let geos3x2 = TerminalWallTreeOps.computeLayout(node: grid3x2, viewport: viewport)
        // Top row: pane-1, pane-2, pane-3; Bottom row: pane-4, pane-5, pane-6
        #expect(TerminalWallTreeOps.focusNeighbor(from: "pane-1", direction: .right, geometries: geos3x2) == "pane-2")
        #expect(TerminalWallTreeOps.focusNeighbor(from: "pane-2", direction: .right, geometries: geos3x2) == "pane-3")
        #expect(TerminalWallTreeOps.focusNeighbor(from: "pane-2", direction: .left, geometries: geos3x2) == "pane-1")
        #expect(TerminalWallTreeOps.focusNeighbor(from: "pane-2", direction: .down, geometries: geos3x2) == "pane-5")
        #expect(TerminalWallTreeOps.focusNeighbor(from: "pane-5", direction: .up, geometries: geos3x2) == "pane-2")
        #expect(TerminalWallTreeOps.focusNeighbor(from: "pane-1", direction: .left, geometries: geos3x2) == nil)
        #expect(TerminalWallTreeOps.focusNeighbor(from: "pane-1", direction: .up, geometries: geos3x2) == nil)
        #expect(TerminalWallTreeOps.focusNeighbor(from: "pane-6", direction: .right, geometries: geos3x2) == nil)
        #expect(TerminalWallTreeOps.focusNeighbor(from: "pane-6", direction: .down, geometries: geos3x2) == nil)
        #expect(TerminalWallTreeOps.focusNeighbor(from: "missing", direction: .right, geometries: geos3x2) == nil)

        // Asymmetric L-shape: pane-1 full left, pane-2 top-right, pane-3 bottom-right
        let geosL = TerminalWallTreeOps.computeLayout(node: lShape, viewport: viewport)
        #expect(TerminalWallTreeOps.focusNeighbor(from: "pane-1", direction: .right, geometries: geosL) == "pane-2")
        #expect(TerminalWallTreeOps.focusNeighbor(from: "pane-3", direction: .left, geometries: geosL) == "pane-1")
        #expect(TerminalWallTreeOps.focusNeighbor(from: "pane-2", direction: .down, geometries: geosL) == "pane-3")
        #expect(TerminalWallTreeOps.focusNeighbor(from: "pane-3", direction: .up, geometries: geosL) == "pane-2")
    }
}
