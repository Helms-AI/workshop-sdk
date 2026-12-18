import Foundation
import SPIKernel
import Testing

@Suite("Invitation wire contracts")
struct InvitationTests {
    private let address = InvitationPrincipalRef(issuer: "example", subject: "subject", displayHandle: "sample")
    private let endpoint = "https://example.invalid"
    private let now = Date(timeIntervalSince1970: 1_699_999_990)

    private func linkEnvelope(signature: String = "synthetic") -> SignedInviteEnvelope {
        SignedInviteEnvelope(
            inviteId: "sample", correlationId: "correlation", createdAt: now, expiresAt: now.addingTimeInterval(10),
            inviter: Wire.invitationActor, recipient: address, target: Wire.targetClaimDescriptor, signature: signature
        )
    }

    @Test func principalNormalizationAndExpiry() throws {
        let github = InvitationPrincipalRef.github(userId: "42", handle: "renamed")
        let equivalent = InvitationPrincipalRef.oidc(issuer: " HTTPS://GITHUB.COM/ ", subject: "42")
        let different = InvitationPrincipalRef.gitlab(userId: "42")
        let principalSet = Set([github, equivalent, different, .bitbucket(accountId: "42"), .ade(principalId: "42")])
        #expect(principalSet.count == 4)
        #expect(github.routingKey == equivalent.routingKey)
        #expect(github.routingKey != different.routingKey)
        let envelope = linkEnvelope()
        try envelope.validateStructure(at: now)
        #expect(envelope.id == "sample")
        #expect(envelope.canonicalSigningPayload.contains(address.subject))
        #expect(throws: InvitationFrameworkError.expiredEnvelope) {
            try envelope.validateStructure(at: envelope.expiresAt)
        }
        #expect(throws: InvitationFrameworkError.invalidSignature) {
            try linkEnvelope(signature: "").validateStructure(at: now)
        }
        #expect(Wire.identityAttestation.isExpired(at: envelope.expiresAt))
        #expect(InvitationISO8601.parse("2025-03-01T00:00:00.000Z") == InvitationISO8601.parse("2025-03-01T00:00:00Z"))
    }

    @Test func linksAreDataOnly() throws {
        let envelope = linkEnvelope()
        let url = try InviteDeepLinkCodec.encode(envelope)
        #expect(url.scheme == "workshop")
        #expect(try InviteDeepLinkCodec.decode(url) == envelope)
        let legacy = try #require(URL(string: url.absoluteString.replacingOccurrences(of: "workshop:", with: "helms-ade:")))
        #expect(try InviteDeepLinkCodec.decode(legacy) == envelope)
        for raw in ["workshop://other", "workshop://invite?payload=!", "workshop://invite?payload=YmFk"] {
            let invalid = try #require(URL(string: raw))
            #expect(throws: InvitationFrameworkError.self) { try InviteDeepLinkCodec.decode(invalid) }
        }
        let errors: [InvitationFrameworkError] = [
            .invalidEnvelope("reason"), .invalidSignature, .expiredEnvelope, .duplicateInvite("sample"),
            .unmatchedRecipient(expected: address), .hostDenied("denied"), .noMatchingAttestor(issuer: "sample"),
            .noMatchingTarget(targetContract: "sample@1"), .noActiveHooks, .invalidDeepLink("sample"),
            .providerFailure(Wire.spiProviderError)
        ]
        #expect(Set(errors.compactMap(\.errorDescription)).count == errors.count)
    }

    @Test(arguments: Scenario.allCases)
    func hooksDeduplicateAndIsolateFailures(_ scenario: Scenario) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let envelope = linkEnvelope()
        let messages = try JSONDecoder().decode(SpiJsonValue.self, from: encoder.encode([envelope, envelope]))
        let port = try InviteHookPort(container: scenario.catalog(InviteHookPort.contract, replies: [
            "publish": payload(Wire.inviteDeliveryReceipt), "poll": .object(["envelopes": messages]),
            "acknowledge": .bool(true)
        ]), explicitProviders: ["example"])
        if scenario == .offline {
            #expect(throws: InvitationFrameworkError.noActiveHooks) { try port.publish(envelope: envelope) }
        } else {
            let delivery = try port.publish(envelope: envelope)
            #expect(delivery.receipts.count == (scenario == .supplied ? 1 : 0))
            #expect(delivery.failures.count == (scenario == .supplied ? 0 : 1))
        }
        #expect(try port.pollPending(for: []).envelopes.isEmpty)
        #expect(try port.pollPending(for: [address]).envelopes == (scenario == .supplied ? [envelope] : []))
        let failures = port.acknowledge(inviteId: envelope.id, recipient: address, status: .accepted)
        #expect(failures.count == (scenario == .denied ? 1 : 0))
    }

    private func proof(_ audience: String) -> SpiJsonValue {
        .object([
            "token": .string("synthetic"), "audience": .string(audience), "devicePublicKey": .string("sample"),
            "nonce": .string("example"), "issuedAt": .string("2025-03-01T00:00:00Z"),
            "expiresAt": .string("2025-03-01T00:01:00Z")
        ])
    }

    @Test(arguments: Scenario.allCases)
    func attestationNeedsAnExplicitProvider(_ scenario: Scenario) throws {
        let port = try IdentityAttestorPort(container: scenario.catalog(
            IdentityAttestorPort.contract, features: ["issuer:*"],
            replies: ["resolve-principal": payload(address), "mint-attestation": proof("sample")]
        ))
        func attest() throws -> IdentityAttestation {
            try port.mintAttestation(principal: address, audience: "sample", devicePublicKey: "sample", nonce: "example")
        }
        if scenario == .supplied {
            #expect(try port.resolvePrincipal(issuer: "example", handle: "sample") == address)
            #expect(try attest().principal == address)
        } else {
            #expect(throws: InvitationFrameworkError.self) { try port.resolvePrincipal(issuer: "example", handle: "sample") }
            #expect(throws: InvitationFrameworkError.self) { try attest() }
        }
    }

    @Test(arguments: ["audience", "nonce", "devicePublicKey", "subject"])
    func attestationCannotSubstituteRequestFields(_ key: String) throws {
        var fields = try #require(proof("sample").objectValue)
        fields[key] = .string("different")
        let port = IdentityAttestorPort(container: Scenario.supplied.catalog(
            IdentityAttestorPort.contract, features: ["issuer:example"], replies: ["mint-attestation": .object(fields)]
        ))
        #expect(throws: InvitationFrameworkError.self) {
            try port.mintAttestation(principal: address, audience: "sample", devicePublicKey: "sample", nonce: "example")
        }
    }

    @Test(arguments: Scenario.allCases)
    func targetRequiresMatchingContract(_ scenario: Scenario) throws {
        let claim = Wire.targetClaimDescriptor
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let metadata = try JSONDecoder().decode(SpiJsonValue.self, from: encoder.encode(claim))
        let binding = try payload(Wire.boundInvitationConnection)
        let target = InviteTargetPort(container: scenario.catalog(
            InviteTargetPort.contract, features: ["target:sample@1"],
            replies: ["prepare-claim": metadata, "redeem-claim": binding, "direct-connect": binding]
        ))
        func prepare() throws -> TargetClaimDescriptor {
            try target.prepareClaim(
                targetContract: claim.targetContract, endpoint: endpoint, namespace: "namespace",
                room: "room", recipient: address, scopeMetadata: ["project": "sample"]
            )
        }
        func redeem() throws -> BoundInvitationConnection {
            try target.redeemClaim(claim: claim, attestation: Wire.identityAttestation, projectScope: "sample")
        }
        func direct() throws -> BoundInvitationConnection {
            try target.directConnect(
                targetContract: claim.targetContract, endpoint: endpoint, tlsFingerprint: "synthetic",
                namespace: "namespace", room: "room", attestation: Wire.identityAttestation, projectScope: "sample"
            )
        }
        if scenario == .supplied {
            #expect(try prepare().claimId == claim.claimId)
            #expect(try redeem().connectionId == Wire.boundInvitationConnection.connectionId)
            #expect(try direct().providerId == "example")
        } else {
            #expect(throws: InvitationFrameworkError.self) { try prepare() }
            #expect(throws: InvitationFrameworkError.self) { try redeem() }
            #expect(throws: InvitationFrameworkError.self) { try direct() }
        }
    }
}

extension InvitationTests {
    /// Earlier providers may omit envelope metadata and return only operation-specific fields.
    private struct MinimalReplies: SpiTransport {
        let results: [String: SpiJsonValue]

        func invoke(descriptor: SpiProviderDescriptor, op: String, params: [String: SpiJsonValue]) throws -> SpiWireResponse {
            SpiWireResponse(id: op, ok: results[op] != nil, result: results[op])
        }
    }

    private func minimalCatalog(replies: [String: SpiJsonValue]) -> SpiContainer {
        let target = SpiProviderDescriptor(
            contract: InviteTargetPort.contract, contractVersion: "1.0.0", id: "target",
            features: ["target:sample@1"], transport: "static"
        )
        let attestor = SpiProviderDescriptor(
            contract: IdentityAttestorPort.contract, contractVersion: "1.0.0", id: "attestor",
            features: ["issuer:example"], transport: "static"
        )
        return SpiContainer(providers: [target, attestor], transport: MinimalReplies(results: replies))
    }

    @Test func minimalRepliesRetainTheRequestScopeAndSelectedProviders() throws {
        let catalog = minimalCatalog(replies: [
            "resolve-principal": .object(["issuer": .string(address.issuer), "subject": .string(address.subject)]),
            "mint-attestation": proof("sample"),
            "prepare-claim": .object([
                "endpoint": .string(endpoint), "namespace": .string("space"),
                "claimId": .string("example"), "expiresAt": .string("2025-03-01T00:01:00Z")
            ]),
            "redeem-claim": .object([
                "connectionId": .string("connection"), "endpoint": .string(endpoint), "namespace": .string("space"),
                "operatorAddress": .string("example"), "credentialRef": .string("synthetic")
            ])
        ])
        let identity = IdentityAttestorPort(container: catalog)
        let recipient = try identity.resolvePrincipal(issuer: address.issuer, handle: "user")
        #expect(recipient.displayHandle == "user")
        let attestation = try identity.mintAttestation(
            principal: recipient, audience: "sample", devicePublicKey: "sample", nonce: "example"
        )
        #expect(attestation.providerId == "attestor")
        let target = InviteTargetPort(container: catalog)
        let claim = try target.prepareClaim(
            targetContract: "sample@1", endpoint: endpoint, namespace: "space", room: "room",
            recipient: recipient, scopeMetadata: ["project": "example"]
        )
        #expect(claim.targetContract == "sample@1")
        #expect(claim.providerId == "target")
        #expect(claim.room == "room")
        #expect(claim.scopeMetadata == ["project": "example"])
        let connection = try target.redeemClaim(claim: claim, attestation: attestation, projectScope: "example")
        #expect(connection.providerId == "target")
        #expect(connection.targetContract == claim.targetContract)
        #expect(connection.projectScope == "example")
    }

    @Test func rejectionWithoutErrorDetailsStillFailsClosed() {
        let catalog = minimalCatalog(replies: [:])
        let identity = IdentityAttestorPort(container: catalog)
        let target = InviteTargetPort(container: catalog)
        #expect(throws: InvitationFrameworkError.providerFailure(
            .init(code: "PROVIDER_ERROR", message: "Provider attestor rejected resolve-principal")
        )) {
            try identity.resolvePrincipal(issuer: address.issuer, handle: "user")
        }
        #expect(throws: InvitationFrameworkError.providerFailure(
            .init(code: "PROVIDER_ERROR", message: "Provider target rejected prepare-claim")
        )) {
            try target.prepareClaim(targetContract: "sample@1", endpoint: endpoint, namespace: "space", recipient: address)
        }
    }
}
