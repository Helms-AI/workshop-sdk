import Foundation

// MARK: - Normative Models (@helms-ai/harness-auth@1)

public enum HarnessAuthMethod: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case oauth
    case deviceFlow = "device-flow"
    case apiKey = "api-key"
    case adc
    case multiProvider = "multi-provider"
    case appManaged = "app-managed"
    case localNoAuth = "local-no-auth"
}

public enum HarnessAuthState: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case signedOut = "signed-out"
    case signingIn = "signing-in"
    case awaitingExternalSignIn = "awaiting-external-sign-in"
    case signedIn = "signed-in"
    case expiringSoon = "expiring-soon"
    case expired
    case refreshing
    case externalAppManaged = "external-app-managed"
    case noAuthRequired = "no-auth-required"
    case daemonOffline = "daemon-offline"
    case unavailable
    case error
}

public enum HarnessExpirySource: String, Codable, Equatable, Hashable, Sendable {
    case verified
    case estimated
    case none
}

enum HarnessISODateCodec {
    static func encode(_ date: Date) -> String {
        date.ISO8601Format()
    }

    static func decode(_ raw: String) -> Date? {
        if let withFrac = try? Date(raw, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
            return withFrac
        }
        return try? Date(raw, strategy: Date.ISO8601FormatStyle())
    }
}

public struct HarnessTokenLifecycle: Codable, Equatable, Sendable {
    public let expiresAt: Date?
    public let refreshable: Bool
    public let lastRefreshedAt: Date?
    public let expirySource: HarnessExpirySource

    public init(
        expiresAt: Date? = nil,
        refreshable: Bool = false,
        lastRefreshedAt: Date? = nil,
        expirySource: HarnessExpirySource = .none
    ) {
        self.expiresAt = expiresAt
        self.refreshable = refreshable
        self.lastRefreshedAt = lastRefreshedAt
        self.expirySource = expirySource
    }

    private enum CodingKeys: String, CodingKey {
        case expiresAt
        case refreshable
        case lastRefreshedAt
        case expirySource
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let raw = try container.decodeIfPresent(String.self, forKey: .expiresAt) {
            self.expiresAt = HarnessISODateCodec.decode(raw)
        } else {
            self.expiresAt = nil
        }
        self.refreshable = try container.decodeIfPresent(Bool.self, forKey: .refreshable) ?? false
        if let raw = try container.decodeIfPresent(String.self, forKey: .lastRefreshedAt) {
            self.lastRefreshedAt = HarnessISODateCodec.decode(raw)
        } else {
            self.lastRefreshedAt = nil
        }
        self.expirySource = try container.decodeIfPresent(HarnessExpirySource.self, forKey: .expirySource) ?? .none
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if let expiresAt {
            try container.encode(HarnessISODateCodec.encode(expiresAt), forKey: .expiresAt)
        }
        try container.encode(refreshable, forKey: .refreshable)
        if let lastRefreshedAt {
            try container.encode(HarnessISODateCodec.encode(lastRefreshedAt), forKey: .lastRefreshedAt)
        }
        try container.encode(expirySource, forKey: .expirySource)
    }

    /// Evaluates whether an active session is fresh, expiring soon, or expired.
    public func evaluatedState(now: Date = Date(), expiringLeadTime: TimeInterval = 900) -> HarnessAuthState {
        guard let expiresAt else { return .signedIn }
        if expiresAt <= now {
            return .expired
        }
        if expiresAt.timeIntervalSince(now) <= expiringLeadTime {
            return .expiringSoon
        }
        return .signedIn
    }
}

public struct HarnessAuthCapabilities: Codable, Equatable, Sendable {
    public let supportedMethods: [HarnessAuthMethod]
    public let allowsSimultaneousAuthMethods: Bool
    public let supportsRefreshToken: Bool
    public let supportsAutoRefresh: Bool
    public let supportsMultiProfile: Bool
    public let supportsLogout: Bool
    public let supportsExpiryInspection: Bool

    public init(
        supportedMethods: [HarnessAuthMethod] = [],
        allowsSimultaneousAuthMethods: Bool = false,
        supportsRefreshToken: Bool = false,
        supportsAutoRefresh: Bool = false,
        supportsMultiProfile: Bool = false,
        supportsLogout: Bool = false,
        supportsExpiryInspection: Bool = false
    ) {
        self.supportedMethods = supportedMethods
        self.allowsSimultaneousAuthMethods = allowsSimultaneousAuthMethods
        self.supportsRefreshToken = supportsRefreshToken
        self.supportsAutoRefresh = supportsAutoRefresh
        self.supportsMultiProfile = supportsMultiProfile
        self.supportsLogout = supportsLogout
        self.supportsExpiryInspection = supportsExpiryInspection
    }

    public static let unsupported = HarnessAuthCapabilities()
}

public struct HarnessAuthSubAccount: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let provider: String
    public let label: String
    public let method: HarnessAuthMethod
    public let state: HarnessAuthState
    public let email: String?
    public let plan: String?
    public let workspace: String?
    public let tokenLifecycle: HarnessTokenLifecycle

    public init(
        id: String,
        provider: String,
        label: String,
        method: HarnessAuthMethod,
        state: HarnessAuthState,
        email: String? = nil,
        plan: String? = nil,
        workspace: String? = nil,
        tokenLifecycle: HarnessTokenLifecycle = HarnessTokenLifecycle()
    ) {
        self.id = id
        self.provider = provider
        self.label = label
        self.method = method
        self.state = state
        self.email = email
        self.plan = plan
        self.workspace = workspace
        self.tokenLifecycle = tokenLifecycle
    }
}

public struct HarnessAuthSnapshot: Codable, Equatable, Sendable {
    public let harnessId: String
    public let activeMethod: HarnessAuthMethod?
    public let state: HarnessAuthState
    public let email: String?
    public let displayName: String?
    public let workspace: String?
    public let plan: String?
    public let profileId: String?
    public let tokenLifecycle: HarnessTokenLifecycle
    public let capabilities: HarnessAuthCapabilities
    public let subAccounts: [HarnessAuthSubAccount]
    public let detailMessage: String?
    public let checkedAt: Date

    public init(
        harnessId: String,
        activeMethod: HarnessAuthMethod? = nil,
        state: HarnessAuthState,
        email: String? = nil,
        displayName: String? = nil,
        workspace: String? = nil,
        plan: String? = nil,
        profileId: String? = nil,
        tokenLifecycle: HarnessTokenLifecycle = HarnessTokenLifecycle(),
        capabilities: HarnessAuthCapabilities = .unsupported,
        subAccounts: [HarnessAuthSubAccount] = [],
        detailMessage: String? = nil,
        checkedAt: Date = Date()
    ) {
        self.harnessId = harnessId
        self.activeMethod = activeMethod
        self.state = state
        self.email = email
        self.displayName = displayName
        self.workspace = workspace
        self.plan = plan
        self.profileId = profileId
        self.tokenLifecycle = tokenLifecycle
        self.capabilities = capabilities
        self.subAccounts = subAccounts
        self.detailMessage = detailMessage
        self.checkedAt = checkedAt
    }

    private enum CodingKeys: String, CodingKey {
        case harnessId, activeMethod, state, email, displayName, workspace, plan
        case profileId, tokenLifecycle, capabilities, subAccounts, detailMessage, checkedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.harnessId = try container.decode(String.self, forKey: .harnessId)
        self.activeMethod = try container.decodeIfPresent(HarnessAuthMethod.self, forKey: .activeMethod)
        self.state = try container.decode(HarnessAuthState.self, forKey: .state)
        self.email = try container.decodeIfPresent(String.self, forKey: .email)
        self.displayName = try container.decodeIfPresent(String.self, forKey: .displayName)
        self.workspace = try container.decodeIfPresent(String.self, forKey: .workspace)
        self.plan = try container.decodeIfPresent(String.self, forKey: .plan)
        self.profileId = try container.decodeIfPresent(String.self, forKey: .profileId)
        self.tokenLifecycle = try container.decodeIfPresent(HarnessTokenLifecycle.self, forKey: .tokenLifecycle) ?? HarnessTokenLifecycle()
        self.capabilities = try container.decodeIfPresent(HarnessAuthCapabilities.self, forKey: .capabilities) ?? .unsupported
        self.subAccounts = try container.decodeIfPresent([HarnessAuthSubAccount].self, forKey: .subAccounts) ?? []
        self.detailMessage = try container.decodeIfPresent(String.self, forKey: .detailMessage)
        if let raw = try container.decodeIfPresent(String.self, forKey: .checkedAt),
           let parsed = HarnessISODateCodec.decode(raw) {
            self.checkedAt = parsed
        } else {
            self.checkedAt = Date()
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(harnessId, forKey: .harnessId)
        try container.encodeIfPresent(activeMethod, forKey: .activeMethod)
        try container.encode(state, forKey: .state)
        try container.encodeIfPresent(email, forKey: .email)
        try container.encodeIfPresent(displayName, forKey: .displayName)
        try container.encodeIfPresent(workspace, forKey: .workspace)
        try container.encodeIfPresent(plan, forKey: .plan)
        try container.encodeIfPresent(profileId, forKey: .profileId)
        try container.encode(tokenLifecycle, forKey: .tokenLifecycle)
        try container.encode(capabilities, forKey: .capabilities)
        try container.encode(subAccounts, forKey: .subAccounts)
        try container.encodeIfPresent(detailMessage, forKey: .detailMessage)
        try container.encode(HarnessISODateCodec.encode(checkedAt), forKey: .checkedAt)
    }

    public static func unavailable(harnessId: String, reason: String? = nil) -> HarnessAuthSnapshot {
        HarnessAuthSnapshot(
            harnessId: harnessId,
            state: .unavailable,
            capabilities: .unsupported,
            detailMessage: reason
        )
    }
}

public enum HarnessAuthRefreshOutcome: Codable, Equatable, Sendable {
    case refreshed(HarnessAuthSnapshot)
    case alreadyFresh(HarnessAuthSnapshot)
    case reauthRequired(reason: String, snapshot: HarnessAuthSnapshot)
    case unsupported(reason: String)

    private enum Kind: String, Codable {
        case refreshed
        case alreadyFresh = "already-fresh"
        case reauthRequired = "reauth-required"
        case unsupported
    }

    private enum CodingKeys: String, CodingKey {
        case outcome, snapshot, reason
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(Kind.self, forKey: .outcome)
        switch kind {
        case .refreshed:
            self = .refreshed(try container.decode(HarnessAuthSnapshot.self, forKey: .snapshot))
        case .alreadyFresh:
            self = .alreadyFresh(try container.decode(HarnessAuthSnapshot.self, forKey: .snapshot))
        case .reauthRequired:
            let reason = try container.decodeIfPresent(String.self, forKey: .reason) ?? "Re-authentication required."
            let snapshot = try container.decode(HarnessAuthSnapshot.self, forKey: .snapshot)
            self = .reauthRequired(reason: reason, snapshot: snapshot)
        case .unsupported:
            let reason = try container.decodeIfPresent(String.self, forKey: .reason) ?? "Refresh unsupported."
            self = .unsupported(reason: reason)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .refreshed(let snapshot):
            try container.encode(Kind.refreshed, forKey: .outcome)
            try container.encode(snapshot, forKey: .snapshot)
        case .alreadyFresh(let snapshot):
            try container.encode(Kind.alreadyFresh, forKey: .outcome)
            try container.encode(snapshot, forKey: .snapshot)
        case .reauthRequired(let reason, let snapshot):
            try container.encode(Kind.reauthRequired, forKey: .outcome)
            try container.encode(reason, forKey: .reason)
            try container.encode(snapshot, forKey: .snapshot)
        case .unsupported(let reason):
            try container.encode(Kind.unsupported, forKey: .outcome)
            try container.encode(reason, forKey: .reason)
        }
    }
}

public struct HarnessAuthOperationResult: Codable, Equatable, Sendable {
    public let ok: Bool
    public let snapshot: HarnessAuthSnapshot
    public let outputLog: String
    public let failureReason: String?
    public let verified: Bool

    public init(
        ok: Bool,
        snapshot: HarnessAuthSnapshot,
        outputLog: String = "",
        failureReason: String? = nil,
        verified: Bool = false
    ) {
        self.ok = ok
        self.snapshot = snapshot
        self.outputLog = outputLog
        self.failureReason = failureReason
        self.verified = verified
    }
}

// MARK: - Fallback Strategy

public protocol HarnessAuthFallback: Sendable {
    func capabilities(harnessId: String) async -> HarnessAuthCapabilities
    func status(harnessId: String, profileId: String?) async -> HarnessAuthSnapshot
    func signIn(harnessId: String, profileId: String?, method: HarnessAuthMethod?) async -> HarnessAuthOperationResult
    func refresh(harnessId: String, profileId: String?) async -> HarnessAuthRefreshOutcome
    func signOut(harnessId: String, profileId: String?) async -> HarnessAuthOperationResult
}

public struct DefaultHarnessAuthFallback: HarnessAuthFallback {
    public init() {}

    public func capabilities(harnessId: String) async -> HarnessAuthCapabilities {
        .unsupported
    }

    public func status(harnessId: String, profileId: String?) async -> HarnessAuthSnapshot {
        HarnessAuthSnapshot.unavailable(harnessId: harnessId, reason: "No authentication provider registered for \(harnessId).")
    }

    public func signIn(harnessId: String, profileId: String?, method: HarnessAuthMethod?) async -> HarnessAuthOperationResult {
        let snapshot = HarnessAuthSnapshot.unavailable(harnessId: harnessId, reason: "Sign-in unsupported for \(harnessId).")
        return HarnessAuthOperationResult(ok: false, snapshot: snapshot, failureReason: snapshot.detailMessage, verified: false)
    }

    public func refresh(harnessId: String, profileId: String?) async -> HarnessAuthRefreshOutcome {
        .unsupported(reason: "Token refresh unsupported for \(harnessId).")
    }

    public func signOut(harnessId: String, profileId: String?) async -> HarnessAuthOperationResult {
        let snapshot = HarnessAuthSnapshot.unavailable(harnessId: harnessId, reason: "Sign-out unsupported for \(harnessId).")
        return HarnessAuthOperationResult(ok: false, snapshot: snapshot, failureReason: snapshot.detailMessage, verified: false)
    }
}

// MARK: - Collection Port (@helms-ai/harness-auth@1)

/// Host-authorized, strictly typed collection port for `@helms-ai/harness-auth@1`.
/// Resolves external SPI providers first, then falls back to an injected fallback (e.g. built-in Workshop strategies or static fixtures).
public struct HarnessAuthPort: Sendable {
    public static let contract = "@helms-ai/harness-auth@1"
    public static let defaultRange = "^1.0.0"

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String
    private let fallback: any HarnessAuthFallback

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = HarnessAuthPort.defaultRange,
        fallback: any HarnessAuthFallback = DefaultHarnessAuthFallback()
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.explicitProvider = explicitProvider
        self.range = range
        self.fallback = fallback
    }

    public func activePlan(requiredFeatures: [String] = []) -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: Self.contract, cardinality: "collection", range: range,
            requiredFeatures: requiredFeatures, container: container,
            injectedProviders: injectedProviders, explicitProvider: explicitProvider
        )
    }

    private func invokeFirstHandling(
        op: String,
        params: [String: SpiJsonValue],
        requiredFeatures: [String] = []
    ) throws -> SpiWireResponse? {
        let providers = activePlan(requiredFeatures: requiredFeatures).selected
        for provider in providers {
            let response = try container.transport.invoke(descriptor: provider, op: op, params: params)
            if let error = response.error {
                if error.code == "DENIED" {
                    throw error
                }
                if error.code == "UNSUPPORTED_OP" || error.code == "UNKNOWN_HARNESS" || error.code == "NOT_FOUND" {
                    continue
                }
            }
            if response.ok || response.error != nil {
                return response
            }
        }
        return nil
    }

    private static func makeParams(harnessId: String, profileId: String?, method: HarnessAuthMethod? = nil) -> [String: SpiJsonValue] {
        var params: [String: SpiJsonValue] = ["harnessId": .string(harnessId)]
        if let profileId, !profileId.isEmpty { params["profileId"] = .string(profileId) }
        if let method { params["method"] = .string(method.rawValue) }
        return params
    }

    public func capabilities(harnessId: String) throws -> HarnessAuthCapabilities {
        guard let response = try invokeFirstHandling(
            op: "capabilities",
            params: ["harnessId": .string(harnessId)],
            requiredFeatures: ["capabilities"]
        ) else {
            return .unsupported
        }
        if response.ok, let result = response.result, let decoded = try? result.decode(HarnessAuthCapabilities.self) {
            return decoded
        }
        if let error = response.error, error.code == "DENIED" { throw error }
        return .unsupported
    }

    public func capabilitiesAsync(harnessId: String) async throws -> HarnessAuthCapabilities {
        if let response = try invokeFirstHandling(
            op: "capabilities",
            params: ["harnessId": .string(harnessId)],
            requiredFeatures: ["capabilities"]
        ), response.ok, let result = response.result, let decoded = try? result.decode(HarnessAuthCapabilities.self) {
            return decoded
        }
        return await fallback.capabilities(harnessId: harnessId)
    }

    public func status(harnessId: String, profileId: String? = nil) throws -> HarnessAuthSnapshot {
        let params = Self.makeParams(harnessId: harnessId, profileId: profileId)
        guard let response = try invokeFirstHandling(op: "status", params: params, requiredFeatures: ["status"]) else {
            return .unavailable(harnessId: harnessId, reason: "No authentication provider registered for \(harnessId).")
        }
        if response.ok, let result = response.result, let decoded = try? result.decode(HarnessAuthSnapshot.self) {
            return decoded
        }
        if let error = response.error {
            if error.code == "DENIED" { throw error }
            return .unavailable(harnessId: harnessId, reason: error.message)
        }
        return .unavailable(harnessId: harnessId)
    }

    public func statusAsync(harnessId: String, profileId: String? = nil) async throws -> HarnessAuthSnapshot {
        let params = Self.makeParams(harnessId: harnessId, profileId: profileId)
        if let response = try invokeFirstHandling(op: "status", params: params, requiredFeatures: ["status"]) {
            if response.ok, let result = response.result, let decoded = try? result.decode(HarnessAuthSnapshot.self) {
                return decoded
            }
            if let error = response.error, error.code == "DENIED" { throw error }
        }
        return await fallback.status(harnessId: harnessId, profileId: profileId)
    }

    public func signIn(harnessId: String, profileId: String? = nil, method: HarnessAuthMethod? = nil) throws -> HarnessAuthOperationResult {
        let params = Self.makeParams(harnessId: harnessId, profileId: profileId, method: method)
        guard let response = try invokeFirstHandling(op: "sign-in", params: params, requiredFeatures: ["sign-in"]) else {
            let snap = HarnessAuthSnapshot.unavailable(harnessId: harnessId, reason: "Sign-in unsupported for \(harnessId).")
            return HarnessAuthOperationResult(ok: false, snapshot: snap, failureReason: snap.detailMessage, verified: false)
        }
        if response.ok, let result = response.result, let decoded = try? result.decode(HarnessAuthOperationResult.self) {
            return decoded
        }
        if let error = response.error {
            if error.code == "DENIED" { throw error }
            let snap = HarnessAuthSnapshot.unavailable(harnessId: harnessId, reason: error.message)
            return HarnessAuthOperationResult(ok: false, snapshot: snap, failureReason: error.message, verified: false)
        }
        let snap = HarnessAuthSnapshot.unavailable(harnessId: harnessId)
        return HarnessAuthOperationResult(ok: false, snapshot: snap, failureReason: "Malformed sign-in response.", verified: false)
    }

    public func signInAsync(harnessId: String, profileId: String? = nil, method: HarnessAuthMethod? = nil) async throws -> HarnessAuthOperationResult {
        let params = Self.makeParams(harnessId: harnessId, profileId: profileId, method: method)
        if let response = try invokeFirstHandling(op: "sign-in", params: params, requiredFeatures: ["sign-in"]) {
            if response.ok, let result = response.result, let decoded = try? result.decode(HarnessAuthOperationResult.self) {
                return decoded
            }
            if let error = response.error, error.code == "DENIED" { throw error }
        }
        return await fallback.signIn(harnessId: harnessId, profileId: profileId, method: method)
    }

    public func refresh(harnessId: String, profileId: String? = nil) throws -> HarnessAuthRefreshOutcome {
        let params = Self.makeParams(harnessId: harnessId, profileId: profileId)
        guard let response = try invokeFirstHandling(op: "refresh", params: params, requiredFeatures: ["refresh"]) else {
            return .unsupported(reason: "Token refresh unsupported for \(harnessId).")
        }
        if response.ok, let result = response.result, let decoded = try? result.decode(HarnessAuthRefreshOutcome.self) {
            return decoded
        }
        if let error = response.error {
            if error.code == "DENIED" { throw error }
            return .unsupported(reason: error.message)
        }
        return .unsupported(reason: "Malformed refresh response.")
    }

    public func refreshAsync(harnessId: String, profileId: String? = nil) async throws -> HarnessAuthRefreshOutcome {
        let params = Self.makeParams(harnessId: harnessId, profileId: profileId)
        if let response = try invokeFirstHandling(op: "refresh", params: params, requiredFeatures: ["refresh"]) {
            if response.ok, let result = response.result, let decoded = try? result.decode(HarnessAuthRefreshOutcome.self) {
                return decoded
            }
            if let error = response.error, error.code == "DENIED" { throw error }
        }
        return await fallback.refresh(harnessId: harnessId, profileId: profileId)
    }

    public func signOut(harnessId: String, profileId: String? = nil) throws -> HarnessAuthOperationResult {
        let params = Self.makeParams(harnessId: harnessId, profileId: profileId)
        guard let response = try invokeFirstHandling(op: "sign-out", params: params, requiredFeatures: ["sign-out"]) else {
            let snap = HarnessAuthSnapshot.unavailable(harnessId: harnessId, reason: "Sign-out unsupported for \(harnessId).")
            return HarnessAuthOperationResult(ok: false, snapshot: snap, failureReason: snap.detailMessage, verified: false)
        }
        if response.ok, let result = response.result, let decoded = try? result.decode(HarnessAuthOperationResult.self) {
            return decoded
        }
        if let error = response.error {
            if error.code == "DENIED" { throw error }
            let snap = HarnessAuthSnapshot.unavailable(harnessId: harnessId, reason: error.message)
            return HarnessAuthOperationResult(ok: false, snapshot: snap, failureReason: error.message, verified: false)
        }
        let snap = HarnessAuthSnapshot.unavailable(harnessId: harnessId)
        return HarnessAuthOperationResult(ok: false, snapshot: snap, failureReason: "Malformed sign-out response.", verified: false)
    }

    public func signOutAsync(harnessId: String, profileId: String? = nil) async throws -> HarnessAuthOperationResult {
        let params = Self.makeParams(harnessId: harnessId, profileId: profileId)
        if let response = try invokeFirstHandling(op: "sign-out", params: params, requiredFeatures: ["sign-out"]) {
            if response.ok, let result = response.result, let decoded = try? result.decode(HarnessAuthOperationResult.self) {
                return decoded
            }
            if let error = response.error, error.code == "DENIED" { throw error }
        }
        return await fallback.signOut(harnessId: harnessId, profileId: profileId)
    }
}
