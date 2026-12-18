import Foundation
import SPIKernel
import Testing

@Suite("Operation results")
struct OperationTests {
    @Test(arguments: Scenario.allCases)
    func collectionProviders(_ scenario: Scenario) throws {
        let context = try ContextProviderPort(container: scenario.catalog(ContextProviderPort.contract, replies: [
            "collect": .object(["items": payload([Wire.contextSnippet, Wire.contextSnippet])])
        ]))
        let slot = try ShellSlotPort(container: scenario.catalog(ShellSlotPort.contract, replies: [
            "list_contributions": .object(["contributions": payload([Wire.shellSlotContribution])])
        ]))
        let inspector = try DebugInspectorPort(container: scenario.catalog(DebugInspectorPort.contract, replies: [
            "list_extensions": .object(["extensions": payload([Wire.debugExtensionDescriptor])])
        ]))
        let supplied = scenario == .supplied
        let results = context.collect(repoRoot: "project", harness: "sample")
        #expect(results.items.count == (supplied ? 2 : 0))
        #expect(slot.collect(slotID: "slotID").contributions.count == (supplied ? 1 : 0))
        #expect(inspector.collect(surface: "surface").extensions.count == (supplied ? 1 : 0))
        #expect(slot.collect(slotID: "missing").contributions.isEmpty)
        #expect(inspector.collect(surface: "missing").extensions.isEmpty)
        #expect(results.failedProviders == (supplied || scenario == .offline ? [] : ["example"]))
    }

    @Test(arguments: Scenario.allCases)
    func sourceControl(_ scenario: Scenario) throws {
        let scm = try SCMProviderPort(container: scenario.catalog(SCMProviderPort.contract, replies: [
            "accounts": .object(["accounts": payload([Wire.scmAccountSummary])]),
            "listRepositories": .object(["repositories": payload([Wire.scmRepositoryDescriptor])]),
            "inspectRepository": payload(Wire.scmRepositoryDescriptor), "cloneRepository": payload(Wire.scmCloneResult)
        ]))
        #expect(scm.accounts().isEmpty != (scenario == .supplied))
        #expect(scm.listRepositories().repositories.isEmpty != (scenario == .supplied))
        switch scenario {
        case .malformed:
            #expect(throws: DecodingError.self) { try scm.inspectRepository(path: "sample") }
            #expect(throws: DecodingError.self) { try scm.cloneRepository(Wire.scmCloneRequest) }
        case .denied:
            #expect(throws: SpiProviderError.self) { try scm.inspectRepository(path: "sample") }
            #expect(throws: SpiProviderError.self) { try scm.cloneRepository(Wire.scmCloneRequest) }
        case .offline, .supplied:
            #expect(try scm.inspectRepository(path: "sample") == (scenario == .offline ? nil : Wire.scmRepositoryDescriptor))
            #expect(try scm.cloneRepository(Wire.scmCloneRequest).ok == (scenario == .supplied))
        }
    }

    @Test(arguments: Scenario.allCases)
    func profiles(_ scenario: Scenario) throws {
        let port = try VoiceProfilePort(container: scenario.catalog(VoiceProfilePort.contract, replies: [
            "get-profile": payload(Wire.voiceProfileSpec), "render-directives": payload(Wire.voiceDirectivesResult),
            "transform-text": payload(Wire.voiceTransformResult), "audit-text": payload(Wire.voiceAuditResult)
        ]))
        let supplied = scenario == .supplied
        #expect(port.listProfiles().first?.id == (supplied ? "example" : nil))
        #expect(port.getProfile().id == (supplied ? Wire.voiceProfileSpec.id : "unavailable"))
        #expect(port.renderDirectives(task: "summarize", providerID: "example").usedFallback != supplied)
        #expect(port.transformText("sample")?.providerId == (supplied ? "example" : nil))
        #expect(port.auditText("sample")?.providerId == (supplied ? "example" : nil))
        #expect(port.transformText("sample", providerID: "missing") == nil)
    }

    @Test(arguments: Scenario.allCases)
    func discovery(_ scenario: Scenario) throws {
        let port = try HarnessDiscoveryPort(container: scenario.catalog(HarnessDiscoveryPort.contract, replies: [
            "detect": payload(Wire.harnessDiscoveryResult), "resolve-homes": payload(Wire.harnessHomesResult),
            "list-models": .array([])
        ]))
        if scenario == .denied {
            #expect(throws: SpiProviderError.self) { try port.detect() }
            #expect(throws: SpiProviderError.self) { try port.resolveHomes() }
            #expect(throws: SpiProviderError.self) { try port.listModels() }
            return
        }
        #expect(try port.detect(repoRoot: "example").usedFallback != (scenario == .supplied))
        #expect(try port.resolveHomes().usedFallback != (scenario == .supplied))
        #expect(try port.listModels()?.ok == (scenario == .offline ? nil : true))
    }

    @Test(arguments: Scenario.allCases)
    func messaging(_ scenario: Scenario) throws {
        let messaging = try AgentMessagingPort(container: scenario.catalog(AgentMessagingPort.contract, replies: [
            "status": payload(Wire.agentMessagingStatus), "rooms": .object(["rooms": payload([Wire.agentMessagingRoom])]),
            "send": payload(Wire.agentMessagingSendReceipt)
        ]))
        if scenario == .denied {
            #expect(throws: SpiProviderError.self) { try messaging.status() }
            #expect(throws: SpiProviderError.self) { try messaging.rooms() }
        } else {
            #expect(try messaging.status().connected == (scenario == .supplied))
            #expect(try messaging.rooms(limit: 1).count == (scenario == .supplied ? 1 : 0))
        }
        if scenario == .supplied {
            #expect(try messaging.send(Wire.agentMessagingSendRequest).delivered)
        } else {
            #expect(throws: SpiProviderError.self) { try messaging.send(Wire.agentMessagingSendRequest) }
        }
    }

    @Test(arguments: Scenario.allCases)
    func rules(_ scenario: Scenario) throws {
        let rules = try RulebookEnginePort(container: scenario.catalog(RulebookEnginePort.contract, replies: [
            "status": payload(Wire.rulebookStatusResult), "effective-rules": payload(Wire.effectiveRulesResult),
            "sync": payload(Wire.rulebookSyncResult), "explain": payload(Wire.rulebookExplainResult)
        ]))
        if scenario == .denied {
            #expect(throws: SpiProviderError.self) { try rules.status() }
            #expect(throws: SpiProviderError.self) { try rules.effectiveRules() }
            #expect(throws: SpiProviderError.self) { try rules.sync() }
            #expect(throws: SpiProviderError.self) { try rules.explain(ruleId: "sample") }
            return
        }
        let supplied = scenario == .supplied
        #expect(try rules.status(repoRoot: "sample").usedFallback != supplied)
        #expect(try rules.effectiveRules(repoRoot: "sample", harness: "demo").usedFallback != supplied)
        #expect(try rules.sync(repoRoot: "sample", checkOnly: true)?.synced == (supplied ? true : nil))
        #expect(try rules.explain(ruleId: "sample", repoRoot: "sample", harness: "demo")?.providerId == (supplied ? "example" : nil))
    }

    @Test(arguments: Scenario.allCases)
    func secretPort(_ scenario: Scenario) throws {
        let port = try SecretProviderPort(container: scenario.catalog(SecretProviderPort.contract, replies: [
            "list-names": payload(Wire.secretNamesResult), "resolve-env": payload(Wire.secretResolveResult),
            "health": payload(Wire.secretProviderHealth), "provision": payload(Wire.secretProvisionResult)
        ]))
        if scenario == .supplied {
            #expect(try port.listNames(namespace: "test", environment: "demo", prefix: "a").names == Wire.secretNamesResult.names)
            let response = try port.resolveEnv(names: ["sample"], namespace: "test", environment: "demo", repoRoot: "sample")
            #expect(response.values == Wire.secretResolveResult.values)
            #expect(try port.health(namespace: "test").ok)
            #expect(try port.provision(names: ["sample"], target: "sample", namespace: "test", environment: "demo", dryRun: true).dryRun)
        } else {
            #expect(throws: SpiProviderError.self) { try port.listNames() }
            #expect(throws: SpiProviderError.self) { try port.resolveEnv(names: ["sample"]) }
            #expect(throws: SpiProviderError.self) { try port.provision(names: ["sample"], target: "sample", dryRun: true) }
        }
    }

    @Test(arguments: Scenario.allCases)
    func policyAndSanitizer(_ scenario: Scenario) throws {
        let both: SpiJsonValue = .object(["decision": .string("ask"), "reason": .string("review")])
        let policy = PolicyGuardPort(container: scenario.catalog(PolicyGuardPort.contract, replies: [
            "evaluate-command": both, "evaluate-network": .object(["decision": .string("deny")]),
            "evaluate-file-write": .object(["decision": .string("allow")])
        ]))
        let supplied = scenario == .supplied
        #expect(policy.evaluateCommand(command: "example", cwd: "demo", harness: "test", env: [:]).decision == (supplied ? .ask : .deny))
        #expect(policy.evaluateNetwork(url: "https://example.invalid", method: "GET", harness: "test").decision == .deny)
        #expect(policy.evaluateFileWrite(path: "sample", harness: "test").isAllowed == supplied)
        let dlp = try DLPSanitizerPort(container: scenario.catalog(DLPSanitizerPort.contract, replies: [
            "scan-payload": both, "redact-payload": payload(Wire.dlpRedactionResult)
        ]))
        #expect(dlp.scanPayload(text: "sample", channel: "sample").decision == (supplied ? .ask : .deny))
        if supplied {
            #expect(try dlp.redactPayload(text: "sample", channel: "sample").text == Wire.dlpRedactionResult.text)
        } else {
            #expect(throws: SpiProviderError.self) { try dlp.redactPayload(text: "sample") }
        }
    }

    @Test(arguments: Scenario.allCases)
    func worktree(_ scenario: Scenario) throws {
        let result = try payload(Wire.worktreeLifecycleOutcome)
        let port = WorktreeLifecyclePort(container: scenario.catalog(WorktreeLifecyclePort.contract, replies: [
            "scan": result, "preview": result, "adopt": result, "create": result, "remove": result
        ]))
        if scenario == .supplied {
            #expect(try port.scan().usedFallback == false)
            #expect(try port.preview(source: "demo", name: "sample").ok)
            #expect(try port.adopt(source: "demo", name: "sample").ok)
            #expect(try port.create(name: "sample").ok)
            #expect(try port.remove(source: "demo", name: "sample").ok)
        } else {
            #expect(throws: SpiProviderError.self) { try port.preview(source: "demo") }
            #expect(throws: SpiProviderError.self) { try port.adopt(source: "demo") }
            #expect(throws: SpiProviderError.self) { try port.create(name: "demo") }
            #expect(throws: SpiProviderError.self) { try port.remove(source: "demo") }
        }
    }
}
