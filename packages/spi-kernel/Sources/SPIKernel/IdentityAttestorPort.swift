import Foundation

/// Strictly typed, fail-closed Harness SPI consumer port for `ade/identity-attestor@1`.
/// Routes identity resolution and short-lived audience-scoped attestation by canonical `issuer`
/// across Workshop native accounts, GitHub, GitLab, Bitbucket, self-hosted forges, and enterprise OIDC.
public struct IdentityAttestorPort: Sendable {
    public static let contract = "ade/identity-attestor@1"
    public static let defaultRange = "^1.0.0"

    private struct ResolveWirePayload: Decodable {
        let issuer: String
        let subject: String
        let displayHandle: String?
    }

    private struct AttestWirePayload: Decodable {
        let token: String
        let issuer: String?
        let subject: String?
        let displayHandle: String?
        let audience: String
        let devicePublicKey: String
        let nonce: String
        let issuedAt: String
        let expiresAt: String
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = IdentityAttestorPort.defaultRange
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.explicitProvider = explicitProvider
        self.range = range
    }

    /// Feature tag convention used for content-based routing by issuer: `issuer:<normalized-issuer>`.
    public static func issuerFeature(_ issuer: String) -> String {
        "issuer:\(InvitationPrincipalRef.normalizeIssuer(issuer))"
    }

    /// Resolves the highest-priority enabled provider capable of handling `issuer`.
    public func activePlan(forIssuer issuer: String) -> SpiSelectionPlan {
        let requiredFeature = Self.issuerFeature(issuer)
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
        // Fallback to a wildcard multi-issuer provider advertising `issuer:*`.
        let wildcard = resolveCandidates(requiredFeatures: ["issuer:*"])
        if let match = wildcard.selected.first {
            return SpiSelectionPlan(
                contract: Self.contract,
                cardinality: "singleton",
                tier: wildcard.tier,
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

    /// Resolves a mutable handle (e.g. `@example`) for a given `issuer` into an immutable `InvitationPrincipalRef`.
    public func resolvePrincipal(
        issuer: String,
        handle: String
    ) throws -> InvitationPrincipalRef {
        let normalizedIssuer = InvitationPrincipalRef.normalizeIssuer(issuer)
        let provider = try selectProvider(forIssuer: normalizedIssuer)
        let response = try invokeFailClosed(
            provider: provider,
            op: "resolve-principal",
            params: [
                "issuer": .string(normalizedIssuer),
                "handle": .string(handle)
            ]
        )
        guard let result = response.result else {
            throw InvitationFrameworkError.providerFailure(
                SpiProviderError(code: "INVALID_RESPONSE", message: "Empty resolve-principal payload")
            )
        }
        let decoded = try decodePayload(ResolveWirePayload.self, from: result)
        let ref = InvitationPrincipalRef(
            issuer: decoded.issuer,
            subject: decoded.subject,
            displayHandle: decoded.displayHandle ?? handle
        )
        guard ref.isValid else {
            throw InvitationFrameworkError.providerFailure(
                SpiProviderError(code: "INVALID_RESPONSE", message: "Resolved principal is missing issuer or subject")
            )
        }
        return ref
    }

    /// Requests an audience-scoped attestation from the injected provider.
    /// Never returns raw OAuth tokens; fails closed if the provider is missing or denies the operation.
    public func mintAttestation(
        principal: InvitationPrincipalRef,
        audience: String,
        devicePublicKey: String,
        nonce: String = UUID().uuidString,
        ttlSeconds: Int = 60
    ) throws -> IdentityAttestation {
        guard principal.isValid else {
            throw InvitationFrameworkError.invalidEnvelope("Cannot attest an invalid principal")
        }
        let clampedTTL = max(10, min(ttlSeconds, 300))
        let provider = try selectProvider(forIssuer: principal.issuer)
        let response = try invokeFailClosed(
            provider: provider,
            op: "mint-attestation",
            params: [
                "principal": principal.toSpiJson(),
                "audience": .string(audience),
                "devicePublicKey": .string(devicePublicKey),
                "nonce": .string(nonce),
                "ttlSeconds": .int(Int64(clampedTTL))
            ]
        )
        guard let result = response.result else {
            throw InvitationFrameworkError.providerFailure(
                SpiProviderError(code: "INVALID_RESPONSE", message: "Empty mint-attestation payload")
            )
        }
        let decoded = try decodePayload(AttestWirePayload.self, from: result)
        guard let issuedAt = InvitationISO8601.parse(decoded.issuedAt),
              let expiresAt = InvitationISO8601.parse(decoded.expiresAt),
              !decoded.token.isEmpty else {
            throw InvitationFrameworkError.providerFailure(
                SpiProviderError(code: "INVALID_RESPONSE", message: "Malformed attestation timestamps or empty token")
            )
        }
        guard decoded.audience == audience, decoded.devicePublicKey == devicePublicKey, decoded.nonce == nonce else {
            throw InvitationFrameworkError.providerFailure(
                SpiProviderError(code: "INVALID_RESPONSE", message: "Attestation does not match the request")
            )
        }
        let attestedPrincipal = InvitationPrincipalRef(
            issuer: decoded.issuer ?? principal.issuer,
            subject: decoded.subject ?? principal.subject,
            displayHandle: decoded.displayHandle ?? principal.displayHandle
        )
        guard attestedPrincipal == principal else {
            throw InvitationFrameworkError.providerFailure(
                SpiProviderError(code: "SUBJECT_MISMATCH", message: "Attested principal does not match requested principal")
            )
        }
        return IdentityAttestation(
            token: decoded.token,
            principal: attestedPrincipal,
            audience: decoded.audience,
            devicePublicKey: decoded.devicePublicKey,
            nonce: decoded.nonce,
            issuedAt: issuedAt,
            expiresAt: expiresAt,
            providerId: response.provider ?? provider.id
        )
    }

    private func selectProvider(forIssuer issuer: String) throws -> SpiProviderDescriptor {
        guard let provider = activePlan(forIssuer: issuer).selected.first else {
            throw InvitationFrameworkError.noMatchingAttestor(issuer: issuer)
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
