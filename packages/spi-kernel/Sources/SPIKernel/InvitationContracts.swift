import CryptoKit
import Foundation

/// Canonical, issuer-qualified immutable principal address.
/// Supports native Workshop accounts, GitHub, GitLab, Bitbucket, self-hosted forges, and enterprise OIDC.
/// Invitations and broker claims bind strictly to `(issuer, subject)`, never to mutable handles or emails.
public struct InvitationPrincipalRef: Hashable, Codable, Sendable {
    public let issuer: String
    public let subject: String
    public let displayHandle: String?

    public init(issuer: String, subject: String, displayHandle: String? = nil) {
        self.issuer = Self.normalizeIssuer(issuer)
        self.subject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedHandle = displayHandle?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.displayHandle = (trimmedHandle?.isEmpty == false) ? trimmedHandle : nil
    }

    public static func ade(principalId: String, handle: String? = nil) -> InvitationPrincipalRef {
        InvitationPrincipalRef(issuer: "ade", subject: principalId, displayHandle: handle)
    }

    public static func github(userId: String, handle: String? = nil) -> InvitationPrincipalRef {
        InvitationPrincipalRef(issuer: "https://github.com", subject: userId, displayHandle: handle)
    }

    public static func gitlab(
        host: String = "https://gitlab.com",
        userId: String,
        handle: String? = nil
    ) -> InvitationPrincipalRef {
        InvitationPrincipalRef(issuer: host, subject: userId, displayHandle: handle)
    }

    public static func bitbucket(accountId: String, handle: String? = nil) -> InvitationPrincipalRef {
        InvitationPrincipalRef(issuer: "https://bitbucket.org", subject: accountId, displayHandle: handle)
    }

    public static func oidc(
        issuer: String,
        subject: String,
        handle: String? = nil
    ) -> InvitationPrincipalRef {
        InvitationPrincipalRef(issuer: issuer, subject: subject, displayHandle: handle)
    }

    /// Equality and hashing ignore `displayHandle` because handles are mutable display metadata.
    public static func == (lhs: InvitationPrincipalRef, rhs: InvitationPrincipalRef) -> Bool {
        lhs.issuer == rhs.issuer && lhs.subject == rhs.subject
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(issuer)
        hasher.combine(subject)
    }

    /// Deterministic SHA-256 shard key for O(1) horizontal routing across invite hooks/relays.
    public var routingKey: String {
        let canonical = "\(issuer)\u{0000}\(subject)"
        let digest = SHA256.hash(data: Data(canonical.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public var isValid: Bool {
        !issuer.isEmpty && !subject.isEmpty
    }

    public static func normalizeIssuer(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while value.hasSuffix("/") {
            value.removeLast()
        }
        return value
    }

    func toSpiJson() -> SpiJsonValue {
        var map: [String: SpiJsonValue] = [
            "issuer": .string(issuer),
            "subject": .string(subject)
        ]
        if let displayHandle {
            map["displayHandle"] = .string(displayHandle)
        }
        return .object(map)
    }
}

/// Human or service identity that authored an invitation.
public struct InvitationActor: Codable, Equatable, Sendable {
    public let principal: InvitationPrincipalRef
    public let displayName: String
    public let organization: String?

    public init(
        principal: InvitationPrincipalRef,
        displayName: String,
        organization: String? = nil
    ) {
        self.principal = principal
        self.displayName = displayName
        self.organization = organization
    }
}

/// Short-lived, audience-scoped cryptographic identity proof minted by `ade/identity-attestor@1`.
/// Never carries raw OAuth access or refresh tokens.
public struct IdentityAttestation: Codable, Equatable, Sendable {
    public let token: String
    public let principal: InvitationPrincipalRef
    public let audience: String
    public let devicePublicKey: String
    public let nonce: String
    public let issuedAt: Date
    public let expiresAt: Date
    public let providerId: String?

    public init(
        token: String,
        principal: InvitationPrincipalRef,
        audience: String,
        devicePublicKey: String,
        nonce: String,
        issuedAt: Date,
        expiresAt: Date,
        providerId: String? = nil
    ) {
        self.token = token
        self.principal = principal
        self.audience = audience
        self.devicePublicKey = devicePublicKey
        self.nonce = nonce
        self.issuedAt = issuedAt
        self.expiresAt = expiresAt
        self.providerId = providerId
    }

    public func isExpired(at now: Date = Date()) -> Bool {
        now >= expiresAt
    }

    func toSpiJson() -> SpiJsonValue {
        let formatter = ISO8601DateFormatter()
        var map: [String: SpiJsonValue] = [
            "token": .string(token),
            "principal": principal.toSpiJson(),
            "audience": .string(audience),
            "devicePublicKey": .string(devicePublicKey),
            "nonce": .string(nonce),
            "issuedAt": .string(formatter.string(from: issuedAt)),
            "expiresAt": .string(formatter.string(from: expiresAt))
        ]
        if let providerId {
            map["providerId"] = .string(providerId)
        }
        return .object(map)
    }
}

/// Credential-free description of the destination service and one-use claim reserved by `ade/invite-target@1`.
public struct TargetClaimDescriptor: Codable, Equatable, Sendable {
    public let targetContract: String
    public let endpoint: String
    public let tlsFingerprint: String?
    public let namespace: String
    public let room: String?
    public let claimId: String
    public let scopeMetadata: [String: String]
    public let expiresAt: Date
    public let providerId: String?

    public init(
        targetContract: String,
        endpoint: String,
        tlsFingerprint: String? = nil,
        namespace: String,
        room: String? = nil,
        claimId: String,
        scopeMetadata: [String: String] = [:],
        expiresAt: Date,
        providerId: String? = nil
    ) {
        self.targetContract = targetContract
        self.endpoint = endpoint
        self.tlsFingerprint = tlsFingerprint
        self.namespace = namespace
        self.room = room
        self.claimId = claimId
        self.scopeMetadata = scopeMetadata
        self.expiresAt = expiresAt
        self.providerId = providerId
    }

    public var isValid: Bool {
        !targetContract.isEmpty && !endpoint.isEmpty && !namespace.isEmpty && !claimId.isEmpty
    }

    func toSpiJson() -> SpiJsonValue {
        let formatter = ISO8601DateFormatter()
        var map: [String: SpiJsonValue] = [
            "targetContract": .string(targetContract),
            "endpoint": .string(endpoint),
            "namespace": .string(namespace),
            "claimId": .string(claimId),
            "expiresAt": .string(formatter.string(from: expiresAt))
        ]
        if let tlsFingerprint {
            map["tlsFingerprint"] = .string(tlsFingerprint)
        }
        if let room {
            map["room"] = .string(room)
        }
        if !scopeMetadata.isEmpty {
            map["scopeMetadata"] = .object(scopeMetadata.mapValues { .string($0) })
        }
        if let providerId {
            map["providerId"] = .string(providerId)
        }
        return .object(map)
    }
}

/// EIP Canonical Data Model & Envelope Wrapper carried by every `ade/invite-hook@1` provider.
/// The envelope carries claim metadata without credentials or grants.
public struct SignedInviteEnvelope: Codable, Equatable, Sendable, Identifiable {
    public static let currentVersion = "1.0"

    public let version: String
    public let inviteId: String
    public let correlationId: String
    public let createdAt: Date
    public let expiresAt: Date
    public let inviter: InvitationActor
    public let recipient: InvitationPrincipalRef
    public let target: TargetClaimDescriptor
    public let signature: String
    public let signerKeyId: String?

    public var id: String { inviteId }

    public init(
        version: String = SignedInviteEnvelope.currentVersion,
        inviteId: String = UUID().uuidString,
        correlationId: String = UUID().uuidString,
        createdAt: Date = Date(),
        expiresAt: Date,
        inviter: InvitationActor,
        recipient: InvitationPrincipalRef,
        target: TargetClaimDescriptor,
        signature: String,
        signerKeyId: String? = nil
    ) {
        self.version = version
        self.inviteId = inviteId
        self.correlationId = correlationId
        self.createdAt = createdAt
        self.expiresAt = expiresAt
        self.inviter = inviter
        self.recipient = recipient
        self.target = target
        self.signature = signature
        self.signerKeyId = signerKeyId
    }

    public func isExpired(at now: Date = Date()) -> Bool {
        now >= expiresAt || now >= target.expiresAt
    }

    public func validateStructure(at now: Date = Date()) throws {
        guard !inviteId.isEmpty else {
            throw InvitationFrameworkError.invalidEnvelope("Missing inviteId")
        }
        guard !correlationId.isEmpty else {
            throw InvitationFrameworkError.invalidEnvelope("Missing correlationId")
        }
        guard inviter.principal.isValid else {
            throw InvitationFrameworkError.invalidEnvelope("Invalid inviter principal")
        }
        guard recipient.isValid else {
            throw InvitationFrameworkError.invalidEnvelope("Invalid recipient principal")
        }
        guard target.isValid else {
            throw InvitationFrameworkError.invalidEnvelope("Invalid target claim descriptor")
        }
        guard !signature.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw InvitationFrameworkError.invalidSignature
        }
        guard !isExpired(at: now) else {
            throw InvitationFrameworkError.expiredEnvelope
        }
    }

    /// Canonical UTF-8 payload string covered by `signature`.
    public var canonicalSigningPayload: String {
        let formatter = ISO8601DateFormatter()
        let parts = [
            version,
            inviteId,
            correlationId,
            formatter.string(from: createdAt),
            formatter.string(from: expiresAt),
            inviter.principal.issuer,
            inviter.principal.subject,
            recipient.issuer,
            recipient.subject,
            target.targetContract,
            target.endpoint,
            target.tlsFingerprint ?? "",
            target.namespace,
            target.room ?? "",
            target.claimId
        ]
        return parts.joined(separator: "\n")
    }
}

/// Delivery receipt returned by `ade/invite-hook@1::publish`.
public struct InviteDeliveryReceipt: Codable, Equatable, Sendable {
    public let inviteId: String
    public let delivered: Bool
    public let channel: String
    public let hookProviderId: String
    public let queuedOffline: Bool

    public init(
        inviteId: String,
        delivered: Bool,
        channel: String,
        hookProviderId: String,
        queuedOffline: Bool = false
    ) {
        self.inviteId = inviteId
        self.delivered = delivered
        self.channel = channel
        self.hookProviderId = hookProviderId
        self.queuedOffline = queuedOffline
    }
}

/// Isolated failure captured during multi-hook fan-out or aggregation.
public struct InviteHookFailure: Codable, Equatable, Sendable {
    public let providerId: String
    public let code: String
    public let message: String

    public init(providerId: String, code: String, message: String) {
        self.providerId = providerId
        self.code = code
        self.message = message
    }
}

/// Aggregated result from multi-hook publish fan-out.
public struct InvitePublishSummary: Codable, Equatable, Sendable {
    public let receipts: [InviteDeliveryReceipt]
    public let failures: [InviteHookFailure]

    public init(receipts: [InviteDeliveryReceipt], failures: [InviteHookFailure]) {
        self.receipts = receipts
        self.failures = failures
    }

    public var deliveredAny: Bool {
        receipts.contains(where: \.delivered)
    }
}

/// Aggregated result from polling all active invite hooks (deduplicated by `inviteId`).
public struct InvitePollResult: Codable, Equatable, Sendable {
    public let envelopes: [SignedInviteEnvelope]
    public let failures: [InviteHookFailure]

    public init(envelopes: [SignedInviteEnvelope], failures: [InviteHookFailure]) {
        self.envelopes = envelopes
        self.failures = failures
    }
}

/// Lifecycle acknowledgement sent back to an invite hook.
public enum InviteAckStatus: String, Codable, Equatable, Sendable {
    case accepted
    case declined
    case expired
    case revoked
}

/// Scoped, device-bound connection returned by `ade/invite-target@1` after 1-click acceptance or direct connect.
/// Contains only an opaque `credentialRef` (Keychain/profile pointer), never raw secret material.
public struct BoundInvitationConnection: Codable, Equatable, Sendable {
    public let connectionId: String
    public let targetContract: String
    public let endpoint: String
    public let namespace: String
    public let room: String?
    public let operatorAddress: String
    public let credentialRef: String
    public let projectScope: String
    public let providerId: String?

    public init(
        connectionId: String,
        targetContract: String,
        endpoint: String,
        namespace: String,
        room: String? = nil,
        operatorAddress: String,
        credentialRef: String,
        projectScope: String,
        providerId: String? = nil
    ) {
        self.connectionId = connectionId
        self.targetContract = targetContract
        self.endpoint = endpoint
        self.namespace = namespace
        self.room = room
        self.operatorAddress = operatorAddress
        self.credentialRef = credentialRef
        self.projectScope = projectScope
        self.providerId = providerId
    }
}

/// Explicit host consent decision for an incoming invitation.
public enum InvitationDecision: Equatable, Sendable {
    case approved(projectScope: String, devicePublicKey: String)
    case declined(reason: String? = nil)
}

/// Typed domain errors for the Harness SPI invitation framework.
public enum InvitationFrameworkError: Error, Equatable, Sendable, LocalizedError {
    case invalidEnvelope(String)
    case invalidSignature
    case expiredEnvelope
    case duplicateInvite(String)
    case unmatchedRecipient(expected: InvitationPrincipalRef)
    case hostDenied(String)
    case noMatchingAttestor(issuer: String)
    case noMatchingTarget(targetContract: String)
    case noActiveHooks
    case invalidDeepLink(String)
    case providerFailure(SpiProviderError)

    public var errorDescription: String? {
        switch self {
        case let .invalidEnvelope(detail):
            return "Invalid invitation envelope: \(detail)"
        case .invalidSignature:
            return "Invitation envelope signature verification failed"
        case .expiredEnvelope:
            return "Invitation envelope or claim has expired"
        case let .duplicateInvite(id):
            return "Invitation \(id) has already been processed"
        case let .unmatchedRecipient(expected):
            return "Invitation recipient \(expected.issuer):\(expected.subject) is not linked to the active Workshop profile"
        case let .hostDenied(reason):
            return "Workshop host denied operation: \(reason)"
        case let .noMatchingAttestor(issuer):
            return "No enabled ade/identity-attestor@1 provider handles issuer \(issuer)"
        case let .noMatchingTarget(targetContract):
            return "No enabled ade/invite-target@1 provider handles target contract \(targetContract)"
        case .noActiveHooks:
            return "No enabled ade/invite-hook@1 providers are available"
        case let .invalidDeepLink(detail):
            return "Invalid invitation deep link: \(detail)"
        case let .providerFailure(err):
            return err.localizedDescription
        }
    }
}

/// Portable, credential-free deep-link codec (`workshop://invite?payload=<base64url>`)
/// for Slack, email, QR, or offline invitation handoff into a logged-in Workshop session.
public enum InviteDeepLinkCodec {
    public static let scheme = "workshop"
    public static let legacySchemes: Set<String> = ["helms-ade"]
    public static let host = "invite"

    public static func encode(_ envelope: SignedInviteEnvelope) throws -> URL {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(envelope)
        let encoded = data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        var components = URLComponents()
        components.scheme = scheme
        components.host = host
        components.queryItems = [URLQueryItem(name: "payload", value: encoded)]
        guard let url = components.url else {
            throw InvitationFrameworkError.invalidDeepLink("Unable to construct deep link URL")
        }
        return url
    }

    public static func decode(_ url: URL) throws -> SignedInviteEnvelope {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let incomingScheme = components.scheme?.lowercased(),
              incomingScheme == scheme || legacySchemes.contains(incomingScheme),
              components.host?.lowercased() == host,
              let rawPayload = components.queryItems?.first(where: { $0.name == "payload" })?.value,
              !rawPayload.isEmpty else {
            throw InvitationFrameworkError.invalidDeepLink("Expected workshop://invite?payload=...")
        }
        var base64 = rawPayload
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder != 0 {
            base64.append(String(repeating: "=", count: 4 - remainder))
        }
        guard let data = Data(base64Encoded: base64) else {
            throw InvitationFrameworkError.invalidDeepLink("Malformed base64url payload")
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = InvitationISO8601.dateDecodingStrategy
        do {
            return try decoder.decode(SignedInviteEnvelope.self, from: data)
        } catch {
            throw InvitationFrameworkError.invalidDeepLink("Unable to decode SignedInviteEnvelope")
        }
    }
}

/// Parses ISO-8601 timestamps with or without fractional seconds (e.g. JS `Date.prototype.toISOString()`).
public enum InvitationISO8601 {
    public static func parse(_ raw: String) -> Date? {
        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFractional.date(from: raw) {
            return date
        }
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: raw)
    }

    public static var dateDecodingStrategy: JSONDecoder.DateDecodingStrategy {
        .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            guard let date = parse(raw) else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Invalid ISO-8601 date string: \(raw)"
                )
            }
            return date
        }
    }
}
