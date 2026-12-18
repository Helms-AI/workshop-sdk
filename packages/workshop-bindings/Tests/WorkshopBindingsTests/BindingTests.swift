import CryptoKit
import Foundation
import Testing
import WorkshopBindings
import WorkshopContracts
import WorkshopManifest

struct BindingTests {
    let key = Curve25519.Signing.PrivateKey()
    let bytes = Data("example archive".utf8)
    let list = AuthorityOperation(contractID: "example@0.2", version: "0.2.4", operation: "list")
    let open = "example.notes.open"
    let stage = "example.notes.stage"

    func trust(revoked: Bool = false, revision: UInt64 = 9, operations: [AuthorityOperation]? = nil) -> ReleaseTrust {
        let publisher = PublisherRecord(
            publisherID: "publisher-example", organizationID: "org-example", namespace: "example",
            tier: .external, audience: .init(tiers: [.external]), allowedOperations: operations ?? [list],
            policyRevision: 9, validFrom: 10, validUntil: 100
        )
        let record = SigningKeyRecord(
            keyID: "test", publicKey: key.publicKey.rawRepresentation.base64EncodedString(),
            publisherID: publisher.publisherID, organizationID: publisher.organizationID,
            pluginID: "example.notes", namespace: publisher.namespace, channel: "stable", policyRevision: 9,
            validFrom: 20, validUntil: 90, revoked: revoked
        )
        return ReleaseTrust(publisher: publisher, key: record, policyRevision: revision)
    }

    func release(
        at time: Int64 = 25, operations: [AuthorityOperation]? = nil, edit: (String) -> String = { $0 }
    ) throws -> ReleaseBundle {
        let file = try #require(Bundle.module.url(forResource: "provider", withExtension: "json", subdirectory: "Fixtures"))
        let text = try String(contentsOf: file, encoding: .utf8)
        let plugin = try PluginDeclaration.read(Data(edit(text).utf8))
        return try ReleaseBundle.sign(plugin, artifact: bytes, trust: trust(operations: operations), at: time, using: key)
    }

    var action: ActionBinding { .init(actionID: open, offerID: "fixture", operation: list) }
    var screen: StageBinding {
        let panel = PluginPanel(revision: 2, root: .init("open", .button("Read")))
        return StageBinding(stageID: stage, panel: panel, controls: [.init(controlID: "open", actionID: open)])
    }

    func sign(_ bindings: ContributionBindings, for bundle: ReleaseBundle) throws -> Data {
        try SignedBindings.sign(bindings, for: bundle, artifact: bytes, trust: trust(), at: 26, using: key)
    }

    func pins(_ data: Data, _ bundle: ReleaseBundle) -> BindingPins {
        BindingPins(releaseDigest: ReleaseBundle.digest(bundle.release), bindingsDigest: ReleaseBundle.digest(data))
    }

    func verify(_ data: Data, _ bundle: ReleaseBundle) throws -> VerifiedBindings {
        try SignedBindings.verify(data, for: bundle, artifact: bytes, trust: trust(), pins: pins(data, bundle), at: 27)
    }

    @Test func explicitRoutesUseTheSignedOfferAndVersion() throws {
        let bundle = try release()
        let document = ContributionBindings(actions: [action], stages: [screen])
        let data = try sign(document, for: bundle)
        let result = try verify(data, bundle)
        #expect(result.pins == pins(data, bundle))
        #expect(result.release == (try bundle.inspect(artifact: bytes, trust: trust(), at: 27)))
        let target = try #require(result.action(for: open))
        #expect(target.action.id == open)
        #expect(target.offer.id == "fixture")
        #expect(target.offer.entrypoint == "bin/notes")
        #expect(target.operation == list)
        #expect(result.panel(for: stage) == screen.panel)
        #expect(result.stage(for: stage) == screen)
        #expect(result.action(forStage: stage, event: .init(control: "open", revision: 2, input: .press)) == target)
        #expect(result.action(forStage: stage, event: .init(control: "open", revision: 1, input: .press)) == nil)
        #expect(result.action(forStage: open, event: .init(control: "open", revision: 2, input: .press)) == nil)
        #expect(result.action(for: "list") == nil)
        #expect(result.action(for: "Open notes") == nil)
        #expect(result.panel(for: "Notes") == nil)
        // CryptoKit can randomize valid signatures. The exact statement must be stable.
        let second = try sign(document, for: bundle)
        let firstRecord = try ManifestJSON.decode(SignedRelease.self, from: data)
        let secondRecord = try ManifestJSON.decode(SignedRelease.self, from: second)
        #expect(firstRecord.payload == secondRecord.payload)
        #expect(key.publicKey.isValidSignature(firstRecord.signature, for: firstRecord.payload))
        #expect(key.publicKey.isValidSignature(secondRecord.signature, for: secondRecord.payload))
        #expect(try verify(second, bundle).action(for: open) == target)
        if data != second {
            #expect(throws: SignedBindings.Failure.changedBindings) {
                try SignedBindings.verify(second, for: bundle, artifact: bytes, trust: trust(), pins: result.pins, at: 27)
            }
        }
    }

    @Test func v2RoundTripsWithoutBindingsOrImplicitDispatch() throws {
        let bundle = try release()
        let wire = try ManifestJSON.encode(bundle)
        let data = try sign(ContributionBindings(), for: bundle)
        let restored = try ManifestJSON.decode(ReleaseBundle.self, from: wire)
        let result = try verify(data, restored)
        #expect(result.action(for: open) == nil)
        #expect(result.panel(for: stage) == nil)
        #expect(result.release.declaration.schema == "workshop-plugin@2")
        #expect(try ManifestJSON.encode(restored) == wire)
        let unexpected = Data(#"{"bindings":{},"#.utf8) + bundle.manifest.dropFirst()
        #expect(throws: ManifestJSON.Failure.unsupported) { try PluginDeclaration.read(unexpected) }
    }

    @Test func rejectUnknownAmbiguousOrMismatchedReferences() throws {
        let bundle = try release()
        let malformed: [ActionBinding] = [
            .init(actionID: "example.notes.list", offerID: "fixture", operation: list),
            .init(actionID: open, offerID: "Fixture", operation: list),
            .init(actionID: open, offerID: "fixture", operation: .init(contractID: "other@0.2", version: "0.2.4", operation: "list")),
            .init(actionID: open, offerID: "fixture", operation: .init(contractID: "example@0.2", version: "0.2.4+other", operation: "list")),
            .init(actionID: open, offerID: "fixture", operation: .init(contractID: "example@0.2", version: "0.2.4", operation: "List"))
        ]
        for invalid in malformed {
            #expect(throws: SignedBindings.Failure.invalidAction) {
                try sign(.init(actions: [invalid]), for: bundle)
            }
        }
        #expect(throws: SignedBindings.Failure.duplicateAction) {
            try sign(.init(actions: [action, action]), for: bundle)
        }
        #expect(throws: SignedBindings.Failure.duplicateStage) {
            try sign(.init(actions: [action], stages: [screen, screen]), for: bundle)
        }
        #expect(throws: StageBinding.Failure.unknownAction(open)) {
            try sign(.init(stages: [screen]), for: bundle)
        }
        let missing = try release {
            $0.replacingOccurrences(of: ",\n        \"entrypoint\": \"bin/notes\"", with: "")
        }
        #expect(throws: SignedBindings.Failure.invalidAction) { try sign(.init(actions: [action]), for: missing) }
    }
}

extension BindingTests {
    @Test func nestedSlotsUseExplicitNamespacedAssociations() throws {
        let bundle = try release()
        let document = PluginPanel(revision: 0, root: .init("details", .slot))
        let bound = StageBinding(stageID: stage, panel: document, slots: [
            PanelSlotBinding(nodeID: "details", slotID: "example.notes.detail")
        ])
        let data = try sign(.init(stages: [bound]), for: bundle)
        let result = try verify(data, bundle)
        #expect(result.stage(for: stage)?.slots.first?.slotID == "example.notes.detail")
        #expect(result.panel(for: stage)?.offers(slot: "details") == true)
        #expect(result.action(for: open) == nil)
        let other = StageBinding(stageID: stage, panel: document, slots: [
            PanelSlotBinding(nodeID: "details", slotID: "example.notes.unknown")
        ])
        #expect(throws: StageBinding.Failure.unownedSlot("example.notes.unknown")) {
            try sign(.init(stages: [other]), for: bundle)
        }
    }
}

extension BindingTests {
    @Test func anOperationOnAnotherOfferDoesNotAuthorizeThisTarget() throws {
        let read = AuthorityOperation(contractID: list.contractID, version: list.version, operation: "read")
        let grants = trust(operations: [list, read])
        let bundle = try release(operations: [list, read]) { input in
            let extra = """
                {"contract":"example@0.2","contractVersion":"0.2.4",
                 "schemaDigest":"2aa69324004b5a88b4253da41566824db7cf4f6e3cca04abe97488b1ee026042",
                 "id":"reader","operations":["read"],"features":[],"transport":"exec","entrypoint":"bin/read"},
                """
            return input.replacingOccurrences(of: #""offers": ["#, with: #""offers": ["# + extra)
        }
        let draft = ActionBinding(actionID: open, offerID: "reader", operation: list)
        #expect(throws: SignedBindings.Failure.invalidAction) {
            try SignedBindings.sign(.init(actions: [draft]), for: bundle, artifact: bytes, trust: grants, at: 26, using: key)
        }
        let data = try SignedBindings.sign(
            .init(actions: [action]), for: bundle, artifact: bytes, trust: grants, at: 26, using: key
        )
        let verified = try SignedBindings.verify(
            data, for: bundle, artifact: bytes, trust: grants, pins: pins(data, bundle), at: 27
        )
        #expect(verified.action(for: open)?.offer.entrypoint == "bin/notes")
        #expect(verified.action(for: open)?.operation == list)
    }
}
