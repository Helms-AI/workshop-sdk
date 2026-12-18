import CryptoKit
import Foundation
import WorkshopBindings
import WorkshopContracts
import WorkshopManifest

enum ExampleFailure: Error { case missingDeclaration, invalidRoute, unexpectedAuthority }

guard let text = CommandLine.arguments.dropFirst().first else { throw ExampleFailure.missingDeclaration }
let declaration = try PluginDeclaration.read(Data(text.utf8))
let artifact = Data("Inert test bytes".utf8)
let operation = AuthorityOperation(contractID: "example@0.2", version: "0.2.4", operation: "list")

// Disposable publisher and policy for this offline example.
let signer = Curve25519.Signing.PrivateKey()
let publisher = PublisherRecord(
    publisherID: "publisher-example", organizationID: "org-example", namespace: "example",
    tier: .external, audience: .init(tiers: [.external]), allowedOperations: [operation],
    policyRevision: 1, validFrom: 10, validUntil: 100
)
let key = SigningKeyRecord(
    keyID: "sample", publicKey: signer.publicKey.rawRepresentation.base64EncodedString(),
    publisherID: publisher.publisherID, organizationID: publisher.organizationID,
    pluginID: "example.notes", namespace: "example", channel: "stable",
    policyRevision: 1, validFrom: 20, validUntil: 90
)
let trust = ReleaseTrust(publisher: publisher, key: key, policyRevision: 1)
let release = try ReleaseBundle.sign(declaration, artifact: artifact, trust: trust, at: 25, using: signer)
let action = ActionBinding(actionID: "example.notes.open", offerID: "fixture", operation: operation)
let stage = StageBinding(
    stageID: "example.notes.stage",
    panel: PluginPanel(revision: 1, root: .init("notes", .column, children: [
        .init("read", .button("Read notes")), .init("details", .slot)
    ])),
    controls: [.init(controlID: "read", actionID: action.actionID)],
    slots: [.init(nodeID: "details", slotID: "example.notes.detail")]
)
let file = try SignedBindings.sign(
    .init(actions: [action], stages: [stage]), for: release, artifact: artifact, trust: trust, at: 25, using: signer
)

// A real consumer obtains these pins, trust and current time independently.
let pins = BindingPins(releaseDigest: ReleaseBundle.digest(release.release), bindingsDigest: ReleaseBundle.digest(file))
let verified = try SignedBindings.verify(file, for: release, artifact: artifact, trust: trust, pins: pins, at: 26)
let event = PluginPanel.Event(control: "read", revision: 1, input: .press)
guard let target = verified.action(forStage: stage.stageID, event: event),
      target == verified.action(for: action.actionID), target.operation == operation,
      target.offer.entrypoint == "bin/notes", verified.panel(for: stage.stageID) == stage.panel
else { throw ExampleFailure.invalidRoute }

let policy = AuthorityPolicy(publisher: publisher, key: key, entitlements: [], policyRevision: 1)
let request = AuthorityRequest(
    actor: .init(actorID: "reader", organizationID: "org-example", tier: .external),
    action: .invoke, environment: "example", operation: target.operation
)
guard !policy.allows(request, for: verified.release.attestation, at: 26) else { throw ExampleFailure.unexpectedAuthority }
print("Verified the notes panel and action. Invocation requires a separate grant.")
