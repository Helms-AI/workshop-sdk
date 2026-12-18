import CryptoKit
import Foundation

extension PluginDeclaration {
    /// Decode and validate before projecting. Legacy documents require an explicit supplement.
    public static func read(_ data: Data) throws -> PluginDeclaration {
        let declaration = try ManifestJSON.decode(Self.self, from: data)
        try declaration.validate()
        return declaration
    }

    fileprivate var operations: [AuthorityOperation] {
        discovery.offers.flatMap { offer in
            offer.operations.map {
                AuthorityOperation(contractID: offer.contract, version: offer.contractVersion, operation: $0)
            }
        }
    }
}

/// Harness SPI projection. Tool dependencies and legacy host IDs stay in the declaration.
public struct PluginCapabilities: Codable, Equatable, Sendable {
    public let spiVersion: String
    public let plugin: String
    public let version: String
    public let provides: [Discovery.Offer]
    public let consumes: [Discovery.Consumer]

    public init(_ declaration: PluginDeclaration) throws {
        try declaration.validate()
        spiVersion = "0.2"
        plugin = declaration.id
        version = declaration.version
        provides = declaration.discovery.offers
        consumes = declaration.discovery.consumers
    }
}

/// Supplied by the verifier from its authenticated policy snapshot, never from the plugin.
public struct ReleaseTrust: Codable, Equatable, Sendable {
    public let publisher: PublisherRecord
    public let key: SigningKeyRecord
    public let policyRevision: UInt64

    public init(publisher: PublisherRecord, key: SigningKeyRecord, policyRevision: UInt64) {
        self.publisher = publisher
        self.key = key
        self.policyRevision = policyRevision
    }
}

/// Sign the exact payload bytes. Verification never relies on a decoder's key ordering.
public struct SignedRelease: Codable, Equatable, Sendable {
    public let payload: Data
    public let signature: Data

    public init(payload: Data, signature: Data) {
        self.payload = payload
        self.signature = signature
    }
}

public struct InspectedRelease: Equatable, Sendable {
    public let declaration: PluginDeclaration
    public let capabilities: PluginCapabilities
    public let attestation: ReleaseAttestation
}

/// A byte-preserving cache entry. No access decision or signing credential is persisted here.
public struct ReleaseBundle: Codable, Equatable, Sendable {
    public enum Failure: Error { case signingScope, invalidSignature, mismatch, invalidArtifact }

    public let manifest: Data
    public let capabilities: Data
    public let release: Data

    public init(manifest: Data, capabilities: Data, release: Data) {
        self.manifest = manifest
        self.capabilities = capabilities
        self.release = release
    }

    public static func digest(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }

    public static func sign(
        _ declaration: PluginDeclaration, artifact: Data, trust: ReleaseTrust,
        at time: Int64, using signer: Curve25519.Signing.PrivateKey
    ) throws -> ReleaseBundle {
        guard !artifact.isEmpty else { throw Failure.invalidArtifact }
        let publisher = trust.publisher
        let key = trust.key
        guard signer.publicKey.rawRepresentation.base64EncodedString() == key.publicKey else {
            throw Failure.signingScope
        }
        let manifest = try ManifestJSON.encode(declaration)
        let capabilities = try ManifestJSON.encode(PluginCapabilities(declaration))
        let statement = ReleaseAttestation(
            publisherID: declaration.publisherID, organizationID: declaration.organizationID,
            pluginID: declaration.id, namespace: publisher.namespace, version: declaration.version,
            channel: declaration.channel, artifactDigest: digest(artifact),
            manifestDigest: digest(manifest), capabilitiesDigest: digest(capabilities), keyID: key.keyID,
            tier: publisher.tier, audience: publisher.audience, allowedOperations: declaration.operations,
            policyRevision: trust.policyRevision, validFrom: time, validUntil: min(key.validUntil, publisher.validUntil)
        )
        guard statement.isBound(to: publisher, key: key, policyRevision: trust.policyRevision, at: time) else {
            throw Failure.signingScope
        }
        let payload = try ManifestJSON.encode(statement)
        let record = try SignedRelease(payload: payload, signature: signer.signature(for: payload))
        let bundle = try ReleaseBundle(manifest: manifest, capabilities: capabilities, release: ManifestJSON.encode(record))
        // Refuse to issue an envelope that cannot survive the bounded reader.
        _ = try ManifestJSON.decode(Self.self, from: ManifestJSON.encode(bundle))
        return bundle
    }

    public func inspect(artifact: Data, trust: ReleaseTrust, at time: Int64) throws -> InspectedRelease {
        let record = try ManifestJSON.decode(SignedRelease.self, from: release)
        guard let bytes = Data(base64Encoded: trust.key.publicKey),
            let key = try? Curve25519.Signing.PublicKey(rawRepresentation: bytes),
            key.isValidSignature(record.signature, for: record.payload)
        else { throw Failure.invalidSignature }
        let statement = try ManifestJSON.decode(ReleaseAttestation.self, from: record.payload)
        guard statement.isBound(to: trust.publisher, key: trust.key, policyRevision: trust.policyRevision, at: time),
            !artifact.isEmpty, statement.artifactDigest == Self.digest(artifact),
            statement.manifestDigest == Self.digest(manifest), statement.capabilitiesDigest == Self.digest(capabilities)
        else { throw Failure.mismatch }
        let declaration = try PluginDeclaration.read(manifest)
        let projection = try ManifestJSON.decode(PluginCapabilities.self, from: capabilities)
        guard statement.publisherID == declaration.publisherID, statement.organizationID == declaration.organizationID,
            statement.pluginID == declaration.id, statement.version == declaration.version,
            statement.channel == declaration.channel, statement.allowedOperations == declaration.operations,
            try projection == PluginCapabilities(declaration)
        else { throw Failure.mismatch }
        return InspectedRelease(declaration: declaration, capabilities: projection, attestation: statement)
    }
}
