import Foundation

// MARK: - Normative Models (@helms-ai/account-pool@1)

/// Ranking criteria used when selecting the next eligible account during failover.
public enum AccountFailoverCriterion: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case quotaHeadroom
    case projectOrder
    case latency
    case cost
}

/// How context transfers when failover moves to another eligible provider.
public enum AccountCrossProviderMode: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case pauseForReview
    case summaryWithApprovedFiles
    case permittedHistory
    case sameProviderOnly
}

/// Membership origin indicating whether an account joined a project directly or via tag inheritance.
public enum AccountMembershipOrigin: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case direct
    case inheritedByTag
}

/// Ordered account membership inside a project's provider pool.
public struct AccountPoolEntry: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String { accountID }
    public let accountID: String
    public let providerID: String
    public let displayName: String
    public let priority: Int
    public let isDefaultForProvider: Bool
    public let origin: AccountMembershipOrigin
    public let matchedTagPath: String?
    public let excluded: Bool
    public let remainingQuotaPercent: Int

    public init(
        accountID: String,
        providerID: String,
        displayName: String,
        priority: Int,
        isDefaultForProvider: Bool = false,
        origin: AccountMembershipOrigin = .direct,
        matchedTagPath: String? = nil,
        excluded: Bool = false,
        remainingQuotaPercent: Int = 100
    ) {
        self.accountID = accountID
        self.providerID = providerID
        self.displayName = displayName
        self.priority = priority
        self.isDefaultForProvider = isDefaultForProvider
        self.origin = origin
        self.matchedTagPath = matchedTagPath
        self.excluded = excluded
        self.remainingQuotaPercent = remainingQuotaPercent
    }
}

/// Project-level failover and cross-provider continuation preferences.
public struct AccountContinuationPolicy: Codable, Equatable, Hashable, Sendable {
    public let preferSameProviderFirst: Bool
    public let primaryCriterion: AccountFailoverCriterion
    public let secondaryCriterion: AccountFailoverCriterion
    public let crossProviderMode: AccountCrossProviderMode
    public let keepLocalOnlyTurnsLocal: Bool

    public init(
        preferSameProviderFirst: Bool = true,
        primaryCriterion: AccountFailoverCriterion = .quotaHeadroom,
        secondaryCriterion: AccountFailoverCriterion = .projectOrder,
        crossProviderMode: AccountCrossProviderMode = .pauseForReview,
        keepLocalOnlyTurnsLocal: Bool = true
    ) {
        self.preferSameProviderFirst = preferSameProviderFirst
        self.primaryCriterion = primaryCriterion
        self.secondaryCriterion = secondaryCriterion
        self.crossProviderMode = crossProviderMode
        self.keepLocalOnlyTurnsLocal = keepLocalOnlyTurnsLocal
    }

    public static let `default` = AccountContinuationPolicy()
}

/// Complete pool configuration for a single project and target.
public struct ProjectAccountPool: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String { "\(projectID):\(target)" }
    public let projectID: String
    public let target: String
    public let entries: [AccountPoolEntry]
    public let continuationPolicy: AccountContinuationPolicy

    public init(
        projectID: String,
        target: String = "mac-local",
        entries: [AccountPoolEntry] = [],
        continuationPolicy: AccountContinuationPolicy = .default
    ) {
        self.projectID = projectID
        self.target = target
        self.entries = entries
        self.continuationPolicy = continuationPolicy
    }

    public static func empty(projectID: String, target: String = "mac-local") -> ProjectAccountPool {
        ProjectAccountPool(projectID: projectID, target: target, entries: [], continuationPolicy: .default)
    }
}

/// Input to dry-run failover routing when an account hits a quota limit or error.
public struct AccountFailoverSimulationRequest: Codable, Equatable, Hashable, Sendable {
    public let projectID: String
    public let target: String
    public let exhaustedAccountIDs: [String]
    public let currentProviderID: String
    public let localOnlyTurn: Bool

    public init(
        projectID: String,
        target: String = "mac-local",
        exhaustedAccountIDs: [String],
        currentProviderID: String,
        localOnlyTurn: Bool = false
    ) {
        self.projectID = projectID
        self.target = target
        self.exhaustedAccountIDs = exhaustedAccountIDs
        self.currentProviderID = currentProviderID
        self.localOnlyTurn = localOnlyTurn
    }
}

/// Deterministic failover routing decision.
public struct AccountFailoverSimulationResult: Codable, Equatable, Hashable, Sendable {
    public let selectedAccountID: String?
    public let selectedProviderID: String?
    public let switchedProvider: Bool
    public let pausedForReview: Bool
    public let exhausted: Bool
    public let reason: String

    public init(
        selectedAccountID: String?,
        selectedProviderID: String?,
        switchedProvider: Bool,
        pausedForReview: Bool,
        exhausted: Bool,
        reason: String
    ) {
        self.selectedAccountID = selectedAccountID
        self.selectedProviderID = selectedProviderID
        self.switchedProvider = switchedProvider
        self.pausedForReview = pausedForReview
        self.exhausted = exhausted
        self.reason = reason
    }
}

// MARK: - Fail-Open Read / Fail-Closed Write Singleton Port (@helms-ai/account-pool@1)

/// Singleton port over `@helms-ai/account-pool@1`.
/// Read and dry-run simulation operations fail open to safe defaults; mutations fail closed when unbound or denied.
public struct AccountPoolPort: Sendable {
    public static let contract = "@helms-ai/account-pool@1"
    public static let defaultRange = "^1.0.0"

    private struct PolicyUpdateWire: Encodable {
        let projectID: String
        let target: String
        let policy: AccountContinuationPolicy
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = AccountPoolPort.defaultRange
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

    public func getPool(projectID: String, target: String = "mac-local") -> ProjectAccountPool {
        let plan = activePlan(requiredFeatures: ["getPool"])
        if let pool: ProjectAccountPool = try? SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "getPool",
            params: [
                "projectID": .string(projectID),
                "target": .string(target)
            ]
        ) {
            return pool
        }
        return .empty(projectID: projectID, target: target)
    }

    public func setPool(_ pool: ProjectAccountPool) throws -> ProjectAccountPool {
        let plan = activePlan(requiredFeatures: ["setPool"])
        let params = try SpiContractPlanHelper.encodeParams(pool)
        guard let updated: ProjectAccountPool = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "setPool",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/account-pool@1 provider supports setPool.")
        }
        return updated
    }

    public func getContinuationPolicy(projectID: String, target: String = "mac-local") -> AccountContinuationPolicy {
        let plan = activePlan(requiredFeatures: ["getContinuationPolicy"])
        if let policy: AccountContinuationPolicy = try? SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "getContinuationPolicy",
            params: [
                "projectID": .string(projectID),
                "target": .string(target)
            ]
        ) {
            return policy
        }
        return .default
    }

    public func setContinuationPolicy(
        projectID: String,
        target: String = "mac-local",
        policy: AccountContinuationPolicy
    ) throws -> AccountContinuationPolicy {
        let plan = activePlan(requiredFeatures: ["setContinuationPolicy"])
        let params = try SpiContractPlanHelper.encodeParams(
            PolicyUpdateWire(projectID: projectID, target: target, policy: policy)
        )
        guard let updated: AccountContinuationPolicy = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "setContinuationPolicy",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/account-pool@1 provider supports setContinuationPolicy.")
        }
        return updated
    }

    public func simulateFailover(_ request: AccountFailoverSimulationRequest) -> AccountFailoverSimulationResult {
        let plan = activePlan(requiredFeatures: ["simulateFailover"])
        if let params = try? SpiContractPlanHelper.encodeParams(request),
           let result: AccountFailoverSimulationResult = try? SpiContractPlanHelper.invokeSingleton(
               plan: plan,
               container: container,
               op: "simulateFailover",
               params: params
           ) {
            return result
        }
        return Self.evaluateFailover(pool: .empty(projectID: request.projectID, target: request.target), request: request)
    }

    /// Deterministic local failover selector used by fixtures and offline fallback.
    public static func evaluateFailover(
        pool: ProjectAccountPool,
        request: AccountFailoverSimulationRequest
    ) -> AccountFailoverSimulationResult {
        let exhausted = Set(request.exhaustedAccountIDs)
        let eligible = pool.entries.filter { entry in
            !entry.excluded && !exhausted.contains(entry.accountID) && entry.remainingQuotaPercent > 0
        }
        if request.localOnlyTurn && pool.continuationPolicy.keepLocalOnlyTurnsLocal {
            let localSame = eligible.filter { $0.providerID == request.currentProviderID }
            guard let chosen = rank(localSame, policy: pool.continuationPolicy).first else {
                return AccountFailoverSimulationResult(
                    selectedAccountID: nil,
                    selectedProviderID: nil,
                    switchedProvider: false,
                    pausedForReview: true,
                    exhausted: true,
                    reason: "Local-only turn cannot fail over to another provider."
                )
            }
            return AccountFailoverSimulationResult(
                selectedAccountID: chosen.accountID,
                selectedProviderID: chosen.providerID,
                switchedProvider: false,
                pausedForReview: false,
                exhausted: false,
                reason: "Selected next local-eligible account \(chosen.displayName)."
            )
        }
        let sameProvider = rank(
            eligible.filter { $0.providerID == request.currentProviderID },
            policy: pool.continuationPolicy
        )
        if pool.continuationPolicy.preferSameProviderFirst, let nextSame = sameProvider.first {
            return AccountFailoverSimulationResult(
                selectedAccountID: nextSame.accountID,
                selectedProviderID: nextSame.providerID,
                switchedProvider: false,
                pausedForReview: false,
                exhausted: false,
                reason: "Continued on same provider with \(nextSame.displayName)."
            )
        }
        if pool.continuationPolicy.crossProviderMode == .sameProviderOnly {
            if let nextSame = sameProvider.first {
                return AccountFailoverSimulationResult(
                    selectedAccountID: nextSame.accountID,
                    selectedProviderID: nextSame.providerID,
                    switchedProvider: false,
                    pausedForReview: false,
                    exhausted: false,
                    reason: "Continued on same provider with \(nextSame.displayName)."
                )
            }
            return AccountFailoverSimulationResult(
                selectedAccountID: nil,
                selectedProviderID: nil,
                switchedProvider: false,
                pausedForReview: true,
                exhausted: true,
                reason: "All accounts for \(request.currentProviderID) are exhausted and cross-provider handoff is disabled."
            )
        }
        guard let chosen = rank(eligible, policy: pool.continuationPolicy).first else {
            return AccountFailoverSimulationResult(
                selectedAccountID: nil,
                selectedProviderID: nil,
                switchedProvider: false,
                pausedForReview: true,
                exhausted: true,
                reason: "All eligible accounts in project \(request.projectID) are exhausted."
            )
        }
        let switched = chosen.providerID != request.currentProviderID
        let shouldPause = switched && pool.continuationPolicy.crossProviderMode == .pauseForReview
        return AccountFailoverSimulationResult(
            selectedAccountID: chosen.accountID,
            selectedProviderID: chosen.providerID,
            switchedProvider: switched,
            pausedForReview: shouldPause,
            exhausted: false,
            reason: switched
                ? "Cross-provider failover candidate \(chosen.displayName) (\(chosen.providerID))."
                : "Selected eligible account \(chosen.displayName)."
        )
    }

    private static func rank(_ entries: [AccountPoolEntry], policy: AccountContinuationPolicy) -> [AccountPoolEntry] {
        entries.sorted { lhs, rhs in
            let primary = compare(lhs, rhs, by: policy.primaryCriterion)
            if primary != 0 {
                return primary < 0
            }
            let secondary = compare(lhs, rhs, by: policy.secondaryCriterion)
            if secondary != 0 {
                return secondary < 0
            }
            if lhs.priority != rhs.priority {
                return lhs.priority < rhs.priority
            }
            return lhs.accountID < rhs.accountID
        }
    }

    private static func compare(_ lhs: AccountPoolEntry, _ rhs: AccountPoolEntry, by criterion: AccountFailoverCriterion) -> Int {
        switch criterion {
        case .quotaHeadroom:
            if lhs.remainingQuotaPercent != rhs.remainingQuotaPercent {
                return lhs.remainingQuotaPercent > rhs.remainingQuotaPercent ? -1 : 1
            }
            return 0
        case .projectOrder, .latency, .cost:
            if lhs.priority != rhs.priority {
                return lhs.priority < rhs.priority ? -1 : 1
            }
            return 0
        }
    }
}
