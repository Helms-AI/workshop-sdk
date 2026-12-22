import Foundation
import SPIKernel
import Testing

private let scope = SandboxScope(
    projectID: "field-notes", worktreePath: "/example/field-notes", owner: "operator", sessionID: "session-1", revision: "r1"
)

private func machine(
    _ id: String = "run-1", generation: Int = 1, state: SandboxState = .ready, scope: SandboxScope = scope,
    confinement: SandboxConfinement = .virtualMachine, providerID: String = "test.sandbox", expiresAt: Int64? = 3_601_000, url: String = "http://127.0.0.1:4100/"
) -> SandboxMachine {
    SandboxMachine(
        id: id, generation: generation, providerID: providerID, name: "Field Notes", scope: scope, branch: "main",
        confinement: confinement, outboundNetwork: .allowed, state: state,
        workloads: [SandboxWorkload(
            id: "web", name: "Web", state: state, endpoints: [SandboxEndpoint(id: "app", title: "App", address: url)],
            interfaces: [.terminal, .logs]
        )],
        startedAtMilliseconds: 1_000, expiresAtMilliseconds: expiresAt
    )
}

private let context = SandboxRequestContext(requestID: "request-1", scope: scope)

/// Fails with an error that is not part of the contract.
private struct BrokenTransport: SpiTransport {
    func invoke(descriptor: SpiProviderDescriptor, op: String, params: [String: SpiJsonValue]) throws -> SpiWireResponse {
        throw CocoaError(.fileNoSuchFile)
    }
}

private func descriptor(
    _ contract: String, id: String = "test.sandbox", features: [String], priority: Int = 100
) -> SpiProviderDescriptor {
    SpiProviderDescriptor(
        contract: contract, contractVersion: "1.0.0", id: id, priority: priority, features: features, transport: "static"
    )
}

private func runtimePort(
    features: [String] = SandboxRuntimePort.Operation.allCases.map(\.rawValue),
    handlers: [String: @Sendable (SpiProviderDescriptor, [String: SpiJsonValue]) throws -> SpiJsonValue]
) -> SandboxRuntimePort {
    SandboxRuntimePort(
        container: SpiContainer(transport: StaticDemoSpiTransport(handlers: ["test.sandbox": handlers])),
        injectedProviders: [descriptor(SandboxRuntimePort.contract, features: features)]
    )
}

private func code(_ body: () throws -> Void) -> String? {
    do { try body(); return nil } catch let error as SpiProviderError { return error.code } catch { return "\(error)" }
}

@Suite("Sandbox runtime port (@helms-ai/sandbox-runtime@1)")
struct SandboxRuntimePortTests {
    private let request = SandboxCreateRequest(
        context: context, source: .project(profile: nil), confinement: .virtualMachine, reviewID: "review-1", lifetimeSeconds: 3_600,
        origin: .person
    )

    @Test func everyOperationFailsWhenNothingIsBound() {
        let port = SandboxRuntimePort(container: SpiContainer(), injectedProviders: [])
        #expect(code { _ = try port.readiness(context) } == "UNBOUND")
        #expect(code { _ = try port.review(.project(profile: nil), .virtualMachine, context) } == "UNBOUND")
        #expect(code { _ = try port.create(request) } == "UNBOUND")
        #expect(code { _ = try port.extend(machine(), until: 9_000_000, context) } == "UNBOUND")
        #expect(code { _ = try port.end(machine(), context) } == "UNBOUND")
        #expect(code { _ = try port.sweep(providerID: "test.sandbox", .preview, context) } == "UNBOUND")
        #expect(port.list(context).isEmpty)
    }

    @Test func createSendsTheRequestAndTheApprovedReview() throws {
        let port = runtimePort(handlers: ["create": { _, params in
            let sent = try SpiJsonValue.object(params).decode(SandboxCreateRequest.self)
            #expect(sent.context == context)
            #expect(sent.reviewID == "review-1")
            return try .fromEncodable(machine(state: .starting))
        }])
        #expect(try port.create(request).state == .starting)
    }

    @Test func aStaleApprovalHasItsOwnCode() {
        let port = runtimePort(handlers: ["create": { _, _ in
            throw SpiProviderError(code: SandboxErrorCode.reviewChanged, message: "The project changed after you approved it.")
        }])
        #expect(code { _ = try port.create(request) } == SandboxErrorCode.reviewChanged)
    }

    @Test(arguments: [0, -1, SandboxCreateRequest.maximumLifetimeSeconds + 1])
    func invalidLifetimesNeverReachTheProvider(seconds: Int) {
        let port = runtimePort(handlers: ["create": { _, _ in Issue.record("Provider was called"); return .null }])
        let invalid = SandboxCreateRequest(
            context: context, source: .project(profile: nil), confinement: .virtualMachine, lifetimeSeconds: seconds, origin: .person
        )
        #expect(code { _ = try port.create(invalid) } == "INVALID_PARAMS")
    }

    @Test func everyRequestNeedsAnIdentity() {
        let port = runtimePort(handlers: [:])
        let blank = SandboxRequestContext(requestID: " ", scope: scope)
        let unnamed = SandboxCreateRequest(
            context: blank, source: .template(id: "blank"), confinement: .virtualMachine, lifetimeSeconds: 60, origin: .assistant
        )
        #expect(code { _ = try port.create(unnamed) } == "INVALID_PARAMS")
        #expect(code { _ = try port.end(machine(), blank) } == "INVALID_PARAMS")
    }

    @Test func aMachineFromAnotherScopeOrProviderIsRefused() {
        let elsewhere = SandboxScope(projectID: "other", worktreePath: nil, owner: "operator", sessionID: "session-1", revision: "r1")
        for wrong in [machine(scope: elsewhere), machine(providerID: "someone.else"), machine("")] {
            let port = runtimePort(handlers: ["create": { _, _ in try .fromEncodable(wrong) }])
            #expect(code { _ = try port.create(request) } == "INVALID_RESPONSE")
        }
    }

    /// Hiding a machine because of its link would leave it running with no way to end it.
    @Test(arguments: [
        "http://192.168.1.4:80/", "https://example.com/", "file:///etc/hosts", "http://127.0.0.1.example.com/",
        "http://user:pass@127.0.0.1:80/", "javascript:alert(1)", "",
    ])
    func aLinkThatLeavesThisMacCannotOpenButItsMachineStays(address: String) throws {
        let port = runtimePort(handlers: ["list": { _, _ in try .fromEncodable(["machines": [machine(url: address)]]) }])
        let listed = try #require(port.list(context).first?.machines.first)
        let endpoint = try #require(listed.workloads.first?.endpoints.first)
        #expect(endpoint.address == address)
        #expect(endpoint.localURL == nil)
    }

    @Test(arguments: ["http://127.0.0.1:4100/", "https://localhost:4443/a?b=c", "http://[::1]:9000/", "http://app.localhost:80/"])
    func loopbackLinksOpen(address: String) {
        #expect(SandboxEndpoint(id: "app", title: "App", address: address).localURL?.absoluteString == address)
    }

    // MARK: Isolation

    /// A weaker boundary than the one asked for is a failed start, never a quiet substitute.
    @Test(arguments: [SandboxConfinement.virtualMachine, .container, .none, .unknown])
    func aStartNeverSettlesForAnotherConfinement(given: SandboxConfinement) {
        let port = runtimePort(handlers: ["create": { _, params in
            #expect(params["confinement"] == .string("virtualMachinePerWorkload"))
            return try .fromEncodable(machine(confinement: given))
        }])
        let strict = SandboxCreateRequest(
            context: context, source: .template(id: "blank"), confinement: .virtualMachinePerWorkload, lifetimeSeconds: 60, origin: .person
        )
        #expect(code { _ = try port.create(strict) } == "INVALID_RESPONSE")
    }

    /// Otherwise a person approves one boundary and the project runs behind another.
    @Test func aReviewForAnotherConfinementIsRefused() {
        let port = runtimePort(handlers: ["review": { _, _ in
            try .fromEncodable(SandboxReview(reviewID: "review-1", isApproved: true, confinement: .container, permissions: []))
        }])
        #expect(code { _ = try port.review(.project(profile: nil), .virtualMachine, context) } == "INVALID_RESPONSE")
    }

    @Test func anUnknownConfinementIsNeverRequested() {
        let refuse: StaticDemoSpiTransport.Handler = { _, _ in Issue.record("Provider was called"); return .null }
        let port = runtimePort(handlers: ["create": refuse, "review": refuse])
        let vague = SandboxCreateRequest(
            context: context, source: .template(id: "blank"), confinement: .unknown, lifetimeSeconds: 60, origin: .person
        )
        #expect(code { _ = try port.create(vague) } == "INVALID_PARAMS")
        #expect(code { _ = try port.review(.template(id: "blank"), .unknown, context) } == "INVALID_PARAMS")
    }

    @Test func readinessSaysWhyAConfinementIsUnavailable() throws {
        let old = SandboxIssue(code: SandboxErrorCode.confinementUnavailable, message: "Needs macOS 26 or later.")
        let answer = SandboxReadiness(
            version: "1.0.0", confinements: [SandboxConfinementOption(.virtualMachine), SandboxConfinementOption(.virtualMachinePerWorkload, issue: old)]
        )
        let readiness = try runtimePort(handlers: ["readiness": { _, _ in try .fromEncodable(answer) }]).readiness(context)
        #expect(readiness.isReady)
        #expect(readiness.issue(for: .virtualMachine) == nil)
        #expect(readiness.issue(for: .virtualMachinePerWorkload) == old)
        // A provider that does not mention one does not offer it.
        #expect(readiness.issue(for: .container)?.code == SandboxErrorCode.confinementUnavailable)
    }

    @Test func duplicateMachinesAreReportedAsAProviderProblem() {
        let port = runtimePort(handlers: ["list": { _, _ in try .fromEncodable(["machines": [machine(), machine()]]) }])
        let listing = port.list(context).first
        #expect(listing?.machines.isEmpty == true)
        #expect(listing?.issue?.code == "INVALID_RESPONSE")
    }

    @Test func endNamesTheExactGenerationAndRequester() throws {
        let port = runtimePort(handlers: ["end": { _, params in
            #expect(params["id"] == .string("run-1"))
            #expect(params["generation"] == .int(4))
            #expect(try params["context"]?.decode(SandboxRequestContext.self) == context)
            return try .fromEncodable(machine(generation: 4, state: .cleanupPending))
        }])
        #expect(try port.end(machine(generation: 4), context).state == .cleanupPending)
    }

    /// An absolute time makes a repeated request harmless. "Add an hour" twice would add two.
    @Test func extendSendsAnAbsoluteTime() throws {
        let port = runtimePort(handlers: ["extend": { _, params in
            #expect(params["expiresAtMilliseconds"] == .int(9_000_000))
            return try .fromEncodable(machine(expiresAt: 9_000_000))
        }])
        #expect(try port.extend(machine(), until: 9_000_000, context).expiresAtMilliseconds == 9_000_000)
        #expect(try port.extend(machine(expiresAt: 9_000_000), until: 9_000_000, context).expiresAtMilliseconds == 9_000_000)
    }

    @Test func extendNeverShortensAndRefusesAnotherGeneration() {
        let port = runtimePort(handlers: ["extend": { _, _ in try .fromEncodable(machine(generation: 2)) }])
        #expect(code { _ = try port.extend(machine(), until: 3_600_999, context) } == "INVALID_PARAMS")
        #expect(code { _ = try port.extend(machine(expiresAt: nil), until: 1_000, context) } == "INVALID_PARAMS")
        #expect(code { _ = try port.extend(machine(), until: 9_000_000, context) } == "INVALID_RESPONSE")
    }

    @Test func sweepReportsWhatItWouldRemoveBeforeRemovingIt() throws {
        let port = runtimePort(handlers: ["sweep": { _, params in
            let mode = try params["mode"]?.decode(SandboxSweepMode.self)
            return try .fromEncodable(SandboxSweepResult(
                items: [SandboxSweepItem(id: "run-0", detail: "Container left by a crash", isRemoved: mode == .apply)]
            ))
        }])
        #expect(try port.sweep(providerID: "test.sandbox", .preview, context).items.map(\.isRemoved) == [false])
        #expect(try port.sweep(providerID: "test.sandbox", .apply, context).items.map(\.isRemoved) == [true])
    }

    @Test func readinessNamesWhatToFix() throws {
        let port = runtimePort(handlers: ["readiness": { _, params in
            #expect(try params["context"]?.decode(SandboxRequestContext.self) == context)
            return try .fromEncodable(SandboxReadiness(
                version: "1.0.0", confinements: [SandboxConfinementOption(.virtualMachine)],
                issues: [SandboxIssue(code: "ENGINE_STOPPED", message: "Start Docker Desktop.")]
            ))
        }])
        let readiness = try port.readiness(context)
        #expect(!readiness.isReady)
        #expect(readiness.issues.map(\.code) == ["ENGINE_STOPPED"])
        #expect(SandboxReadiness(version: nil, confinements: []).isReady)
    }

    @Test(arguments: [SandboxSource.project(profile: "web"), .project(profile: nil), .template(id: "blank")])
    func reviewDescribesExactlyTheRequestedSource(source: SandboxSource) throws {
        let port = runtimePort(handlers: ["review": { _, params in
            let sent = try params["source"]?.decode(SandboxSource.self)
            #expect(sent == source)
            #expect(params["confinement"] == .string("virtualMachinePerWorkload"))
            return .object([
                "reviewID": .string("review-1"), "isApproved": .bool(false), "confinement": .string("virtualMachinePerWorkload"),
                "permissions": .array([
                    .object(["id": .string("net"), "kind": .string("outboundNetwork"), "detail": .string("Connect to the internet")]),
                    .object(["id": .string("new"), "kind": .string("teleport"), "detail": .string("Something newer")]),
                ]),
            ])
        }])
        let review = try port.review(source, .virtualMachinePerWorkload, context)
        #expect(review == SandboxReview(
            reviewID: "review-1", isApproved: false, confinement: .virtualMachinePerWorkload, permissions: review.permissions
        ))
        // A permission this version does not know still appears, so nobody approves it unseen.
        #expect(review.permissions.map(\.kind) == [.outboundNetwork, .unknown])
        #expect(review.permissions == [
            SandboxPermission(id: "net", kind: .outboundNetwork, detail: "Connect to the internet"),
            SandboxPermission(id: "new", kind: .unknown, detail: "Something newer"),
        ])
    }

    @Test(arguments: [
        #"{"machines":"none"}"#, #"{}"#, #"[]"#, #"{"machines":[{"id":"run-1"}]}"#,
    ])
    func aMalformedAnswerIsAProviderProblem(json: String) throws {
        let answer = try JSONDecoder().decode(SpiJsonValue.self, from: Data(json.utf8))
        let port = runtimePort(handlers: ["list": { _, _ in answer }, "end": { _, _ in answer }])
        #expect(port.list(context).first?.issue?.code == "INVALID_RESPONSE")
        #expect(code { _ = try port.end(machine(), context) } == "INVALID_RESPONSE")
    }

    @Test func anUnexpectedFailureStillExplainsItself() {
        let port = SandboxRuntimePort(
            container: SpiContainer(transport: BrokenTransport()),
            injectedProviders: [descriptor(SandboxRuntimePort.contract, features: ["list"])]
        )
        #expect(port.installedProviders.map(\.id) == ["test.sandbox"])
        #expect(port.list(context).first?.issue?.code == "PROVIDER_ERROR")
    }

    // MARK: Several providers

    private func twoProviders(
        pins: [String: String] = [:], owner: [String: StaticDemoSpiTransport.Handler]
    ) -> SandboxRuntimePort {
        let wrong: StaticDemoSpiTransport.Handler = { _, _ in Issue.record("Wrong provider was called"); return .null }
        return SandboxRuntimePort(
            container: SpiContainer(pins: pins, transport: StaticDemoSpiTransport(handlers: [
                "new": ["end": wrong, "extend": wrong, "list": { _, _ in try .fromEncodable(["machines": [machine("run-2", providerID: "new")]]) }],
                "old": owner,
            ])),
            injectedProviders: [
                descriptor(SandboxRuntimePort.contract, id: "new", features: ["list", "end", "extend"], priority: 100),
                descriptor(SandboxRuntimePort.contract, id: "old", features: ["list", "end"], priority: 1),
            ]
        )
    }

    /// Choosing another provider for new sandboxes must not strand the ones already running.
    @Test(arguments: [[:], [SandboxRuntimePort.contract: "new"]])
    func aMachineStaysWithTheProviderThatStartedIt(pins: [String: String]) throws {
        let port = twoProviders(pins: pins, owner: ["end": { _, _ in try .fromEncodable(machine(state: .ended, providerID: "old")) }])
        #expect(port.provider?.id == "new")
        #expect(try port.end(machine(providerID: "old"), context).state == .ended)
        #expect(!port.supports(.extend, providerID: "old"))
        #expect(code { _ = try port.extend(machine(providerID: "old"), until: 9_000_000, context) } == "UNSUPPORTED")
        #expect(code { _ = try port.end(machine(providerID: "removed"), context) } == "UNBOUND")
    }

    @Test func oneFailingProviderDoesNotHideAnother() {
        let port = twoProviders(
            pins: [SandboxRuntimePort.contract: "new"],
            owner: ["list": { _, _ in throw SpiProviderError(code: "UNAVAILABLE", message: "Docker is not running.") }]
        )
        let listings = port.list(context)
        #expect(listings.map(\.providerID) == ["new", "old"])
        #expect(listings.first?.machines.map(\.id) == ["run-2"])
        #expect(listings.last?.issue == SandboxIssue(code: "UNAVAILABLE", message: "Docker is not running."))
    }

    @Test func unknownValuesNeverReadAsKnownOnes() throws {
        let data = Data(#"["ready","hibernating"]"#.utf8)
        #expect(try JSONDecoder().decode([SandboxState].self, from: data) == [.ready, .unknown])
        #expect(try JSONDecoder().decode([SandboxConfinement].self, from: Data(#"["quantum"]"#.utf8)) == [.unknown])
        #expect(try JSONDecoder().decode([SandboxNetworkAccess].self, from: Data(#"["maybe"]"#.utf8)) == [.unknown])
    }
}

@Suite("Sandbox attach port (@helms-ai/sandbox-attach@1)")
struct SandboxAttachPortTests {
    private func port(_ handlers: [String: @Sendable (SpiProviderDescriptor, [String: SpiJsonValue]) throws -> SpiJsonValue]) -> SandboxAttachPort {
        SandboxAttachPort(
            container: SpiContainer(transport: StaticDemoSpiTransport(handlers: ["test.sandbox": handlers])),
            injectedProviders: [descriptor(SandboxAttachPort.contract, features: ["terminal", "logs"])]
        )
    }

    @Test func terminalReturnsALaunchForTheExistingTerminalContract() throws {
        let port = port(["terminal": { _, params in
            #expect(params["machineID"] == .string("run-1"))
            #expect(params["workloadID"] == .string("web"))
            return try .fromEncodable(SandboxTerminalLaunch(command: "/opt/sbx", args: ["exec", "run-1"], workingDirectory: "/example"))
        }])
        let launch = try port.terminal(for: machine(), workloadID: "web", context)
        let spawn = launch.spawnRequest(for: machine(), paneID: "pane-1", cols: 80, rows: 24)
        #expect(spawn.command == "/opt/sbx")
        #expect(spawn.args == ["exec", "run-1"])
        #expect(spawn.projectID == "field-notes")
        #expect(spawn.paneID == "pane-1")
    }

    @Test func aRelativeProgramIsRefused() {
        let port = port(["terminal": { _, _ in
            try .fromEncodable(SandboxTerminalLaunch(command: "sbx", args: [], workingDirectory: "/example"))
        }])
        #expect(code { _ = try port.terminal(for: machine(), workloadID: "web", context) } == "INVALID_RESPONSE")
    }

    @Test func onlyARunningWorkloadThatOffersATerminalCanBeOpened() {
        let port = port(["terminal": { _, _ in Issue.record("Provider was called"); return .null }])
        #expect(code { _ = try port.terminal(for: machine(state: .ended), workloadID: "web", context) } == "UNSUPPORTED")
        #expect(code { _ = try port.terminal(for: machine(), workloadID: "missing", context) } == "UNSUPPORTED")
    }

    @Test func logsContinueFromACursorAndReportLoss() throws {
        let port = port(["logs": { _, params in
            #expect(params["after"] == .int(7))
            return try .fromEncodable(SandboxLogBatch(
                lines: [SandboxLogLine(sequence: 10, workloadID: "web", channel: .stderr, text: "late")], droppedBefore: 10
            ))
        }])
        let batch = try port.logs(for: machine(), after: 7, context)
        #expect(batch.lines.map(\.sequence) == [10])
        #expect(batch.droppedBefore == 10)
    }

    @Test func logsThatRepeatOrGoBackwardsAreRefused() {
        for sequences in [[8, 8], [9, 8], [7]] {
            let port = port(["logs": { _, _ in
                try .fromEncodable(SandboxLogBatch(lines: sequences.map {
                    SandboxLogLine(sequence: $0, workloadID: "web", channel: .stdout, text: "")
                }))
            }])
            #expect(code { _ = try port.logs(for: machine(), after: 7, context) } == "INVALID_RESPONSE")
        }
    }
}

@Suite("Sandbox feed")
struct SandboxFeedTests {
    private func feed(_ machines: [SandboxMachine] = [machine()], sequence: Int = 5) -> SandboxFeed {
        var feed = SandboxFeed(providerID: "test.sandbox")
        #expect(feed.apply(SandboxEvent(sequence: sequence, change: .snapshot(machines))) == .machines)
        return feed
    }

    @Test func nothingIsCurrentBeforeASnapshot() {
        var feed = SandboxFeed(providerID: "test.sandbox")
        #expect(!feed.isCurrent)
        #expect(feed.apply(SandboxEvent(sequence: 1, change: .machine(machine()))) == .needsSnapshot)
        #expect(feed.machines.isEmpty)
    }

    @Test func orderedChangesApply() {
        var feed = feed()
        #expect(feed.apply(SandboxEvent(sequence: 6, change: .machine(machine("run-2")))) == .machines)
        #expect(feed.apply(SandboxEvent(sequence: 7, change: .removed(id: "run-1", generation: 1))) == .machines)
        #expect(feed.machines.map(\.id) == ["run-2"])
        #expect(feed.apply(SandboxEvent(sequence: 8, change: .removed(id: "run-1", generation: 1))) == .unchanged)
    }

    @Test func anIdenticalMachineIsNotAChange() {
        var feed = feed()
        #expect(feed.apply(SandboxEvent(sequence: 6, change: .machine(machine()))) == .unchanged)
        #expect(feed.isCurrent)
    }

    @Test func repeatedEventsAreIgnored() {
        var feed = feed()
        #expect(feed.apply(SandboxEvent(sequence: 5, change: .removed(id: "run-1", generation: 1))) == .unchanged)
        #expect(feed.machines.count == 1)
    }

    /// Keep the last known machines on screen, but stop calling them current until a new snapshot.
    @Test func aMissedEventNeedsANewSnapshot() {
        var feed = feed()
        #expect(feed.apply(SandboxEvent(sequence: 8, change: .machine(machine("run-2")))) == .needsSnapshot)
        #expect(!feed.isCurrent)
        #expect(feed.machines.map(\.id) == ["run-1"])
        #expect(feed.apply(SandboxEvent(sequence: 9, change: .machine(machine("run-2")))) == .needsSnapshot)
        #expect(feed.apply(SandboxEvent(sequence: 1, change: .snapshot([machine("run-3")]))) == .machines)
        #expect(feed.isCurrent)
        #expect(feed.machines.map(\.id) == ["run-3"])
    }

    @Test func anOlderGenerationCannotReplaceOrRemoveANewerOne() {
        var feed = feed([machine(generation: 3)])
        #expect(feed.apply(SandboxEvent(sequence: 6, change: .machine(machine(generation: 2, state: .failed)))) == .unchanged)
        #expect(feed.apply(SandboxEvent(sequence: 7, change: .removed(id: "run-1", generation: 2))) == .unchanged)
        #expect(feed.machines.map(\.generation) == [3])
    }

    @Test func usageFollowsItsMachineAndLeavesWithIt() {
        var feed = feed()
        let usage = SandboxUsage(processorFraction: 0.5, memoryBytes: 1_024)
        #expect(feed.apply(SandboxEvent(sequence: 6, change: .usage(id: "run-1", generation: 1, usage))) == .usage)
        #expect(feed.usage["run-1"] == usage)
        #expect(feed.apply(SandboxEvent(sequence: 7, change: .usage(id: "missing", generation: 1, usage))) == .unchanged)
        #expect(feed.apply(SandboxEvent(sequence: 8, change: .removed(id: "run-1", generation: 1))) == .machines)
        #expect(feed.usage.isEmpty)
    }

    @Test func aNewGenerationDropsOldUsage() {
        var feed = feed()
        _ = feed.apply(SandboxEvent(sequence: 6, change: .usage(id: "run-1", generation: 1, SandboxUsage(memoryBytes: 9))))
        #expect(feed.apply(SandboxEvent(sequence: 7, change: .machine(machine(generation: 2)))) == .machines)
        #expect(feed.usage.isEmpty)
    }

    @Test func machinesFromAnotherProviderAreIgnored() {
        var feed = feed([machine(), machine("run-9", providerID: "someone.else")])
        #expect(feed.machines.map(\.id) == ["run-1"])
        #expect(feed.apply(SandboxEvent(sequence: 6, change: .machine(machine("run-9", providerID: "someone.else")))) == .unchanged)
        #expect(feed.machines.map(\.id) == ["run-1"])
    }

    @Test func aRestoredSnapshotUpdatesTheViewEvenWhenNothingElseChanged() {
        var feed = feed()
        #expect(feed.apply(SandboxEvent(sequence: 9, change: .snapshot([machine()]))) == .unchanged)
        _ = feed.apply(SandboxEvent(sequence: 20, change: .machine(machine())))
        #expect(!feed.isCurrent)
        #expect(feed.apply(SandboxEvent(sequence: 1, change: .snapshot([machine()]))) == .machines)
    }

    @Test func aSnapshotKeepsUsageOnlyForTheSameGeneration() {
        var feed = feed([machine(), machine("run-2")])
        let usage = SandboxUsage(memoryBytes: 9)
        _ = feed.apply(SandboxEvent(sequence: 6, change: .usage(id: "run-1", generation: 1, usage)))
        _ = feed.apply(SandboxEvent(sequence: 7, change: .usage(id: "run-2", generation: 1, usage)))
        #expect(feed.apply(SandboxEvent(sequence: 1, change: .snapshot([machine(), machine("run-2", generation: 2)]))) == .machines)
        #expect(feed.usage == ["run-1": usage])
    }

    @Test func unmeasuredUsageStaysUnknown() throws {
        let usage = try JSONDecoder().decode(SandboxUsage.self, from: Data(#"{"memoryBytes":0}"#.utf8))
        #expect(usage.memoryBytes == 0)
        #expect(usage.processorFraction == nil)
    }

    @Test func eventsSurviveTheWire() throws {
        let events = [
            SandboxEvent(sequence: 1, change: .snapshot([machine()])),
            SandboxEvent(sequence: 2, change: .machine(machine("run-2"))),
            SandboxEvent(sequence: 3, change: .usage(id: "run-2", generation: 1, SandboxUsage(processCount: 4))),
            SandboxEvent(sequence: 4, change: .removed(id: "run-2", generation: 1)),
        ]
        #expect(try JSONDecoder().decode([SandboxEvent].self, from: JSONEncoder().encode(events)) == events)
    }
}

@Suite("Sandbox scene (@helms-ai/sandbox-scene@1)")
struct SandboxSceneTests {
    private func pair() -> SandboxMachine {
        SandboxMachine(
            id: "run-1", generation: 1, providerID: "test.sandbox", name: "Field Notes", scope: scope,
            confinement: .container, outboundNetwork: .denied, state: .ready,
            workloads: [
                SandboxWorkload(id: "web", name: "Web", state: .ready, connectsTo: ["db", "missing", "web", "db"]),
                SandboxWorkload(id: "db", name: "Database", state: .starting),
            ],
            startedAtMilliseconds: 1
        )
    }

    @Test func machinesGroupByProjectInAStableOrder() {
        let other = SandboxScope(projectID: "atlas", worktreePath: nil, owner: "operator", sessionID: "s", revision: "r")
        let machines = [machine("b"), machine("a"), machine("c", scope: other)]
        let scene = SandboxScene(machines: machines)
        #expect(scene.groups.map(\.projectID) == ["atlas", "field-notes"])
        #expect(scene.groups.last?.machines.map(\.key.machineID) == ["a", "b"])
        #expect(scene == SandboxScene(machines: machines.reversed()))
    }

    /// A view labels a group with the project's name and a machine with its branch, so both must be in the scene.
    @Test func aSceneNamesItsProjectsAndBranches() {
        let named = SandboxScene(machines: [machine()], projectNames: ["field-notes": "Field Notes"])
        #expect(named.groups[0].name == "Field Notes")
        #expect(named.groups[0].machines[0].branch == "main")
        #expect(SandboxScene(machines: [pair()]).groups[0].name == "field-notes")
        #expect(SandboxScene(machines: [pair()]).groups[0].machines[0].branch == nil)
    }

    /// A view says what went wrong without asking the provider again.
    @Test func aSceneCarriesTheProblem() {
        let issue = SandboxIssue(code: "CLEANUP_PENDING", message: "Its storage could not be removed.")
        let troubled = SandboxMachine(
            id: "run-1", generation: 1, providerID: "test.sandbox", name: "Field Notes", scope: scope,
            confinement: .virtualMachine, outboundNetwork: .denied, state: .cleanupPending, workloads: [],
            startedAtMilliseconds: 1, issue: issue
        )
        #expect(SandboxScene.Machine(troubled).issue == issue)
        #expect(SandboxScene.Machine(pair()).issue == nil)
    }

    @Test func linksJoinOnlyWorkloadsThatExist() {
        let links = SandboxScene(machines: [pair()]).groups[0].machines[0].links
        #expect(links == [SandboxScene.Link(from: "web", to: "db")])
    }

    @Test func machinesWithTheSameIDFromTwoProvidersStaySeparate() {
        let scene = SandboxScene(machines: [machine(), machine(providerID: "other")])
        #expect(Set(scene.groups[0].machines.map(\.key)).count == 2)
    }

    /// Renderers redraw when the scene changes. A new expiry or log cursor is not a scene change.
    @Test func timeLeftDoesNotChangeTheScene() {
        #expect(SandboxScene(machines: [machine()]) == SandboxScene(machines: [machine(expiresAt: 9_999_999)]))
        #expect(SandboxScene(machines: [machine()]) != SandboxScene(machines: [machine(state: .failed)]))
    }

    /// A list identifies rows by `id`, so machines from two providers must not collide there either.
    @Test func groupsAndMachinesHaveStableIdentities() {
        let scene = SandboxScene(groups: [SandboxScene.Group(projectID: "field-notes", name: "Field Notes", machines: [
            SandboxScene.Machine(machine()), SandboxScene.Machine(machine(providerID: "other")),
        ])])
        #expect(scene.groups.map(\.id) == ["field-notes"])
        #expect(scene.groups[0].machines.map(\.id) == [
            SandboxScene.Key(providerID: "test.sandbox", machineID: "run-1"), SandboxScene.Key(providerID: "other", machineID: "run-1"),
        ])
        #expect(scene.groups[0].machines[0].parts[0].hasLocalLink)
    }

    @Test func aSceneSurvivesTheWire() throws {
        let scene = SandboxScene(machines: [pair(), machine("run-2")])
        #expect(try JSONDecoder().decode(SandboxScene.self, from: JSONEncoder().encode(scene)) == scene)
    }
}
