import Foundation
import SPIKernel
import Testing
import os

/// Replies as a host transport returns them. The saved roadmap answers each load.
private struct RoadmapReplies: SpiTransport {
    let edit: SpiWireResponse
    var load: SpiJsonValue?

    func invoke(
        descriptor: SpiProviderDescriptor, op: String, params: [String: SpiJsonValue]
    ) throws -> SpiWireResponse {
        guard op == "load_workspace" else { return edit }
        guard let load else { throw SpiProviderError(code: "UNAVAILABLE", message: "Offline") }
        return SpiWireResponse(id: "load", ok: true, provider: "example", result: load)
    }
}

/// A demo roadmap that counts its edits.
private struct DemoRoadmap: NorthstarRoadmapFallback {
    let edits = OSAllocatedUnfairLock(initialState: 0)
    private let empty = EmptyNorthstarRoadmapFallback()

    private func edited() -> NorthstarWorkspaceSnapshot {
        edits.withLock { $0 += 1 }
        return Wire.northstarWorkspaceSnapshot
    }

    func loadWorkspace(repoPath: String?) -> NorthstarWorkspaceSnapshot { Wire.northstarWorkspaceSnapshot }
    func upsertStep(repoPath: String?, command: StepUpsertCommand) -> NorthstarWorkspaceSnapshot { edited() }
    func steerIdea(repoPath: String?, ideaID: String, action: NorthstarIdeaAction) -> NorthstarWorkspaceSnapshot { edited() }
    func verifyAndShip(repoPath: String?, command: VerifyShipCommand) -> NorthstarWorkspaceSnapshot { edited() }
    func harvestReality(repoPath: String?) -> RealityDossierSummary { empty.harvestReality(repoPath: repoPath) }
    func generateSwarmBrief(repoPath: String?, focusTopic: String, horizon: NorthstarStepHorizon) -> SwarmPlanBrief {
        empty.generateSwarmBrief(repoPath: repoPath, focusTopic: focusTopic, horizon: horizon)
    }
    func validateAndSync(repoPath: String?, dryRun: Bool) -> NorthstarSyncReceipt {
        empty.validateAndSync(repoPath: repoPath, dryRun: dryRun)
    }
    func portfolioRollup(projectPaths: [String]) -> [PortfolioProjectScorecard] {
        empty.portfolioRollup(projectPaths: projectPaths)
    }
}

@Suite("Northstar change sets")
struct NorthstarChangeSetTests {
    private let path = "/example/project"

    private func port(_ edit: SpiWireResponse, load: SpiJsonValue?) -> NorthstarRoadmapPort {
        let descriptor = SpiProviderDescriptor(
            contract: NorthstarRoadmapPort.contract, contractVersion: "1.1.0", id: "example", transport: "exec")
        return NorthstarRoadmapPort(
            container: SpiContainer(providers: [descriptor], transport: RoadmapReplies(edit: edit, load: load)))
    }

    private func parse(_ text: String) throws -> SpiJsonValue {
        try JSONDecoder().decode(SpiJsonValue.self, from: Data(text.utf8))
    }

    private func outcomes(_ port: NorthstarRoadmapPort) -> [NorthstarEditOutcome] {
        [
            port.editStep(repoPath: path, command: Wire.stepUpsertCommand),
            port.editIdea(repoPath: path, ideaID: "idea", action: .promote),
            port.editVerification(repoPath: path, command: Wire.verifyShipCommand)
        ]
    }

    private func snapshots(_ port: NorthstarRoadmapPort) -> [NorthstarWorkspaceSnapshot] {
        [
            port.upsertStep(repoPath: path, command: Wire.stepUpsertCommand),
            port.steerIdea(repoPath: path, ideaID: "idea", action: .promote),
            port.verifyAndShip(repoPath: path, command: Wire.verifyShipCommand)
        ]
    }

    @Test func decodesOnlyTheFieldsThatChanged() throws {
        let changes = try parse("""
            {"baseRevision":3,"addedSteps":[],
             "changedSteps":[{"id":"rm-1","status":"shipped","assignedWorktree":null,"issueNumber":7}]}
            """).decode(NorthstarChangeSet.self)
        let step = try #require(changes.changedSteps.first)
        #expect(changes.baseRevision == 3)
        #expect(step.id == "rm-1")
        #expect(step.status == .shipped)
        #expect(step.title == nil)
        #expect(step.assignedWorktree == .cleared)
        #expect(step.issueNumber == .set(7))
        #expect(step.correlatedThreadID == .unchanged)
        #expect(try SpiJsonValue.fromEncodable(changes).decode(NorthstarChangeSet.self) == changes)
        #expect(!String(decoding: try JSONEncoder().encode(changes), as: UTF8.self).contains("correlatedThreadID"))
    }

    /// The host saved the change set. The port reloads, so the workspace never turns empty.
    @Test func aChangeSetReloadsTheSavedWorkspace() throws {
        let changes = NorthstarChangeSet(
            baseRevision: 3, addedSteps: [Wire.roadmapStepRecord],
            changedSteps: [NorthstarStepChange(id: "rm-1", title: "New", assignedWorktree: .cleared)])
        let reply = SpiWireResponse(id: "edit", ok: true, provider: "example", result: try payload(changes))
        let edited = port(reply, load: try payload(Wire.northstarWorkspaceSnapshot))
        for outcome in outcomes(edited) {
            guard case .saved(let snapshot, let applied) = outcome else { Issue.record("\(outcome)"); continue }
            #expect(snapshot.initialized)
            #expect(snapshot.steps.map(\.id) == [Wire.roadmapStepRecord.id])
            #expect(applied == changes)
        }
        #expect(snapshots(edited).allSatisfy { $0.initialized })
    }

    @Test func aWholeWorkspaceReplyStillWorks() throws {
        let workspace = Wire.northstarWorkspaceSnapshot
        let reply = SpiWireResponse(id: "edit", ok: true, provider: "example", result: try payload(workspace))
        for outcome in outcomes(port(reply, load: nil)) {
            guard case .saved(let snapshot, nil) = outcome else { Issue.record("\(outcome)"); continue }
            #expect(snapshot.steps == workspace.steps)
        }
    }

    @Test(arguments: [
        "DENIED", "DAG_CYCLE", "NOT_FOUND", "INVALID_PARAMS", "ROADMAP_TOO_LARGE", "STALE_REVISION", "ANYTHING_NEW",
    ])
    func aRefusalKeepsItsCodeAndTheWorkspace(_ code: String) throws {
        let error = SpiProviderError(code: code, message: "Refused.")
        let refused = port(
            SpiWireResponse(id: "edit", ok: false, provider: "example", error: error),
            load: try payload(Wire.northstarWorkspaceSnapshot))
        #expect(outcomes(refused) == Array(repeating: .refused(error), count: 3))
        #expect(snapshots(refused).allSatisfy { $0.initialized })
    }

    @Test func aThrownProviderErrorKeepsItsCode() throws {
        let descriptor = SpiProviderDescriptor(
            contract: NorthstarRoadmapPort.contract, contractVersion: "1.1.0", id: "example", transport: "static")
        let error = SpiProviderError(code: "DENIED", message: "Pinned.")
        let transport = StaticDemoSpiTransport(defaultHandlers: ["upsert_step": { _, _ in throw error }])
        let refused = NorthstarRoadmapPort(container: SpiContainer(providers: [descriptor], transport: transport))
        guard case .refused(let received) = refused.editStep(repoPath: path, command: Wire.stepUpsertCommand) else {
            Issue.record("Expected a refusal")
            return
        }
        #expect(received.code == "DENIED")
    }

    @Test func unreadableOrAbsentRepliesAreUnavailable() throws {
        let malformed = port(SpiWireResponse(id: "edit", ok: true, result: .string("no")), load: nil)
        #expect(outcomes(malformed) == Array(repeating: .unavailable, count: 3))
        #expect(outcomes(NorthstarRoadmapPort(container: SpiContainer())) == Array(repeating: .unavailable, count: 3))
        // The change was accepted, but nothing confirms the saved workspace.
        let changes = NorthstarChangeSet(baseRevision: 1, addedSteps: [], changedSteps: [])
        let unconfirmed = port(SpiWireResponse(id: "edit", ok: true, result: try payload(changes)), load: nil)
        #expect(outcomes(unconfirmed) == Array(repeating: .unavailable, count: 3))
    }

    /// The demo has no provider. Its own roadmap accepts the edit once.
    @Test func onlyARoadmapWithoutAProviderUsesTheFallback() throws {
        let demo = DemoRoadmap()
        let command = Wire.stepUpsertCommand
        let alone = NorthstarRoadmapPort(container: SpiContainer(), fallback: demo)
        guard case .saved(let snapshot, nil) = alone.editStep(repoPath: path, command: command) else {
            Issue.record("Expected the demo roadmap")
            return
        }
        #expect(snapshot.initialized)
        #expect(demo.edits.withLock { $0 } == 1)

        let descriptor = SpiProviderDescriptor(
            contract: NorthstarRoadmapPort.contract, contractVersion: "1.1.0", id: "example", transport: "exec")
        let broken = RoadmapReplies(edit: SpiWireResponse(id: "edit", ok: true, result: .null), load: nil)
        let bound = NorthstarRoadmapPort(
            container: SpiContainer(providers: [descriptor], transport: broken), fallback: demo)
        #expect(bound.editStep(repoPath: path, command: command) == .unavailable)
        _ = bound.upsertStep(repoPath: path, command: command)
        #expect(demo.edits.withLock { $0 } == 1)
    }
}
