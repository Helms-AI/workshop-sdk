import Foundation

// MARK: - Normative Models (@helms-ai/collaboration-policy@1)

/// Trust boundary controlling who can join Workshop Agent Bus rooms or share project context.
public enum CollaborationTrustTier: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case localOnly
    case approvedTeam
    case orgDirectory
    case openInvite
}

/// Kind of participant principal listed in a collaboration allowlist.
public enum CollaborationPrincipalKind: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case person
    case agent
    case room
    case organization
}

/// Explicit allowlist or blocklist entry governing collaboration access.
public struct CollaborationAllowlistEntry: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let principalID: String
    public let displayName: String
    public let kind: CollaborationPrincipalKind
    public let allowed: Bool
    public let requireExplicitApproval: Bool
    public let allowedRooms: [String]

    public init(
        id: String,
        principalID: String,
        displayName: String,
        kind: CollaborationPrincipalKind,
        allowed: Bool = true,
        requireExplicitApproval: Bool = true,
        allowedRooms: [String] = []
    ) {
        self.id = id
        self.principalID = principalID
        self.displayName = displayName
        self.kind = kind
        self.allowed = allowed
        self.requireExplicitApproval = requireExplicitApproval
        self.allowedRooms = allowedRooms
    }
}

/// Collaboration policy governing room invitations, remote delegates, and output sharing.
public struct CollaborationPolicy: Codable, Equatable, Hashable, Sendable {
    public let trustTier: CollaborationTrustTier
    public let requireOperatorApprovalForInvites: Bool
    public let allowRemoteTerminalShare: Bool
    public let allowExternalAgents: Bool
    public let redactSecretsBeforePublish: Bool
    public let allowlist: [CollaborationAllowlistEntry]

    public init(
        trustTier: CollaborationTrustTier = .localOnly,
        requireOperatorApprovalForInvites: Bool = true,
        allowRemoteTerminalShare: Bool = false,
        allowExternalAgents: Bool = false,
        redactSecretsBeforePublish: Bool = true,
        allowlist: [CollaborationAllowlistEntry] = []
    ) {
        self.trustTier = trustTier
        self.requireOperatorApprovalForInvites = requireOperatorApprovalForInvites
        self.allowRemoteTerminalShare = allowRemoteTerminalShare
        self.allowExternalAgents = allowExternalAgents
        self.redactSecretsBeforePublish = redactSecretsBeforePublish
        self.allowlist = allowlist
    }

    public static let `default` = CollaborationPolicy()
}

/// Request to evaluate whether a principal may perform a collaboration action in a room or project.
public struct CollaborationAccessRequest: Codable, Equatable, Hashable, Sendable {
    public let projectID: String?
    public let room: String
    public let principalID: String
    public let principalKind: CollaborationPrincipalKind
    public let requestsTerminalShare: Bool

    public init(
        projectID: String? = nil,
        room: String,
        principalID: String,
        principalKind: CollaborationPrincipalKind,
        requestsTerminalShare: Bool = false
    ) {
        self.projectID = projectID
        self.room = room
        self.principalID = principalID
        self.principalKind = principalKind
        self.requestsTerminalShare = requestsTerminalShare
    }
}

/// Fail-closed verdict returned by `CollaborationPolicyPort.evaluateAccess`.
public struct CollaborationAccessVerdict: Codable, Equatable, Hashable, Sendable {
    public let allowed: Bool
    public let requiresOperatorApproval: Bool
    public let matchedEntryID: String?
    public let reason: String
    public let failClosed: Bool

    public init(
        allowed: Bool,
        requiresOperatorApproval: Bool,
        matchedEntryID: String? = nil,
        reason: String,
        failClosed: Bool = false
    ) {
        self.allowed = allowed
        self.requiresOperatorApproval = requiresOperatorApproval
        self.matchedEntryID = matchedEntryID
        self.reason = reason
        self.failClosed = failClosed
    }
}

// MARK: - Fail-Closed Singleton Port (@helms-ai/collaboration-policy@1)

/// Fail-closed singleton port over `@helms-ai/collaboration-policy@1`.
public struct CollaborationPolicyPort: Sendable {
    public static let contract = "@helms-ai/collaboration-policy@1"
    public static let defaultRange = "^1.0.0"

    private struct PolicyUpdateWire: Encodable {
        let projectID: String?
        let policy: CollaborationPolicy
    }

    private struct AllowlistWire: Decodable {
        let entries: [CollaborationAllowlistEntry]
    }

    private struct UpsertEntryWire: Encodable {
        let projectID: String?
        let entry: CollaborationAllowlistEntry
    }

    private struct RemoveEntryWire: Decodable {
        let removed: Bool
        let id: String
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = CollaborationPolicyPort.defaultRange
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.explicitProvider = explicitProvider
        self.range = range
    }

    public func activePlan(requiredFeatures: [String] = []) -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: Self.contract,
            cardinality: "singleton",
            range: range,
            requiredFeatures: requiredFeatures,
            container: container,
            injectedProviders: injectedProviders,
            explicitProvider: explicitProvider
        )
    }

    public func getPolicy(projectID: String? = nil) throws -> CollaborationPolicy {
        let plan = activePlan(requiredFeatures: ["getPolicy"])
        var params: [String: SpiJsonValue] = [:]
        if let projectID {
            params["projectID"] = .string(projectID)
        }
        guard let policy: CollaborationPolicy = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "getPolicy",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/collaboration-policy@1 provider is bound.")
        }
        return policy
    }

    public func setPolicy(projectID: String? = nil, policy: CollaborationPolicy) throws -> CollaborationPolicy {
        let plan = activePlan(requiredFeatures: ["setPolicy"])
        let params = try SpiContractPlanHelper.encodeParams(PolicyUpdateWire(projectID: projectID, policy: policy))
        guard let updated: CollaborationPolicy = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "setPolicy",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/collaboration-policy@1 provider supports setPolicy.")
        }
        return updated
    }

    public func listAllowlist(projectID: String? = nil) throws -> [CollaborationAllowlistEntry] {
        let plan = activePlan(requiredFeatures: ["listAllowlist"])
        var params: [String: SpiJsonValue] = [:]
        if let projectID {
            params["projectID"] = .string(projectID)
        }
        guard let wire: AllowlistWire = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "listAllowlist",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/collaboration-policy@1 provider supports listAllowlist.")
        }
        return wire.entries
    }

    public func upsertAllowlistEntry(
        projectID: String? = nil,
        entry: CollaborationAllowlistEntry
    ) throws -> CollaborationAllowlistEntry {
        let plan = activePlan(requiredFeatures: ["upsertAllowlistEntry"])
        let params = try SpiContractPlanHelper.encodeParams(UpsertEntryWire(projectID: projectID, entry: entry))
        guard let saved: CollaborationAllowlistEntry = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "upsertAllowlistEntry",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/collaboration-policy@1 provider supports upsertAllowlistEntry.")
        }
        return saved
    }

    public func removeAllowlistEntry(projectID: String? = nil, id: String) throws -> Bool {
        let plan = activePlan(requiredFeatures: ["removeAllowlistEntry"])
        var params: [String: SpiJsonValue] = ["id": .string(id)]
        if let projectID {
            params["projectID"] = .string(projectID)
        }
        guard let wire: RemoveEntryWire = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "removeAllowlistEntry",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/collaboration-policy@1 provider supports removeAllowlistEntry.")
        }
        return wire.removed
    }

    /// Evaluates collaboration access fail-closed: unbound or failing providers deny access.
    public func evaluateAccess(_ request: CollaborationAccessRequest) -> CollaborationAccessVerdict {
        let plan = activePlan(requiredFeatures: ["evaluateAccess"])
        do {
            let params = try SpiContractPlanHelper.encodeParams(request)
            guard let verdict: CollaborationAccessVerdict = try SpiContractPlanHelper.invokeSingleton(
                plan: plan,
                container: container,
                op: "evaluateAccess",
                params: params
            ) else {
                return CollaborationAccessVerdict(
                    allowed: false,
                    requiresOperatorApproval: true,
                    matchedEntryID: nil,
                    reason: "No @helms-ai/collaboration-policy@1 provider is bound (fail-closed).",
                    failClosed: true
                )
            }
            return verdict
        } catch {
            return CollaborationAccessVerdict(
                allowed: false,
                requiresOperatorApproval: true,
                matchedEntryID: nil,
                reason: error.localizedDescription,
                failClosed: true
            )
        }
    }
}
