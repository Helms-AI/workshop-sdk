import CryptoKit
import Foundation
import WorkshopContracts
import WorkshopManifest

/// The exact action, provider and versioned operation selected by the publisher.
public struct ActionBinding: Codable, Equatable, Sendable {
    public let actionID: String
    public let offerID: String
    public let operation: AuthorityOperation

    public init(actionID: String, offerID: String, operation: AuthorityOperation) {
        self.actionID = actionID
        self.offerID = offerID
        self.operation = operation
    }
}

/// Unsigned input. A declaration may leave some or all contributions unbound.
public struct ContributionBindings: Codable, Equatable, Sendable {
    public let actions: [ActionBinding]
    public let stages: [StageBinding]

    public init(actions: [ActionBinding] = [], stages: [StageBinding] = []) {
        self.actions = actions
        self.stages = stages
    }
}

/// SHA-256 of the original release.json and the entire signed bindings file, supplied independently.
public struct BindingPins: Equatable, Sendable {
    public let releaseDigest: String
    public let bindingsDigest: String

    public init(releaseDigest: String, bindingsDigest: String) {
        self.releaseDigest = releaseDigest
        self.bindingsDigest = bindingsDigest
    }
}

public struct BoundAction: Equatable, Sendable {
    public let action: WorkshopManifest.Action
    public let offer: Discovery.Offer
    public let operation: AuthorityOperation
}

/// A snapshot for a single inspected release. Callers still authorize every invocation.
public struct VerifiedBindings: Sendable {
    public let release: InspectedRelease
    public let pins: BindingPins

    fileprivate let routes: Routes

    public func action(for actionID: String) -> BoundAction? { routes.actions[actionID] }

    public func stage(for stageID: String) -> StageBinding? { routes.stages[stageID] }

    public func panel(for stageID: String) -> PluginPanel? { stage(for: stageID)?.panel }

    /// A control is local to its signed panel. Validate revision and input before lookup.
    public func action(forStage stageID: String, event: PluginPanel.Event) -> BoundAction? {
        guard let id = stage(for: stageID)?.actionID(for: event) else { return nil }
        return action(for: id)
    }
}

/// Built only after inspecting the v2 declaration, including its ownership and slot tree checks.
private struct Routes: Sendable {
    private(set) var actions: [String: BoundAction] = [:]
    private(set) var stages: [String: StageBinding] = [:]

    init(_ bindings: ContributionBindings, release: InspectedRelease) throws {
        let ui = release.declaration.contributions
        let commands = Dictionary(uniqueKeysWithValues: ui.actions.map { ($0.id, $0) })
        let offers = Dictionary(uniqueKeysWithValues: release.capabilities.provides.map { ($0.id, $0) })
        let allowed = Set(release.attestation.allowedOperations)
        for binding in bindings.actions {
            guard actions[binding.actionID] == nil else { throw SignedBindings.Failure.duplicateAction }
            let op = binding.operation
            guard let action = commands[binding.actionID], let offer = offers[binding.offerID],
                offer.contract == op.contractID, offer.contractVersion == op.version,
                offer.operations.contains(op.operation), allowed.contains(op),
                offer.transport != .exec || offer.entrypoint != nil
            else { throw SignedBindings.Failure.invalidAction }
            actions[action.id] = BoundAction(action: action, offer: offer, operation: op)
        }

        let stageIDs = Set(ui.stages.map(\.id))
        let actionIDs = Set(actions.keys)
        let owners = Self.slotOwners(ui)
        for stage in bindings.stages {
            guard stages[stage.stageID] == nil else { throw SignedBindings.Failure.duplicateStage }
            try stage.validate(stageIDs: stageIDs, slotOwners: owners, actionIDs: actionIDs)
            stages[stage.stageID] = stage
        }
    }

    /// v2 guarantees a forest rooted at declared stages. Walk it once in parent order.
    private static func slotOwners(_ ui: Contributions) -> [String: String] {
        let children = Dictionary(grouping: ui.slots, by: \.parentID)
        var result: [String: String] = [:]
        for stage in ui.stages {
            var pending = [stage.id]
            while let parent = pending.popLast() {
                for slot in children[parent, default: []] {
                    result[slot.id] = stage.id
                    pending.append(slot.id)
                }
            }
        }
        return result
    }
}

/// A separate signed document keeps the strict workshop-plugin@2 wire format intact.
public enum SignedBindings {
    public static let schemaID = "workshop-bindings@1"

    public enum Failure: Error, Equatable, Sendable {
        case changedRelease, changedBindings, wrongKey, invalidSignature, unsupportedSchema
        case duplicateAction, duplicateStage, invalidAction
    }

    private struct Statement: Codable {
        let schema: String
        let releaseDigest: String
        let bindings: ContributionBindings
    }

    /// Return the complete signed bindings file. Signing never changes any v2 bytes.
    public static func sign(
        _ bindings: ContributionBindings, for bundle: ReleaseBundle, artifact: Data,
        trust: ReleaseTrust, at time: Int64, using signer: Curve25519.Signing.PrivateKey
    ) throws -> Data {
        guard signer.publicKey.rawRepresentation.base64EncodedString() == trust.key.publicKey else {
            throw Failure.wrongKey
        }
        let release = try bundle.inspect(artifact: artifact, trust: trust, at: time)
        _ = try Routes(bindings, release: release)
        let statement = Statement(schema: schemaID, releaseDigest: ReleaseBundle.digest(bundle.release), bindings: bindings)
        let payload = try ManifestJSON.encode(statement)
        let envelope = try SignedRelease(payload: payload, signature: signer.signature(for: payload))
        let data = try ManifestJSON.encode(envelope)
        // The envelope includes Base64 overhead. Both layers must fit the bounded reader.
        _ = try ManifestJSON.decode(SignedRelease.self, from: data)
        _ = try ManifestJSON.decode(Statement.self, from: payload)
        return data
    }

    /// Recheck both independent pins, current publisher trust, artifact and binding references.
    public static func verify(
        _ data: Data, for bundle: ReleaseBundle, artifact: Data,
        trust: ReleaseTrust, pins: BindingPins, at time: Int64
    ) throws -> VerifiedBindings {
        guard ReleaseBundle.digest(bundle.release) == pins.releaseDigest else { throw Failure.changedRelease }
        guard ReleaseBundle.digest(data) == pins.bindingsDigest else { throw Failure.changedBindings }
        let release = try bundle.inspect(artifact: artifact, trust: trust, at: time)
        let record = try ManifestJSON.decode(SignedRelease.self, from: data)
        guard let raw = Data(base64Encoded: trust.key.publicKey),
            let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw),
            key.isValidSignature(record.signature, for: record.payload)
        else { throw Failure.invalidSignature }
        let statement = try ManifestJSON.decode(Statement.self, from: record.payload)
        guard statement.schema == schemaID else { throw Failure.unsupportedSchema }
        guard statement.releaseDigest == pins.releaseDigest else { throw Failure.changedRelease }
        let routes = try Routes(statement.bindings, release: release)
        return VerifiedBindings(release: release, pins: pins, routes: routes)
    }
}
