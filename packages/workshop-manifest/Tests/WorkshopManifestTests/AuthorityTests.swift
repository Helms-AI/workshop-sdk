import Foundation
import Testing
import WorkshopManifest

struct AuthorityTests {
    private let read = AuthorityOperation(contractID: "@example/notes@1", version: "1.2.0", operation: "read")
    private let write = AuthorityOperation(contractID: "@example/notes@1", version: "1.2.0", operation: "write")
    private let readers = CatalogAudience(tiers: [.internal, .system])
    private let keyBytes = Data(repeating: 7, count: 32).base64EncodedString()

    private func publisher(
        tier: PublisherTier = .internal, audience: CatalogAudience? = nil, revoked: Bool = false
    ) -> PublisherRecord {
        PublisherRecord(
            publisherID: "publisher-example", organizationID: "org-example", namespace: "example",
            tier: tier, audience: audience ?? readers, allowedOperations: [read],
            policyRevision: 3, validFrom: 5, validUntil: 40, revoked: revoked
        )
    }

    private func key(
        publicKey: String? = nil, channel: String = "stable", revoked: Bool = false
    ) -> SigningKeyRecord {
        SigningKeyRecord(
            keyID: "key-1", publicKey: publicKey ?? keyBytes, publisherID: "publisher-example",
            organizationID: "org-example", pluginID: "example.notes", namespace: "example",
            channel: channel, policyRevision: 3, validFrom: 8, validUntil: 35, revoked: revoked
        )
    }

    private func release(
        tier: PublisherTier = .internal, audience: CatalogAudience? = nil,
        operations: [AuthorityOperation]? = nil, digest: String? = nil, plugin: String = "example.notes",
        version: String = "1.2.3", schema: String = ReleaseAttestation.schemaID
    ) -> ReleaseAttestation {
        ReleaseAttestation(
            schema: schema, publisherID: "publisher-example", organizationID: "org-example",
            pluginID: plugin, namespace: "example", version: version, channel: "stable",
            artifactDigest: digest ?? String(repeating: "a", count: 64),
            manifestDigest: String(repeating: "b", count: 64),
            capabilitiesDigest: String(repeating: "c", count: 64), keyID: "key-1",
            tier: tier, audience: audience ?? readers, allowedOperations: operations ?? [read],
            policyRevision: 3, validFrom: 10, validUntil: 30
        )
    }

    private func request(
        _ action: AuthorityAction = .discover, tier: PublisherTier = .internal,
        actor: String = "person", organization: String = "org-example", team: String? = nil,
        environment: String = "production", operation: AuthorityOperation? = nil
    ) -> AuthorityRequest {
        AuthorityRequest(
            actor: AuthorityActor(actorID: actor, organizationID: organization, tier: tier, teamID: team),
            action: action, environment: environment, operation: operation
        )
    }

    private func grant(
        _ request: AuthorityRequest, for candidate: ReleaseAttestation? = nil, id: String = "access",
        effect: AuthorityEffect = .allow, revoked: Bool = false, revision: UInt64 = 3
    ) -> EntitlementRecord {
        EntitlementRecord(
            id: id, effect: effect, request: request, release: candidate ?? release(),
            policyRevision: revision, validFrom: 12, validUntil: 23, revoked: revoked
        )
    }

    private func policy(
        _ grants: [EntitlementRecord], publisher enrolled: PublisherRecord? = nil
    ) -> AuthorityPolicy {
        AuthorityPolicy(
            publisher: enrolled ?? publisher(), key: key(), entitlements: grants, policyRevision: 3
        )
    }

    @Test(arguments: PublisherTier.allCases)
    func noTierHasImplicitAccess(_ tier: PublisherTier) {
        let audience = CatalogAudience(tiers: [tier])
        let signed = release(tier: tier, audience: audience)
        let enrolled = publisher(tier: tier, audience: audience)
        for action in AuthorityAction.allCases {
            let check = request(action, tier: tier, operation: action == .invoke ? read : nil)
            let allowed = policy([grant(check, for: signed)], publisher: enrolled)
            #expect(!policy([], publisher: enrolled).allows(check, for: signed, at: 15))
            #expect(allowed.allows(check, for: signed, at: 15))
            for other in AuthorityAction.allCases where other != action {
                let unrelated = request(other, tier: tier, operation: other == .invoke ? read : nil)
                #expect(!allowed.allows(unrelated, for: signed, at: 15))
            }
        }
    }

    @Test func preventsSelfPromotionAndOverbroadReleases() {
        let owner = publisher()
        let signer = key()
        #expect(release().isBound(to: owner, key: signer, policyRevision: 3, at: 10))
        #expect(release(operations: []).isBound(to: owner, key: signer, policyRevision: 3, at: 29))
        for candidate in [
            release(tier: .system), release(operations: [write]),
            release(audience: CatalogAudience(tiers: [.external])),
            release(schema: "workshop-release-attestation@2"),
            release(digest: "abc"), release(plugin: "example2.notes"),
            release(plugin: "example.Notes"), release(plugin: "example..notes"), release(version: "latest")
        ] {
            #expect(!candidate.isBound(to: owner, key: signer, policyRevision: 3, at: 15))
        }
        let publish = request(.publish, tier: .system)
        let foreign = request(.publish, organization: "outsider")
        for untrusted in [publish, foreign] {
            #expect(!policy([grant(untrusted)]).allows(untrusted, for: release(), at: 15))
        }
    }

    @Test func requiresCurrentPublisherKeyAndRevision() {
        let signed = release()
        for signer in [
            key(revoked: true), key(channel: "test"), key(publicKey: "bogus"),
            key(publicKey: Data(repeating: 1, count: 31).base64EncodedString())
        ] {
            #expect(!signed.isBound(to: publisher(), key: signer, policyRevision: 3, at: 15))
        }
        #expect(!signed.isBound(to: publisher(revoked: true), key: key(), policyRevision: 3, at: 15))
        #expect(!signed.isBound(to: publisher(), key: key(), policyRevision: 2, at: 15))
        for instant in [Int64(9), 30] {
            #expect(!signed.isBound(to: publisher(), key: key(), policyRevision: 3, at: instant))
        }
    }

    @Test func denyOverridesEvenASpecificTeamAllowInEitherOrder() {
        let scoped = request(.install, team: "red")
        let allow = grant(scoped)
        let deny = grant(request(.install), id: "blocked", effect: .deny)
        for grants in [[allow, deny], [deny, allow], [allow, allow]] {
            #expect(!policy(grants).allows(scoped, for: release(), at: 15))
        }
        let otherTeam = grant(request(.install, team: "blue"), id: "blocked", effect: .deny)
        #expect(policy([allow, otherTeam]).allows(scoped, for: release(), at: 15))
    }

    @Test func noScopeLeaksOrStaleGrants() {
        let exact = request(team: "red")
        let allowed = policy([grant(exact)])
        #expect(allowed.allows(exact, for: release(), at: 12))
        #expect(allowed.allows(exact, for: release(), at: 22))
        for instant in [Int64(11), 23] {
            #expect(!allowed.allows(exact, for: release(), at: instant))
        }
        for stale in [grant(exact, revoked: true), grant(exact, revision: 2)] {
            #expect(!policy([stale]).allows(exact, for: release(), at: 15))
        }
        for other in [
            request(team: "blue"), request(), request(tier: .system, team: "red"),
            request(actor: "other", team: "red"), request(organization: "other", team: "red"),
            request(team: "red", environment: "test")
        ] {
            #expect(!allowed.allows(other, for: release(), at: 15))
        }
        let replaced = release(digest: String(repeating: "d", count: 64))
        #expect(!allowed.allows(exact, for: replaced, at: 15))
    }

    @Test func catalogAudienceCanNarrowToAnotherTenantAndTeamWithExplicitAccess() {
        let target = CatalogAudience(tiers: [.system, .internal], organizationID: "tenant", teamID: "red")
        let scoped = release(audience: target)
        for tier in PublisherTier.allCases {
            let reader = request(tier: tier, organization: "tenant", team: "red")
            let result = policy([grant(reader, for: scoped)]).allows(reader, for: scoped, at: 15)
            #expect(result == (tier != .external))
        }
        for other in [request(team: "red"), request(organization: "tenant", team: "blue")] {
            #expect(!policy([grant(other, for: scoped)]).allows(other, for: scoped, at: 15))
        }
        let teamOnly = publisher(audience: target)
        #expect(!release().isBound(to: teamOnly, key: key(), policyRevision: 3, at: 15))
        let internalOnly = release(audience: CatalogAudience(tiers: [.internal]))
        let system = request(tier: .system)
        #expect(!policy([grant(system, for: internalOnly)]).allows(system, for: internalOnly, at: 15))
    }

    @Test func runtimeRequiresExactOperationAndVersion() {
        let invoke = request(.invoke, operation: read)
        #expect(policy([grant(invoke)]).allows(invoke, for: release(), at: 15))
        for wrong in [
            request(.invoke), request(.invoke, operation: write),
            request(.invoke, operation: AuthorityOperation(contractID: read.contractID, version: "1.2.1", operation: "read")),
            request(.invoke, operation: AuthorityOperation(contractID: "other@1", version: read.version, operation: "read")),
            request(.install, operation: read), request(actor: "*"), request(environment: "")
        ] {
            #expect(!policy([grant(wrong)]).allows(wrong, for: release(), at: 15))
        }
        let consumerOnly = release(operations: [])
        #expect(!policy([grant(invoke, for: consumerOnly)]).allows(invoke, for: consumerOnly, at: 15))
    }

    @Test(arguments: ["detail", "download", "deprecate", "withdraw"])
    func serviceActionsAreIndependentlyAuthorized(_ name: String) throws {
        let action = try #require(AuthorityAction(rawValue: name))
        let check = request(action)
        let allowed = policy([grant(check)])
        #expect(allowed.allows(check, for: release(), at: 15))
        #expect(!allowed.allows(request(.discover), for: release(), at: 15))
        #expect(!allowed.allows(request(.publish), for: release(), at: 15))
        let anotherTenant = request(action, organization: "other")
        let tenantGrant = policy([grant(anotherTenant)])
        let readerAction = name == "detail" || name == "download"
        #expect(tenantGrant.allows(anotherTenant, for: release(), at: 15) == readerAction)
    }

    private func replacing<T: Codable>(
        _ item: T, _ old: String, with new: String
    ) throws -> T {
        let encoded = String(decoding: try ManifestJSON.encode(item), as: UTF8.self)
        try #require(encoded.contains(old))
        let altered = encoded.replacingOccurrences(of: old, with: new)
        return try ManifestJSON.decode(T.self, from: Data(altered.utf8))
    }

    @Test func typedPolicyRoundTripAndUnknownFields() throws {
        let check = request(.invoke, team: "red", operation: read)
        let original = policy([grant(check)])
        let decoded = try ManifestJSON.decode(AuthorityPolicy.self, from: ManifestJSON.encode(original))
        #expect(decoded == original)
        #expect(decoded.allows(check, for: release(), at: 12))
        #expect(throws: ManifestJSON.Failure.unsupported) {
            try replacing(original, #""tier":"internal""#, with: #""tier":"internal","privileged":true"#)
        }
        let invalid = try replacing(grant(check), "workshop-entitlement@1", with: "workshop-entitlement@2")
        #expect(!policy([invalid]).allows(check, for: release(), at: 12))
    }

    @Test func issuerAndKeyMustCoverTheFullSignedWindow() throws {
        let signed = release()
        for issuer in [
            try replacing(publisher(), "workshop-publisher@1", with: "workshop-publisher@2"),
            try replacing(publisher(), "publisher-example", with: "other"),
            try replacing(publisher(), "org-example", with: "other"),
            try replacing(publisher(), #""validFrom":5"#, with: #""validFrom":11"#),
            try replacing(publisher(), #""validUntil":40"#, with: #""validUntil":29"#)
        ] {
            #expect(!signed.isBound(to: issuer, key: key(), policyRevision: 3, at: 15))
        }
        for signer in [
            try replacing(key(), "workshop-signing-key@1", with: "workshop-signing-key@2"),
            try replacing(key(), "org-example", with: "other"),
            try replacing(key(), "publisher-example", with: "forged"),
            try replacing(key(), "example.notes", with: "example.other"),
            try replacing(key(), "key-1", with: "key-2"),
            try replacing(key(), #""validFrom":8"#, with: #""validFrom":11"#),
            try replacing(key(), #""validUntil":35"#, with: #""validUntil":29"#)
        ] {
            #expect(!signed.isBound(to: publisher(), key: signer, policyRevision: 3, at: 15))
        }
    }

    @Test func malformedScopesCannotBroadenClaimsOrDropADeny() {
        let preview = AuthorityOperation(contractID: "example@0.2", version: "0.2.1-beta.3", operation: "notes.get")
        #expect(release(operations: [preview]).isValid(at: 15))
        for candidate in [
            release(plugin: "example. Notes"),
            release(audience: CatalogAudience(tiers: [])),
            release(audience: CatalogAudience(tiers: [.system, .system])),
            release(audience: CatalogAudience(tiers: [.system], teamID: "red")),
            release(audience: CatalogAudience(tiers: [.system], organizationID: "org", teamID: "*")),
            release(operations: [read, read]),
            release(operations: [.init(contractID: "example@0.2", version: "0.3.0", operation: "read")]),
            release(operations: [.init(contractID: "example@1", version: "^1.2.0", operation: "read")]),
            release(operations: [.init(contractID: "example@1", version: "1.2.0", operation: "*")]),
            release(digest: String(repeating: "A", count: 64))
        ] {
            #expect(!candidate.isValid(at: 15))
        }
        let check = request(.install, team: "red")
        for malformed in [
            request(.install, organization: "*"), request(.install, team: ""),
            request(.install, environment: "*"), request(.install, operation: read)
        ] {
            let invalid = grant(malformed, id: "blocked", effect: .deny)
            #expect(!policy([grant(check), invalid]).allows(check, for: release(), at: 15))
        }
    }

    @Test func authorizationCannotChangeTenantOrDropTargetTeam() {
        let audience = CatalogAudience(tiers: [.system], organizationID: "tenant", teamID: "red")
        let signed = release(audience: audience)
        let enrolled = publisher(audience: audience)
        let install = request(.install, tier: .system, organization: "tenant", team: "red")
        let owner = request(.publish, team: "authoring")
        let grants = [grant(owner, for: signed), grant(install, for: signed, id: "installer")]
        let active = policy(grants, publisher: enrolled)
        #expect(active.allows(owner, for: signed, at: 15))
        #expect(active.allows(install, for: signed, at: 15))
        for changed in [
            request(.publish), request(.publish, organization: "tenant", team: "authoring"),
            request(.install, tier: .system, organization: "tenant"),
            request(.install, tier: .system, organization: "tenant", team: "blue"),
            request(.install, tier: .system, organization: "other", team: "red")
        ] {
            #expect(!active.allows(changed, for: signed, at: 15))
        }
        let otherTeam = CatalogAudience(tiers: [.system], organizationID: "tenant", teamID: "blue")
        let otherOrg = CatalogAudience(tiers: [.system], organizationID: "other", teamID: "red")
        for widened in [otherTeam, otherOrg, CatalogAudience(tiers: [.system], organizationID: "tenant")] {
            #expect(!release(audience: widened).isBound(to: enrolled, key: key(), policyRevision: 3, at: 15))
        }
    }
}
