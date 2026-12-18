import Foundation

/// Strictly typed Harness SPI collection port for `ade/invite-hook@1`.
/// Implements EIP Publish-Subscribe fan-out, Aggregator, and Idempotent Receiver across
/// multiple hot-swappable delivery channels (Live Push Relay, Deep Link URI, Forge Hooks, Static Demo).
/// One offline or failing hook never prevents other enabled hooks from delivering or polling.
public struct InviteHookPort: Sendable {
    public static let contract = "ade/invite-hook@1"
    public static let defaultRange = "^1.0.0"

    private struct PublishWirePayload: Decodable {
        let inviteId: String?
        let delivered: Bool
        let channel: String?
        let queuedOffline: Bool?
    }

    private struct PollWirePayload: Decodable {
        let envelopes: [SignedInviteEnvelope]
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProviders: [String]?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProviders: [String]? = nil,
        range: String = InviteHookPort.defaultRange
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.explicitProviders = explicitProviders
        self.range = range
    }

    /// Resolves all enabled hook providers in priority order (collection cardinality).
    public func activePlan(requiredFeatures: [String] = []) -> SpiSelectionPlan {
        let plan = SpiContractPlanHelper.resolve(
            contract: Self.contract, cardinality: "collection", range: range,
            requiredFeatures: requiredFeatures, container: container,
            injectedProviders: injectedProviders, explicitProvider: nil
        )
        guard let explicitProviders else { return plan }
        let requested = Set(explicitProviders)
        return SpiSelectionPlan(
            contract: Self.contract, cardinality: "collection", tier: "explicit",
            directive: explicitProviders.joined(separator: ","),
            selected: plan.selected.filter { requested.contains($0.id) }
        )
    }

    /// Publishes a credential-free `SignedInviteEnvelope` across all selected hook providers with isolated failure handling.
    public func publish(
        envelope: SignedInviteEnvelope,
        requiredFeatures: [String] = []
    ) throws -> InvitePublishSummary {
        let providers = activePlan(requiredFeatures: requiredFeatures).selected
        guard !providers.isEmpty else {
            throw InvitationFrameworkError.noActiveHooks
        }

        let envelopeJson = try encodeISO8601ToSpiJson(envelope)
        let params: [String: SpiJsonValue] = [
            "routingKey": .string(envelope.recipient.routingKey),
            "recipient": envelope.recipient.toSpiJson(),
            "envelope": envelopeJson
        ]

        var receipts: [InviteDeliveryReceipt] = []
        var failures: [InviteHookFailure] = []

        for provider in providers {
            do {
                let response = try container.transport.invoke(descriptor: provider, op: "publish", params: params)
                guard response.ok, let result = response.result else {
                    let err = response.error ?? SpiProviderError(
                        code: "PROVIDER_ERROR",
                        message: "Hook \(provider.id) failed to publish invite"
                    )
                    failures.append(InviteHookFailure(providerId: provider.id, code: err.code, message: err.message))
                    continue
                }
                let decoded = try result.decode(PublishWirePayload.self)
                receipts.append(InviteDeliveryReceipt(
                    inviteId: decoded.inviteId ?? envelope.inviteId,
                    delivered: decoded.delivered,
                    channel: decoded.channel ?? provider.id,
                    hookProviderId: response.provider ?? provider.id,
                    queuedOffline: decoded.queuedOffline ?? false
                ))
            } catch let err as SpiProviderError {
                failures.append(InviteHookFailure(providerId: provider.id, code: err.code, message: err.message))
            } catch {
                failures.append(InviteHookFailure(
                    providerId: provider.id,
                    code: "TRANSPORT_ERROR",
                    message: error.localizedDescription
                ))
            }
        }

        return InvitePublishSummary(receipts: receipts, failures: failures)
    }

    /// Polls all enabled hooks for pending invitations addressed to any of `principals`.
    /// Deduplicates by `inviteId` (Idempotent Receiver) and isolates per-hook errors.
    public func pollPending(
        for principals: [InvitationPrincipalRef],
        requiredFeatures: [String] = []
    ) throws -> InvitePollResult {
        let providers = activePlan(requiredFeatures: requiredFeatures).selected
        guard !providers.isEmpty else {
            return InvitePollResult(envelopes: [], failures: [])
        }

        let validPrincipals = principals.filter(\.isValid)
        guard !validPrincipals.isEmpty else {
            return InvitePollResult(envelopes: [], failures: [])
        }

        let params: [String: SpiJsonValue] = [
            "routingKeys": .array(validPrincipals.map { .string($0.routingKey) }),
            "principals": .array(validPrincipals.map { $0.toSpiJson() })
        ]

        var seenInviteIds: Set<String> = []
        var envelopes: [SignedInviteEnvelope] = []
        var failures: [InviteHookFailure] = []

        for provider in providers {
            do {
                let response = try container.transport.invoke(descriptor: provider, op: "poll", params: params)
                guard response.ok, let result = response.result else {
                    let err = response.error ?? SpiProviderError(
                        code: "PROVIDER_ERROR",
                        message: "Hook \(provider.id) failed to poll pending invites"
                    )
                    failures.append(InviteHookFailure(providerId: provider.id, code: err.code, message: err.message))
                    continue
                }
                let decoded = try decodeISO8601(PollWirePayload.self, from: result)
                for envelope in decoded.envelopes {
                    if seenInviteIds.insert(envelope.inviteId).inserted {
                        envelopes.append(envelope)
                    }
                }
            } catch let err as SpiProviderError {
                failures.append(InviteHookFailure(providerId: provider.id, code: err.code, message: err.message))
            } catch {
                failures.append(InviteHookFailure(
                    providerId: provider.id,
                    code: "TRANSPORT_ERROR",
                    message: error.localizedDescription
                ))
            }
        }

        return InvitePollResult(envelopes: envelopes, failures: failures)
    }

    /// Sends a lifecycle acknowledgement (`.accepted`, `.declined`, `.expired`, `.revoked`) to all active hooks.
    public func acknowledge(
        inviteId: String,
        recipient: InvitationPrincipalRef,
        status: InviteAckStatus
    ) -> [InviteHookFailure] {
        let providers = activePlan().selected
        let params: [String: SpiJsonValue] = [
            "inviteId": .string(inviteId),
            "routingKey": .string(recipient.routingKey),
            "status": .string(status.rawValue)
        ]

        var failures: [InviteHookFailure] = []
        for provider in providers {
            do {
                let response = try container.transport.invoke(descriptor: provider, op: "acknowledge", params: params)
                if !response.ok {
                    let err = response.error ?? SpiProviderError(
                        code: "PROVIDER_ERROR",
                        message: "Hook \(provider.id) rejected acknowledge"
                    )
                    failures.append(InviteHookFailure(providerId: provider.id, code: err.code, message: err.message))
                }
            } catch let err as SpiProviderError {
                failures.append(InviteHookFailure(providerId: provider.id, code: err.code, message: err.message))
            } catch {
                failures.append(InviteHookFailure(
                    providerId: provider.id,
                    code: "TRANSPORT_ERROR",
                    message: error.localizedDescription
                ))
            }
        }
        return failures
    }

    private func encodeISO8601ToSpiJson<T: Encodable>(_ value: T) throws -> SpiJsonValue {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(value)
        return try JSONDecoder().decode(SpiJsonValue.self, from: data)
    }

    private func decodeISO8601<T: Decodable>(_ type: T.Type, from value: SpiJsonValue) throws -> T {
        let data = try JSONEncoder().encode(value)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = InvitationISO8601.dateDecodingStrategy
        return try decoder.decode(type, from: data)
    }
}
