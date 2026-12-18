import SPIKernel
import Testing

@Suite("Provider routing and failures")
struct ProviderRoutingTests {
    private struct ResponsePair: SpiTransport {
        let primary: Result<SpiWireResponse, SpiProviderError>
        let secondary: SpiJsonValue?

        func invoke(descriptor: SpiProviderDescriptor, op: String, params: [String: SpiJsonValue]) throws -> SpiWireResponse {
            #expect(descriptor.effectiveFeatures.contains(op))
            if descriptor.id == "primary" {
                return try primary.get()
            }
            let result = try #require(secondary, "Unexpected fallback to another provider for \(op)")
            return SpiWireResponse(id: op, ok: true, provider: descriptor.id, result: result)
        }

        func catalog(_ contract: String, features: [String], pin: String? = nil) -> SpiContainer {
            func provider(_ id: String, priority: Int) -> SpiProviderDescriptor {
                SpiProviderDescriptor(
                    contract: contract, contractVersion: "1.0.0", id: id,
                    priority: priority, features: features, transport: "static"
                )
            }
            return SpiContainer(
                providers: [provider("secondary", priority: 1), provider("primary", priority: 2)],
                pins: pin.map { [contract: $0] } ?? [:], transport: self
            )
        }
    }

    private func rejecting(_ code: String, secondary: SpiJsonValue? = nil) -> ResponsePair {
        let error = SpiProviderError(code: code, message: "Declined")
        return ResponsePair(primary: .success(.init(id: "reply", ok: false, error: error)), secondary: secondary)
    }

    @Test(arguments: ["NOT_FOUND", "UNKNOWN_HARNESS", "UNSUPPORTED_OP"])
    func unhandledRequestsContinueToTheNextEligibleProvider(_ code: String) throws {
        let status = try rejecting(code, secondary: payload(Wire.harnessAuthSnapshot))
        let inspect = try rejecting(code, secondary: payload(Wire.harnessLifecycleSnapshot))
        let auth = HarnessAuthPort(container: status.catalog(HarnessAuthPort.contract, features: ["status"]))
        let lifecycle = HarnessLifecyclePort(container: inspect.catalog(HarnessLifecyclePort.contract, features: ["inspect"]))
        #expect(try auth.status(harnessId: "harnessId") == Wire.harnessAuthSnapshot)
        #expect(try lifecycle.inspect(harnessId: "harnessId") == Wire.harnessLifecycleSnapshot)
    }

    @Test func refusalAndServiceFailureStopResolution() throws {
        let denied = rejecting("DENIED")
        let expected = SpiProviderError(code: "DENIED", message: "Declined")
        let auth = HarnessAuthPort(container: denied.catalog(HarnessAuthPort.contract, features: ["status"]))
        let lifecycle = HarnessLifecyclePort(container: denied.catalog(HarnessLifecyclePort.contract, features: ["inspect"]))
        #expect(throws: expected) { try auth.status(harnessId: "sample") }
        #expect(throws: expected) { try lifecycle.inspect(harnessId: "sample") }

        let busy = rejecting("BUSY")
        let unavailable = HarnessAuthPort(container: busy.catalog(HarnessAuthPort.contract, features: ["status"]))
        let offline = HarnessLifecyclePort(container: busy.catalog(HarnessLifecyclePort.contract, features: ["inspect"]))
        let snapshot = try unavailable.status(harnessId: "sample")
        #expect(snapshot.state == .unavailable)
        #expect(snapshot.detailMessage == "Declined")
        #expect(try offline.inspect(harnessId: "sample").capabilities == .unsupported)
    }

    @Test func explicitProviderCannotOverrideACatalogPin() throws {
        let fixture = try rejecting("NOT_FOUND", secondary: payload(Wire.harnessAuthSnapshot))
        let catalog = fixture.catalog(HarnessAuthPort.contract, features: ["status"], pin: "secondary")
        let conflict = HarnessAuthPort(container: catalog, explicitProvider: "primary")
        #expect(conflict.activePlan().selected.isEmpty)
        #expect(try conflict.status(harnessId: "harnessId").state == .unavailable)
        let pinned = HarnessAuthPort(container: catalog, explicitProvider: "secondary")
        #expect(try pinned.status(harnessId: "harnessId") == Wire.harnessAuthSnapshot)
    }

    @Test func repositoryLookupsAndCloneUseDifferentFallbackRules() throws {
        let request = SCMCloneRequest(remoteURL: "sample", destinationPath: "destination")
        let missing = try rejecting("NOT_FOUND", secondary: payload(Wire.scmRepositoryDescriptor))
        let inspect = SCMProviderPort(container: missing.catalog(SCMProviderPort.contract, features: ["inspectRepository"]))
        #expect(try inspect.inspectRepository(path: "sample") == Wire.scmRepositoryDescriptor)

        let failed = rejecting("NOT_FOUND")
        let clone = SCMProviderPort(container: failed.catalog(SCMProviderPort.contract, features: ["cloneRepository"]))
        let outcome = try clone.cloneRepository(request)
        #expect(outcome == SCMCloneResult(ok: false, localPath: "destination", branch: "main", message: "Declined"))
        let unsupported = try rejecting("UNSUPPORTED_OP", secondary: payload(Wire.scmCloneResult))
        let next = SCMProviderPort(container: unsupported.catalog(SCMProviderPort.contract, features: ["cloneRepository"]))
        #expect(try next.cloneRepository(request) == Wire.scmCloneResult)
        let unbound = SCMProviderPort(container: SpiContainer())
        #expect(try unbound.cloneRepository(request).branch == "main")
    }

    @Test func onlyReadOnlyWorktreeScansFallBackOnTransportUnavailability() throws {
        let error = SpiProviderError(code: "UNAVAILABLE", message: "Offline")
        let unavailable = ResponsePair(primary: .failure(error), secondary: nil)
        let catalog = unavailable.catalog(WorktreeLifecyclePort.contract, features: ["scan", "adopt"])
        let port = WorktreeLifecyclePort(container: catalog)
        #expect(try port.scan().usedFallback)
        #expect(throws: error) { try port.adopt(source: "sample") }
    }

    @Test func unsuccessfulWorktreeRepliesCannotBecomeSuccessfulMutations() throws {
        func worktrees(_ reply: SpiWireResponse) -> WorktreeLifecyclePort {
            let pair = ResponsePair(primary: .success(reply), secondary: nil)
            return WorktreeLifecyclePort(container: pair.catalog(WorktreeLifecyclePort.contract, features: ["scan", "adopt"]))
        }
        let silent = worktrees(.init(id: "empty", ok: false))
        #expect(try silent.scan() == WorktreeLifecycleOutcome(ok: false, message: ""))
        #expect(throws: SpiProviderError(code: "PROVIDER_ERROR", message: "worktree-lifecycle@1::adopt failed")) {
            try silent.adopt(source: "sample")
        }
        let diagnostic = worktrees(.init(id: "reason", ok: false, result: .object(["message": .string("Blocked")])))
        #expect(throws: SpiProviderError(code: "PROVIDER_ERROR", message: "Blocked")) {
            try diagnostic.adopt(source: "sample")
        }
        let denied = SpiProviderError(code: "DENIED", message: "Restricted")
        let restricted = worktrees(.init(id: "restricted", ok: false, error: denied))
        #expect(throws: denied) { try restricted.scan() }
        #expect(throws: denied) { try restricted.adopt(source: "sample") }
    }

    @Test func contributionsAttributeTheSelectedProviderAndIsolateBrokenPeers() {
        let malformed = SpiWireResponse(id: "broken", ok: true, result: .null)
        let slot = ResponsePair(primary: .success(malformed), secondary: .object([
            "contributions": .array([.object([
                "slotID": .string("header"), "role": .string("action"), "title": .string("Open"),
                "sourceProvider": .string("primary")
            ])])
        ]))
        let shell = ShellSlotPort(container: slot.catalog(ShellSlotPort.contract, features: ["list_contributions"]))
        let contributions = shell.collect(slotID: "header")
        #expect(contributions.failedProviders == ["primary"])
        #expect(contributions.succeededProviders == ["secondary"])
        #expect(contributions.contributions.map(\.sourceProvider) == ["secondary"])
        #expect(contributions.contributions.map(\.summary) == [""])
        let inspector = ResponsePair(primary: .success(malformed), secondary: .object([
            "extensions": .array([.object([
                "extensionID": .string("details"), "surface": .string("sidebar"),
                "title": .string("Details"), "sourceProvider": .string("primary")
            ])])
        ]))
        let debug = DebugInspectorPort(container: inspector.catalog(DebugInspectorPort.contract, features: ["list_extensions"]))
        let descriptors = debug.collect(surface: "sidebar")
        #expect(descriptors.failedProviders == ["primary"])
        #expect(descriptors.extensions.map(\.sourceProvider) == ["secondary"])
        #expect(descriptors.extensions.map(\.summary) == [""])
    }
}
