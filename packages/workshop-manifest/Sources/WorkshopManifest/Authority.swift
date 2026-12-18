import Foundation

/// An enrolled publisher class or an authenticated audience class. There is no ordering.
public enum PublisherTier: String, Codable, CaseIterable, Sendable {
    case system, `internal`, external
}

/// Each action requires its own decision, including every transition after installation.
public enum AuthorityAction: String, Codable, CaseIterable, Sendable {
    case publish, deprecate, withdraw
    case discover, detail, download
    case install, update, enable, disable, rollback, uninstall, invoke
}

public enum AuthorityEffect: String, Codable, Sendable {
    case allow, deny
}

/// An exact operation on a versioned contract. Ranges are invalid here.
public struct AuthorityOperation: Codable, Equatable, Sendable, Hashable {
    public let contractID: String
    public let version: String
    public let operation: String

    public init(
        contractID: String,
        version: String,
        operation: String
    ) {
        self.contractID = contractID
        self.version = version
        self.operation = operation
    }

    fileprivate var valid: Bool {
        DeclarationRules.isIdentifier(operation) &&
            ReleaseVersion.matches(contract: contractID, version: version)
    }
}

/// A verified actor in one active organization and optional team.
public struct AuthorityActor: Codable, Equatable, Sendable {
    public let actorID: String
    public let organizationID: String
    public let tier: PublisherTier
    public let teamID: String?

    public init(
        actorID: String,
        organizationID: String,
        tier: PublisherTier,
        teamID: String? = nil
    ) {
        self.actorID = actorID
        self.organizationID = organizationID
        self.tier = tier
        self.teamID = teamID
    }

    fileprivate var valid: Bool {
        DeclarationRules.isIdentifier(actorID) && DeclarationRules.isIdentifier(organizationID) &&
            (teamID.map(DeclarationRules.isIdentifier) ?? true)
    }

    fileprivate func covers(_ actor: AuthorityActor) -> Bool {
        actorID == actor.actorID && organizationID == actor.organizationID &&
            tier == actor.tier && (teamID == nil || teamID == actor.teamID)
    }
}

/// Host-supplied action context. Only an invocation carries a contract operation.
public struct AuthorityRequest: Codable, Equatable, Sendable {
    public let actor: AuthorityActor
    public let action: AuthorityAction
    public let environment: String
    public let operation: AuthorityOperation?

    public init(
        actor: AuthorityActor,
        action: AuthorityAction,
        environment: String,
        operation: AuthorityOperation? = nil
    ) {
        self.actor = actor
        self.action = action
        self.environment = environment
        self.operation = operation
    }

    fileprivate var valid: Bool {
        guard actor.valid, DeclarationRules.isIdentifier(environment) else { return false }
        if action == .invoke { return operation?.valid == true }
        return operation == nil
    }

    fileprivate func eligible(for release: ReleaseAttestation) -> Bool {
        guard valid else { return false }
        switch action {
        case .publish, .deprecate, .withdraw:
            return actor.organizationID == release.organizationID && actor.tier == release.tier
        case .invoke:
            guard let operation else { return false }
            return release.allowedOperations.contains(operation) && release.audience.includes(actor)
        case .discover, .detail, .download, .install, .update, .enable, .disable, .rollback, .uninstall:
            return release.audience.includes(actor)
        }
    }
}

/// Explicit eligible tiers with optional organization and team restrictions.
public struct CatalogAudience: Codable, Equatable, Sendable {
    public let tiers: [PublisherTier]
    public let organizationID: String?
    public let teamID: String?

    public init(
        tiers: [PublisherTier],
        organizationID: String? = nil,
        teamID: String? = nil
    ) {
        self.tiers = tiers
        self.organizationID = organizationID
        self.teamID = teamID
    }

    fileprivate var valid: Bool {
        !tiers.isEmpty && Set(tiers).count == tiers.count &&
            (organizationID.map(DeclarationRules.isIdentifier) ?? true) &&
            (teamID == nil || organizationID != nil) && (teamID.map(DeclarationRules.isIdentifier) ?? true)
    }

    fileprivate func includes(_ actor: AuthorityActor) -> Bool {
        tiers.contains(actor.tier) && (organizationID == nil || organizationID == actor.organizationID) &&
            (teamID == nil || teamID == actor.teamID)
    }

    fileprivate func includes(_ candidate: CatalogAudience) -> Bool {
        Set(candidate.tiers).isSubset(of: tiers) &&
            (organizationID == nil || organizationID == candidate.organizationID) &&
            (teamID == nil || teamID == candidate.teamID)
    }
}

/// An enrollment issued by the host, bounding publication claims.
public struct PublisherRecord: Codable, Equatable, Sendable {
    public static let schemaID = "workshop-publisher@1"

    public let schema: String
    public let publisherID: String
    public let organizationID: String
    public let namespace: String
    public let tier: PublisherTier
    public let audience: CatalogAudience
    public let allowedOperations: [AuthorityOperation]
    public let policyRevision: UInt64
    public let validFrom: Int64
    public let validUntil: Int64
    public let revoked: Bool

    public init(
        schema: String = PublisherRecord.schemaID,
        publisherID: String,
        organizationID: String,
        namespace: String,
        tier: PublisherTier,
        audience: CatalogAudience,
        allowedOperations: [AuthorityOperation],
        policyRevision: UInt64,
        validFrom: Int64,
        validUntil: Int64,
        revoked: Bool = false
    ) {
        self.schema = schema
        self.publisherID = publisherID
        self.organizationID = organizationID
        self.namespace = namespace
        self.tier = tier
        self.audience = audience
        self.allowedOperations = allowedOperations
        self.policyRevision = policyRevision
        self.validFrom = validFrom
        self.validUntil = validUntil
        self.revoked = revoked
    }

    fileprivate func authorizes(_ release: ReleaseAttestation) -> Bool {
        schema == Self.schemaID && !revoked && validFrom <= release.validFrom && release.validUntil <= validUntil &&
            policyRevision == release.policyRevision && publisherID == release.publisherID &&
            organizationID == release.organizationID && namespace == release.namespace &&
            tier == release.tier && audience.valid && audience.includes(release.audience) &&
            AuthorityScope.validOperations(allowedOperations) &&
            Set(release.allowedOperations).isSubset(of: allowedOperations)
    }
}

/// A pinned Ed25519 public key scoped to one publisher, plugin and channel.
public struct SigningKeyRecord: Codable, Equatable, Sendable {
    public static let schemaID = "workshop-signing-key@1"

    public let schema: String
    public let keyID: String
    public let publicKey: String
    public let publisherID: String
    public let organizationID: String
    public let pluginID: String
    public let namespace: String
    public let channel: String
    public let policyRevision: UInt64
    public let validFrom: Int64
    public let validUntil: Int64
    public let revoked: Bool

    public init(
        schema: String = SigningKeyRecord.schemaID,
        keyID: String,
        publicKey: String,
        publisherID: String,
        organizationID: String,
        pluginID: String,
        namespace: String,
        channel: String,
        policyRevision: UInt64,
        validFrom: Int64,
        validUntil: Int64,
        revoked: Bool = false
    ) {
        self.schema = schema
        self.keyID = keyID
        self.publicKey = publicKey
        self.publisherID = publisherID
        self.organizationID = organizationID
        self.pluginID = pluginID
        self.namespace = namespace
        self.channel = channel
        self.policyRevision = policyRevision
        self.validFrom = validFrom
        self.validUntil = validUntil
        self.revoked = revoked
    }

    fileprivate func covers(_ release: ReleaseAttestation) -> Bool {
        guard let bytes = Data(base64Encoded: publicKey), bytes.count == 32,
              bytes.base64EncodedString() == publicKey else { return false }
        return schema == Self.schemaID && !revoked && validFrom <= release.validFrom && release.validUntil <= validUntil &&
            policyRevision == release.policyRevision && keyID == release.keyID &&
            publisherID == release.publisherID && organizationID == release.organizationID &&
            pluginID == release.pluginID && namespace == release.namespace && channel == release.channel
    }
}

/// Signed release claims. Verify the signature and the referenced bytes before authorization.
public struct ReleaseAttestation: Codable, Equatable, Sendable {
    public static let schemaID = "workshop-release-attestation@1"

    public let schema: String
    public let publisherID: String
    public let organizationID: String
    public let pluginID: String
    public let namespace: String
    public let version: String
    public let channel: String
    public let artifactDigest: String
    public let manifestDigest: String
    public let capabilitiesDigest: String
    public let keyID: String
    public let tier: PublisherTier
    public let audience: CatalogAudience
    public let allowedOperations: [AuthorityOperation]
    public let policyRevision: UInt64
    public let validFrom: Int64
    public let validUntil: Int64

    public init(
        schema: String = ReleaseAttestation.schemaID,
        publisherID: String,
        organizationID: String,
        pluginID: String,
        namespace: String,
        version: String,
        channel: String,
        artifactDigest: String,
        manifestDigest: String,
        capabilitiesDigest: String,
        keyID: String,
        tier: PublisherTier,
        audience: CatalogAudience,
        allowedOperations: [AuthorityOperation],
        policyRevision: UInt64,
        validFrom: Int64,
        validUntil: Int64
    ) {
        self.schema = schema
        self.publisherID = publisherID
        self.organizationID = organizationID
        self.pluginID = pluginID
        self.namespace = namespace
        self.version = version
        self.channel = channel
        self.artifactDigest = artifactDigest
        self.manifestDigest = manifestDigest
        self.capabilitiesDigest = capabilitiesDigest
        self.keyID = keyID
        self.tier = tier
        self.audience = audience
        self.allowedOperations = allowedOperations
        self.policyRevision = policyRevision
        self.validFrom = validFrom
        self.validUntil = validUntil
    }

    /// Checks the claim's structure and half-open UTC validity window in Unix seconds.
    public func isValid(at time: Int64) -> Bool {
        schema == Self.schemaID && policyRevision > 0 && validFrom <= time && time < validUntil &&
            [publisherID, organizationID, namespace, pluginID, channel, keyID].allSatisfy(DeclarationRules.isIdentifier) &&
            pluginID.hasPrefix(namespace + ".") && ReleaseVersion.isExact(version) &&
            [artifactDigest, manifestDigest, capabilitiesDigest].allSatisfy(AuthorityScope.digest) &&
            audience.valid && AuthorityScope.validOperations(allowedOperations)
    }

    /// Binds claims to independently selected records. The caller verifies the signature using this key.
    public func isBound(
        to publisher: PublisherRecord, key: SigningKeyRecord, policyRevision: UInt64, at time: Int64
    ) -> Bool {
        self.policyRevision == policyRevision && isValid(at: time) &&
            publisher.authorizes(self) && key.covers(self)
    }
}

/// A host-issued decision bound to the entire release and a single action.
public struct EntitlementRecord: Codable, Equatable, Sendable {
    public static let schemaID = "workshop-entitlement@1"

    public let schema: String
    public let id: String
    public let effect: AuthorityEffect
    public let request: AuthorityRequest
    public let release: ReleaseAttestation
    public let policyRevision: UInt64
    public let validFrom: Int64
    public let validUntil: Int64
    public let revoked: Bool

    public init(
        schema: String = EntitlementRecord.schemaID,
        id: String,
        effect: AuthorityEffect,
        request: AuthorityRequest,
        release: ReleaseAttestation,
        policyRevision: UInt64,
        validFrom: Int64,
        validUntil: Int64,
        revoked: Bool = false
    ) {
        self.schema = schema
        self.id = id
        self.effect = effect
        self.request = request
        self.release = release
        self.policyRevision = policyRevision
        self.validFrom = validFrom
        self.validUntil = validUntil
        self.revoked = revoked
    }

    fileprivate var valid: Bool {
        schema == Self.schemaID && DeclarationRules.isIdentifier(id) && validFrom < validUntil &&
            policyRevision > 0 && request.valid && release.isValid(at: release.validFrom)
    }

    fileprivate func matches(
        _ candidate: AuthorityRequest, release target: ReleaseAttestation, at time: Int64
    ) -> Bool {
        !revoked && policyRevision == target.policyRevision && validFrom <= time && time < validUntil &&
            request.action == candidate.action && request.environment == candidate.environment &&
            request.operation == candidate.operation && request.actor.covers(candidate.actor) && release == target
    }
}

/// Construct only from authenticated host records, independently of the plugin declaration.
public struct AuthorityPolicy: Codable, Equatable, Sendable {
    public let publisher: PublisherRecord
    public let key: SigningKeyRecord
    public let entitlements: [EntitlementRecord]
    public let policyRevision: UInt64

    public init(
        publisher: PublisherRecord,
        key: SigningKeyRecord,
        entitlements: [EntitlementRecord],
        policyRevision: UInt64
    ) {
        self.publisher = publisher
        self.key = key
        self.entitlements = entitlements
        self.policyRevision = policyRevision
    }

    /// Evaluate one action against a verified release. Previous decisions confer no authority.
    public func allows(_ request: AuthorityRequest, for release: ReleaseAttestation, at time: Int64) -> Bool {
        guard release.isBound(to: publisher, key: key, policyRevision: policyRevision, at: time),
              request.eligible(for: release) else { return false }
        var identifiers = Set<String>()
        var permitted = false
        for entry in entitlements {
            guard entry.valid, identifiers.insert(entry.id).inserted else { return false }
            guard entry.matches(request, release: release, at: time) else { continue }
            if entry.effect == .deny { return false }
            permitted = true
        }
        return permitted
    }
}

private enum AuthorityScope {
    static func digest(_ value: String) -> Bool {
        value.wholeMatch(of: /[0-9a-f]{64}/) != nil
    }

    static func validOperations(_ operations: [AuthorityOperation]) -> Bool {
        Set(operations).count == operations.count && operations.allSatisfy(\.valid)
    }
}
