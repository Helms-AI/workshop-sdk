import Foundation
import SPIKernel
import Testing

@Suite("Settings, projects and policies")
struct SettingsTests {
    private func verify<Value: Equatable>(
        _ scenario: Scenario, _ expected: Value, operation: () throws -> Value,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        switch scenario {
        case .supplied:
            let value = try operation()
            #expect(value == expected, sourceLocation: sourceLocation)
        case .malformed:
            #expect(throws: DecodingError.self, sourceLocation: sourceLocation) { try operation() }
        case .denied, .offline:
            do {
                _ = try operation()
                Issue.record("An unavailable operation succeeded", sourceLocation: sourceLocation)
            } catch let error as SpiProviderError {
                #expect(error.code == (scenario == .offline ? "UNBOUND" : "DENIED"), sourceLocation: sourceLocation)
            }
        }
    }

    @Test(arguments: Scenario.allCases)
    func testSettingsDestination(_ scenario: Scenario) throws {
        let catalog = try scenario.catalog(SettingsDestinationPort.contract, replies: [
            "listScopes": .object(["scopes": payload([Wire.settingsScopeDescriptor])]),
            "readSnapshot": payload(Wire.settingsSnapshot),
            "resolveEffective": payload(Wire.settingsDestinationValue),
            "previewPatch": payload(Wire.settingsPatchPreview),
            "applyWrite": payload(Wire.settingsApplyResult),
        ])
        let port = SettingsDestinationPort(container: catalog)
        try verify(scenario, [Wire.settingsScopeDescriptor]) { try port.listScopes(target: "mac") }
        try verify(scenario, Wire.settingsSnapshot) { try port.readSnapshot(scope: .personal, target: "mac") }
        try verify(scenario, Wire.settingsDestinationValue) { try port.resolveEffective(settingID: "sample", projectID: "p", target: "mac") }
        try verify(scenario, Wire.settingsPatchPreview) { try port.previewPatch(Wire.settingsWriteRequest) }
        try verify(scenario, Wire.settingsApplyResult) { try port.applyWrite(Wire.settingsWriteRequest) }
    }

    @Test(arguments: Scenario.allCases)
    func testGitHubSettingsSync(_ scenario: Scenario) throws {
        let catalog = try scenario.catalog(GitHubSettingsSyncPort.contract, replies: [
            "inspectStatus": payload(Wire.gitHubSyncStatus),
            "checkBranchProtection": payload(Wire.gitHubBranchProtectionStatus),
            "previewSyncPlan": payload(Wire.gitHubSyncPlan),
            "applySync": payload(Wire.gitHubSyncApplyResult),
        ])
        let port = GitHubSettingsSyncPort(container: catalog)
        try verify(scenario, Wire.gitHubSyncStatus) { try port.inspectStatus(repository: "example/project") }
        try verify(scenario, Wire.gitHubBranchProtectionStatus) { try port.checkBranchProtection(repository: "example/project") }
        try verify(scenario, Wire.gitHubSyncPlan) { try port.previewSyncPlan(target: Wire.gitHubSyncTarget, settingKeys: ["color"]) }
        try verify(scenario, Wire.gitHubSyncApplyResult) { try port.applySync(Wire.gitHubSyncApplyRequest) }
    }

    @Test(arguments: Scenario.allCases)
    func testWikiProvisioner(_ scenario: Scenario) throws {
        let catalog = try scenario.catalog(WikiProvisionerPort.contract, replies: [
            "inspectStatus": payload(Wire.wikiProvisionStatus),
            "planProvision": payload(Wire.wikiProvisionPlan),
            "provision": payload(Wire.wikiProvisionResult),
            "syncPages": payload(Wire.wikiSyncResult),
        ])
        let port = WikiProvisionerPort(container: catalog)
        try verify(scenario, Wire.wikiProvisionStatus) { try port.inspectStatus(repository: "example/project") }
        try verify(scenario, Wire.wikiProvisionPlan) { try port.planProvision(repository: "example/project", pages: [Wire.wikiPageSpec]) }
        try verify(scenario, Wire.wikiProvisionResult) { try port.provision(Wire.wikiProvisionRequest) }
        try verify(scenario, Wire.wikiSyncResult) { try port.syncPages(Wire.wikiSyncRequest) }
    }

    @Test(arguments: Scenario.allCases)
    func testCollaborationPolicy(_ scenario: Scenario) throws {
        let catalog = try scenario.catalog(CollaborationPolicyPort.contract, replies: [
            "getPolicy": payload(Wire.collaborationPolicy),
            "setPolicy": payload(Wire.collaborationPolicy),
            "listAllowlist": .object(["entries": payload([Wire.collaborationAllowlistEntry])]),
            "upsertAllowlistEntry": payload(Wire.collaborationAllowlistEntry),
            "removeAllowlistEntry": .object(["removed": .bool(true), "id": .string("sample")]),
            "evaluateAccess": payload(Wire.collaborationAccessVerdict),
        ])
        let port = CollaborationPolicyPort(container: catalog)
        let available = scenario == .supplied
        try verify(scenario, Wire.collaborationPolicy) { try port.getPolicy(projectID: "sample") }
        try verify(scenario, Wire.collaborationPolicy) { try port.setPolicy(projectID: "sample", policy: Wire.collaborationPolicy) }
        try verify(scenario, [Wire.collaborationAllowlistEntry]) { try port.listAllowlist(projectID: "sample") }
        try verify(scenario, Wire.collaborationAllowlistEntry) { try port.upsertAllowlistEntry(projectID: "sample", entry: Wire.collaborationAllowlistEntry) }
        try verify(scenario, true) { try port.removeAllowlistEntry(projectID: "sample", id: "sample") }
        #expect(port.evaluateAccess(Wire.collaborationAccessRequest).failClosed != available)
    }

    @Test(arguments: Scenario.allCases)
    func testHarnessInstallerPolicy(_ scenario: Scenario) throws {
        let catalog = try scenario.catalog(HarnessInstallerPolicyPort.contract, replies: [
            "getPolicy": payload(Wire.harnessInstallerPolicy),
            "setPolicy": payload(Wire.harnessInstallerPolicy),
            "listAllowedRules": .object(["rules": payload([Wire.harnessAllowedPackageRule])]),
            "evaluateInstall": payload(Wire.harnessInstallPlanEvaluation),
        ])
        let port = HarnessInstallerPolicyPort(container: catalog)
        let available = scenario == .supplied
        try verify(scenario, Wire.harnessInstallerPolicy) { try port.getPolicy() }
        try verify(scenario, Wire.harnessInstallerPolicy) { try port.setPolicy(Wire.harnessInstallerPolicy) }
        try verify(scenario, [Wire.harnessAllowedPackageRule]) { try port.listAllowedRules() }
        #expect(port.evaluateInstall(Wire.harnessInstallPlanRequest).failClosed != available)
    }

    @Test(arguments: Scenario.allCases)
    func testProjectRegistry(_ scenario: Scenario) throws {
        let catalog = try scenario.catalog(ProjectRegistryPort.contract, replies: [
            "getStorageConfig": payload(Wire.localStorageConfiguration),
            "setStorageConfig": payload(Wire.localStorageConfiguration),
            "scanLocalRepositories": .object(["repositories": payload([Wire.discoveredLocalRepo])]),
            "listProjects": .object(["projects": payload([Wire.workshopProjectRecord])]),
            "registerProject": payload(Wire.workshopProjectRecord),
            "removeProject": .object(["removed": .bool(true), "id": .string("sample")]),
            "deriveRoot": payload(Wire.derivedRootProposal),
        ])
        let port = ProjectRegistryPort(container: catalog)
        let available = scenario == .supplied
        try verify(scenario, Wire.localStorageConfiguration) { try port.getStorageConfig() }
        try verify(scenario, Wire.localStorageConfiguration) { try port.setStorageConfig(Wire.localStorageConfiguration) }
        try verify(scenario, [Wire.discoveredLocalRepo]) { try port.scanLocalRepositories(rootDirectory: "/example") }
        try verify(scenario, [Wire.workshopProjectRecord]) { try port.listProjects() }
        try verify(scenario, Wire.workshopProjectRecord) { try port.registerProject(Wire.workshopProjectRecord) }
        try verify(scenario, true) { try port.removeProject(id: "sample") }
        #expect(try port.deriveRoot(samplePaths: ["/example/sample"]).sampleCount == (available ? 3 : 1))
    }

    @Test(arguments: Scenario.allCases)
    func testThemeAppearance(_ scenario: Scenario) throws {
        let catalog = try scenario.catalog(ThemeAppearancePort.contract, replies: [
            "getAppearance": payload(Wire.themeAppearanceSettings),
            "setAppearance": payload(Wire.themeAppearanceSettings),
            "listThemePacks": .object(["packs": payload([Wire.themePackDescriptor])]),
            "previewTokens": payload(Wire.themeAppearancePreview),
        ])
        let port = ThemeAppearancePort(container: catalog)
        let available = scenario == .supplied
        #expect(port.getAppearance() == (available ? Wire.themeAppearanceSettings : .default))
        try verify(scenario, Wire.themeAppearanceSettings) { try port.setAppearance(Wire.themeAppearanceSettings) }
        #expect(port.listThemePacks().isEmpty != available)
        #expect(port.previewTokens(themeID: "sample").resolvedThemeID == (available ? "resolvedThemeID" : "unavailable"))
    }

    @Test(arguments: Scenario.allCases)
    func testWorkspaceWindowPolicy(_ scenario: Scenario) throws {
        let catalog = try scenario.catalog(WorkspaceWindowPolicyPort.contract, replies: [
            "getPolicy": payload(Wire.workspaceWindowPolicy),
            "setPolicy": payload(Wire.workspaceWindowPolicy),
            "listPresets": .object(["presets": payload([Wire.workspaceWindowPolicyPreset])]),
        ])
        let port = WorkspaceWindowPolicyPort(container: catalog)
        let available = scenario == .supplied
        #expect(port.getPolicy() == (available ? Wire.workspaceWindowPolicy : .default))
        try verify(scenario, Wire.workspaceWindowPolicy) { try port.setPolicy(Wire.workspaceWindowPolicy) }
        #expect(port.listPresets().isEmpty != available)
    }

    @Test(arguments: Scenario.allCases)
    func testAccountPool(_ scenario: Scenario) throws {
        let catalog = try scenario.catalog(AccountPoolPort.contract, replies: [
            "getPool": payload(Wire.projectAccountPool),
            "setPool": payload(Wire.projectAccountPool),
            "getContinuationPolicy": payload(Wire.accountContinuationPolicy),
            "setContinuationPolicy": payload(Wire.accountContinuationPolicy),
            "simulateFailover": payload(Wire.accountFailoverSimulationResult),
        ])
        let port = AccountPoolPort(container: catalog)
        let available = scenario == .supplied
        #expect(port.getPool(projectID: "sample").entries.isEmpty != available)
        try verify(scenario, Wire.projectAccountPool) { try port.setPool(Wire.projectAccountPool) }
        #expect(port.getContinuationPolicy(projectID: "sample") == (available ? Wire.accountContinuationPolicy : .default))
        try verify(scenario, Wire.accountContinuationPolicy) { try port.setContinuationPolicy(projectID: "sample", policy: Wire.accountContinuationPolicy) }
        #expect(port.simulateFailover(Wire.accountFailoverSimulationRequest).exhausted != available)
    }

    @Test(arguments: Scenario.allCases)
    func testSettingsSchema(_ scenario: Scenario) throws {
        let catalog = try scenario.catalog(SettingsSchemaPort.contract, replies: [
            "listSchemas": .object(["schemas": payload([Wire.settingsSchemaDocument])]),
            "describeField": payload(Wire.settingsSchemaField),
            "validateValue": payload(Wire.settingsValidationResult),
        ])
        let port = SettingsSchemaPort(container: catalog)
        let available = scenario == .supplied
        #expect(port.listSchemas(section: .accounts).isEmpty != available)
        #expect(port.describeField(id: "sample") == (available ? Wire.settingsSchemaField : nil))
        #expect(port.validateValue(fieldID: "sample", value: .bool(true)).valid == available)
    }
}
