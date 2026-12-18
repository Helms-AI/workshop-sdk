import Foundation

/// Strictly typed, fail-closed Harness SPI consumer port for `ade/invite-target@1`.
/// Content-based routes invitation claims and 1-click connections by `targetContract`
/// (e.g., `agent-messaging@1` for Agent Bus, `sandbox@1`, `mcp-gateway@1`, etc.).
public struct InviteTargetPort: Sendable {
    public static let contract = "ade/invite-target@1"
    public static let defaultRange = "^1.0.0"

    private struct ClaimWirePayload: Decodable {
        let targetContract: String?
        let endpoint: String
        let tlsFingerprint: String?
        let namespace: String
        let room: String?
        let claimId: String
        let scopeMetadata: [String: String]?
        let expiresAt: String
    }

    private struct ConnectionWirePayload: Decodable {
        let connectionId: String
        let targetContract: String?
        let endpoint: String
        let namespace: String
        let room: String?
        let operatorAddress: String
        let credentialRef: String
        let projectScope: String?
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = InviteTargetPort.defaultRange
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.explicitProvider = explicitProvider
        self.range = range
    }

    /// Feature tag convention used for content-based routing by destination contract: `target:<contract>`.
    public static func targetFeature(_ targetContract: String) -> String {
        "target:\(targetContract.trimmingCharacters(in: .whitespacesAndNewlines))"
    }

    /// Resolves the highest-priority enabled provider capable of handling `targetContract`.
    public func activePlan(forTargetContract targetContract: String) -> SpiSelectionPlan {
        let requiredFeature = Self.targetFeature(targetContract)
        let candidates = resolveCandidates(requiredFeatures: [requiredFeature])
        if let match = candidates.selected.first {
            return SpiSelectionPlan(
                contract: Self.contract,
                cardinality: "singleton",
                tier: candidates.tier,
                directive: match.id,
                selected: [match]
            )
        }
        return SpiSelectionPlan(
            contract: Self.contract,
            cardinality: "singleton",
            tier: "fallback",
            directive: "none",
            selected: []
        )
    }

    /// Inviter-side: reserves a one-use, `recipient`-bound claim on the target service without minting credentials.
    public func prepareClaim(
        targetContract: String,
        endpoint: String,
        namespace: String,
        room: String? = nil,
        recipient: InvitationPrincipalRef,
        scopeMetadata: [String: String] = [:],
        ttlSeconds: Int = 86_400
    ) throws -> TargetClaimDescriptor {
        guard recipient.isValid else {
            throw InvitationFrameworkError.invalidEnvelope("Cannot prepare claim for invalid recipient")
        }
        let provider = try selectProvider(forTargetContract: targetContract)
        var params: [String: SpiJsonValue] = [
            "targetContract": .string(targetContract),
            "endpoint": .string(endpoint),
            "namespace": .string(namespace),
            "recipient": recipient.toSpiJson(),
            "ttlSeconds": .int(Int64(max(60, ttlSeconds)))
        ]
        if let room {
            params["room"] = .string(room)
        }
        if !scopeMetadata.isEmpty {
            params["scopeMetadata"] = .object(scopeMetadata.mapValues { .string($0) })
        }

        let response = try invokeFailClosed(provider: provider, op: "prepare-claim", params: params)
        guard let result = response.result else {
            throw InvitationFrameworkError.providerFailure(
                SpiProviderError(code: "INVALID_RESPONSE", message: "Empty prepare-claim payload")
            )
        }
        let decoded = try decodePayload(ClaimWirePayload.self, from: result)
        guard let expiresAt = InvitationISO8601.parse(decoded.expiresAt) else {
            throw InvitationFrameworkError.providerFailure(
                SpiProviderError(code: "INVALID_RESPONSE", message: "Malformed claim expiresAt timestamp")
            )
        }
        let claim = TargetClaimDescriptor(
            targetContract: decoded.targetContract ?? targetContract,
            endpoint: decoded.endpoint,
            tlsFingerprint: decoded.tlsFingerprint,
            namespace: decoded.namespace,
            room: decoded.room ?? room,
            claimId: decoded.claimId,
            scopeMetadata: decoded.scopeMetadata ?? scopeMetadata,
            expiresAt: expiresAt,
            providerId: response.provider ?? provider.id
        )
        guard claim.isValid else {
            throw InvitationFrameworkError.providerFailure(
                SpiProviderError(code: "INVALID_RESPONSE", message: "Target returned incomplete claim descriptor")
            )
        }
        return claim
    }

    /// Recipient-side (Flow B): exchanges a one-use claim + short-lived `IdentityAttestation` for a scoped connection.
    public func redeemClaim(
        claim: TargetClaimDescriptor,
        attestation: IdentityAttestation,
        projectScope: String
    ) throws -> BoundInvitationConnection {
        guard claim.isValid else {
            throw InvitationFrameworkError.invalidEnvelope("Invalid target claim descriptor")
        }
        let provider = try selectProvider(forTargetContract: claim.targetContract)
        let params: [String: SpiJsonValue] = [
            "claim": claim.toSpiJson(),
            "attestation": attestation.toSpiJson(),
            "projectScope": .string(projectScope)
        ]
        let response = try invokeFailClosed(provider: provider, op: "redeem-claim", params: params)
        return try parseConnection(
            response: response,
            providerId: provider.id,
            defaultContract: claim.targetContract,
            defaultProjectScope: projectScope
        )
    }

    /// Recipient-side (Flow A): 1-click direct connect to a selected broker/target using `IdentityAttestation`
    /// without a prior invitation envelope.
    public func directConnect(
        targetContract: String,
        endpoint: String,
        tlsFingerprint: String? = nil,
        namespace: String,
        room: String? = nil,
        attestation: IdentityAttestation,
        projectScope: String
    ) throws -> BoundInvitationConnection {
        let provider = try selectProvider(forTargetContract: targetContract)
        var params: [String: SpiJsonValue] = [
            "targetContract": .string(targetContract),
            "endpoint": .string(endpoint),
            "namespace": .string(namespace),
            "attestation": attestation.toSpiJson(),
            "projectScope": .string(projectScope)
        ]
        if let tlsFingerprint {
            params["tlsFingerprint"] = .string(tlsFingerprint)
        }
        if let room {
            params["room"] = .string(room)
        }
        let response = try invokeFailClosed(provider: provider, op: "direct-connect", params: params)
        return try parseConnection(
            response: response,
            providerId: provider.id,
            defaultContract: targetContract,
            defaultProjectScope: projectScope
        )
    }

    private func parseConnection(
        response: SpiWireResponse,
        providerId: String,
        defaultContract: String,
        defaultProjectScope: String
    ) throws -> BoundInvitationConnection {
        guard let result = response.result else {
            throw InvitationFrameworkError.providerFailure(
                SpiProviderError(code: "INVALID_RESPONSE", message: "Empty target connection payload")
            )
        }
        let decoded = try decodePayload(ConnectionWirePayload.self, from: result)
        guard !decoded.connectionId.isEmpty, !decoded.credentialRef.isEmpty else {
            throw InvitationFrameworkError.providerFailure(
                SpiProviderError(code: "INVALID_RESPONSE", message: "Missing connectionId or credentialRef")
            )
        }
        return BoundInvitationConnection(
            connectionId: decoded.connectionId,
            targetContract: decoded.targetContract ?? defaultContract,
            endpoint: decoded.endpoint,
            namespace: decoded.namespace,
            room: decoded.room,
            operatorAddress: decoded.operatorAddress,
            credentialRef: decoded.credentialRef,
            projectScope: decoded.projectScope ?? defaultProjectScope,
            providerId: response.provider ?? providerId
        )
    }

    private func selectProvider(forTargetContract targetContract: String) throws -> SpiProviderDescriptor {
        guard let provider = activePlan(forTargetContract: targetContract).selected.first else {
            throw InvitationFrameworkError.noMatchingTarget(targetContract: targetContract)
        }
        return provider
    }

    private func resolveCandidates(requiredFeatures: [String]) -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: Self.contract, cardinality: "collection", range: range,
            requiredFeatures: requiredFeatures, container: container,
            injectedProviders: injectedProviders, explicitProvider: explicitProvider
        )
    }

    private func invokeFailClosed(
        provider: SpiProviderDescriptor,
        op: String,
        params: [String: SpiJsonValue]
    ) throws -> SpiWireResponse {
        let response: SpiWireResponse
        do {
            response = try container.transport.invoke(descriptor: provider, op: op, params: params)
        } catch let err as SpiProviderError {
            throw InvitationFrameworkError.providerFailure(err)
        } catch {
            throw InvitationFrameworkError.providerFailure(
                SpiProviderError(code: "TRANSPORT_ERROR", message: error.localizedDescription)
            )
        }
        guard response.ok else {
            let providerError = response.error ?? SpiProviderError(
                code: "PROVIDER_ERROR",
                message: "Provider \(provider.id) rejected \(op)"
            )
            throw InvitationFrameworkError.providerFailure(providerError)
        }
        return response
    }

    private func decodePayload<T: Decodable>(_ type: T.Type, from value: SpiJsonValue) throws -> T {
        do {
            return try value.decode(type)
        } catch {
            throw InvitationFrameworkError.providerFailure(
                SpiProviderError(code: "INVALID_RESPONSE", message: "Failed to decode \(T.self): \(error.localizedDescription)")
            )
        }
    }
}
