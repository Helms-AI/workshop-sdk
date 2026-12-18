import SPIKernel
import Testing

/// Each case owns its entire catalog and transport. No operation crosses a process boundary.
enum Scenario: CaseIterable, Sendable {
    case offline, denied, malformed, supplied

    func catalog(
        _ contract: String,
        features: [String] = [],
        replies: [String: SpiJsonValue]
    ) -> SpiContainer {
        guard self != .offline else { return SpiContainer() }
        let handlers: [String: StaticDemoSpiTransport.Handler] = replies.mapValues { value in
            { _, _ in
                switch self {
                case .malformed: return .null
                case .denied: throw SpiProviderError(code: "DENIED", message: "Denied")
                case .supplied, .offline: return value
                }
            }
        }
        let descriptor = SpiProviderDescriptor(
            contract: contract, contractVersion: contract.hasSuffix("@0.1") ? "0.1.0" : "1.0.0",
            id: "example", features: Array(replies.keys) + features, transport: "static"
        )
        return SpiContainer(providers: [descriptor], transport: StaticDemoSpiTransport(defaultHandlers: handlers))
    }
}

func payload<Value: Encodable>(_ value: Value) throws -> SpiJsonValue {
    try SpiJsonValue.fromEncodable(value)
}

@Suite("Typed SPI operations")
struct ContractScenarios {
    @Test(arguments: Scenario.allCases)
    func lifecycle(_ scenario: Scenario) async throws {
        let action = try payload(Wire.harnessLifecycleOperationResult)
        let container = try scenario.catalog(HarnessLifecyclePort.contract, replies: [
            "inspect": payload(Wire.harnessLifecycleSnapshot), "install": action, "update": action, "remove": action
        ])
        let lifecycle = HarnessLifecyclePort(container: container)
        if scenario == .denied {
            #expect(throws: SpiProviderError.self) { try lifecycle.install(harnessId: "test") }
            return
        }
        let available = scenario == .supplied
        #expect(try lifecycle.inspect(harnessId: "test").installed == available)
        #expect(try await lifecycle.inspectAsync(harnessId: "test").installed == available)
        #expect(try lifecycle.install(harnessId: "test").ok == available)
        #expect(try lifecycle.remove(harnessId: "test").ok == available)
        #expect(try lifecycle.update(harnessId: "test").ok == available)
        #expect(try await lifecycle.installAsync(harnessId: "test").verified == available)
        #expect(try await lifecycle.updateAsync(harnessId: "test").verified == available)
        #expect(try await lifecycle.removeAsync(harnessId: "test").verified == available)
    }

    @Test(arguments: Scenario.allCases)
    func harness(_ scenario: Scenario) async throws {
        let action = try payload(Wire.harnessAuthOperationResult)
        let refresh = HarnessAuthRefreshOutcome.refreshed(Wire.harnessAuthSnapshot)
        let container = try scenario.catalog(HarnessAuthPort.contract, replies: [
            "capabilities": payload(Wire.harnessAuthCapabilities), "status": payload(Wire.harnessAuthSnapshot),
            "sign-in": action, "sign-out": action, "refresh": payload(refresh)
        ])
        let auth = HarnessAuthPort(container: container)
        if scenario == .denied {
            #expect(throws: SpiProviderError.self) { try auth.signIn(harnessId: "test") }
            return
        }
        let available = scenario == .supplied
        let capabilities = available ? Wire.harnessAuthCapabilities : .unsupported
        #expect(try auth.capabilities(harnessId: "test") == capabilities)
        #expect(try await auth.capabilitiesAsync(harnessId: "test") == capabilities)
        #expect(try auth.status(harnessId: "test").state == (available ? .signedOut : .unavailable))
        #expect(try await auth.statusAsync(harnessId: "test").state == (available ? .signedOut : .unavailable))
        #expect(try auth.signIn(harnessId: "test", profileId: "demo", method: .oauth).ok == available)
        #expect(try auth.signOut(harnessId: "test").ok == available)
        #expect(try await auth.signInAsync(harnessId: "test").verified == available)
        #expect(try await auth.signOutAsync(harnessId: "test").verified == available)
        let current = try auth.refresh(harnessId: "test")
        let deferred = try await auth.refreshAsync(harnessId: "test")
        #expect((current == refresh) == available)
        #expect((deferred == refresh) == available)
    }

    @Test func expiryAndRefresh() throws {
        let lifecycle = Wire.harnessTokenLifecycle
        let expiry = try #require(lifecycle.expiresAt)
        #expect(lifecycle.evaluatedState(now: expiry) == .expired)
        #expect(lifecycle.evaluatedState(now: expiry.addingTimeInterval(-30)) == .expiringSoon)
        #expect(lifecycle.evaluatedState(now: expiry.addingTimeInterval(-1_000)) == .signedIn)
        #expect(HarnessTokenLifecycle().evaluatedState(now: expiry) == .signedIn)
        let outcomes: [HarnessAuthRefreshOutcome] = [
            .refreshed(Wire.harnessAuthSnapshot), .alreadyFresh(Wire.harnessAuthSnapshot),
            .reauthRequired(reason: "renew", snapshot: Wire.harnessAuthSnapshot), .unsupported(reason: "offline")
        ]
        #expect(try payload(outcomes).decode([HarnessAuthRefreshOutcome].self) == outcomes)
    }

    @Test(arguments: Scenario.allCases)
    func installer(_ scenario: Scenario) throws {
        let records = try payload([Wire.installedPluginReleaseRecord])
        let receipt = try payload(Wire.pluginInstallReceipt)
        let container = try scenario.catalog(PluginInstallerPort.contract, replies: [
            "list_installed": records, "inspect_repo": payload(Wire.pluginInspectResult),
            "install_plugin": receipt, "rollback_plugin": receipt, "uninstall_plugin": receipt,
            "set_project_enabled": .object(["records": records])
        ])
        let installer = PluginInstallerPort(container: container)
        let available = scenario == .supplied
        let items = available ? [Wire.installedPluginReleaseRecord] : []
        #expect(installer.listCatalogAndInstalled() == items)
        #expect(installer.inspectRepository(repoRef: "example/project").compatible == available)
        #expect(installer.setProjectEnabled(pluginID: "test", projectID: "sample", enabled: true) == items)
        let receipts = [
            installer.installOrUpgrade(repoRef: "example/project", approvedCapabilities: ["preview"], projectID: "sample"),
            installer.rollback(pluginID: "test"),
            installer.uninstallTransparently(pluginID: "test")
        ]
        for result in receipts {
            #expect(result.ok == available)
            if scenario == .denied { #expect(result.errorCode == "DENIED") }
            if !available { #expect(result.record == nil) }
        }
    }

    @Test(arguments: Scenario.allCases)
    func roadmap(_ scenario: Scenario) throws {
        let workspace = try payload(Wire.northstarWorkspaceSnapshot)
        let container = try scenario.catalog(NorthstarRoadmapPort.contract, replies: [
            "load_workspace": workspace, "upsert_step": workspace, "steer_idea": workspace, "verify_ship": workspace,
            "harvest_reality": payload(Wire.realityDossierSummary), "generate_swarm_brief": payload(Wire.swarmPlanBrief),
            "portfolio_rollup": payload([Wire.portfolioProjectScorecard]), "validate_and_sync": payload(Wire.northstarSyncReceipt)
        ])
        let roadmap = NorthstarRoadmapPort(container: container)
        let path = "/example/project"
        let available = scenario == .supplied
        #expect(roadmap.loadWorkspace(repoPath: path).initialized == available)
        #expect(roadmap.upsertStep(repoPath: path, command: Wire.stepUpsertCommand).initialized == available)
        #expect(roadmap.steerIdea(repoPath: path, ideaID: "idea", action: .promote).initialized == available)
        #expect(roadmap.verifyAndShip(repoPath: path, command: Wire.verifyShipCommand).initialized == available)
        #expect(roadmap.harvestReality(repoPath: path).recentCommits.isEmpty != available)
        let brief = roadmap.generateSwarmBrief(repoPath: path, focusTopic: "sample", horizon: .now)
        #expect(brief.codexPrompt.isEmpty != available)
        #expect(roadmap.validateAndSync(repoPath: path).ok == available)
        #expect(roadmap.portfolioRollup(projectPaths: [path]).first?.initialized == available)
    }
}
