import Foundation

// MARK: - Normative Models (@helms-ai/github-settings-sync@1)

/// Preferred persistence strategy when saving settings to a GitHub repository.
public enum GitHubSyncSaveMode: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case pullRequest
    case directCommit
    case manualSnapshot
}

/// Target repository location for GitHub settings synchronization.
public struct GitHubSyncTarget: Codable, Equatable, Hashable, Sendable {
    public let repository: String
    public let branch: String
    public let documentPath: String
    public let saveMode: GitHubSyncSaveMode

    public init(
        repository: String,
        branch: String = "main",
        documentPath: String = ".workshop/settings.json",
        saveMode: GitHubSyncSaveMode = .pullRequest
    ) {
        self.repository = repository
        self.branch = branch
        self.documentPath = documentPath
        self.saveMode = saveMode
    }
}

/// Branch protection assessment returned before proposing direct commits or pull requests.
public struct GitHubBranchProtectionStatus: Codable, Equatable, Hashable, Sendable {
    public let repository: String
    public let branch: String
    public let isProtected: Bool
    public let requiresPullRequest: Bool
    public let allowsDirectCommit: Bool
    public let reason: String

    public init(
        repository: String,
        branch: String,
        isProtected: Bool,
        requiresPullRequest: Bool,
        allowsDirectCommit: Bool,
        reason: String
    ) {
        self.repository = repository
        self.branch = branch
        self.isProtected = isProtected
        self.requiresPullRequest = requiresPullRequest
        self.allowsDirectCommit = allowsDirectCommit
        self.reason = reason
    }
}

/// Current synchronization status of a GitHub settings repository target.
public struct GitHubSyncStatus: Codable, Equatable, Hashable, Sendable {
    public let repository: String
    public let branch: String
    public let connected: Bool
    public let lastSyncedRevision: String?
    public let pendingLocalChanges: Int
    public let summary: String

    public init(
        repository: String,
        branch: String,
        connected: Bool,
        lastSyncedRevision: String? = nil,
        pendingLocalChanges: Int = 0,
        summary: String
    ) {
        self.repository = repository
        self.branch = branch
        self.connected = connected
        self.lastSyncedRevision = lastSyncedRevision
        self.pendingLocalChanges = pendingLocalChanges
        self.summary = summary
    }
}

/// Deterministic dry-run plan showing proposed CLI and MCP commands before executing sync.
public struct GitHubSyncPlan: Codable, Equatable, Hashable, Sendable {
    public let target: GitHubSyncTarget
    public let effectiveSaveMode: GitHubSyncSaveMode
    public let settingKeys: [String]
    public let proposedCLIPlan: [String]
    public let proposedMCPTool: String
    public let requiresReview: Bool
    public let warnings: [String]

    public init(
        target: GitHubSyncTarget,
        effectiveSaveMode: GitHubSyncSaveMode,
        settingKeys: [String],
        proposedCLIPlan: [String],
        proposedMCPTool: String,
        requiresReview: Bool,
        warnings: [String] = []
    ) {
        self.target = target
        self.effectiveSaveMode = effectiveSaveMode
        self.settingKeys = settingKeys
        self.proposedCLIPlan = proposedCLIPlan
        self.proposedMCPTool = proposedMCPTool
        self.requiresReview = requiresReview
        self.warnings = warnings
    }
}

/// Authorized sync execution request carrying optimistic revision and idempotency identifiers.
public struct GitHubSyncApplyRequest: Codable, Equatable, Hashable, Sendable {
    public let requestID: String
    public let idempotencyID: String
    public let target: GitHubSyncTarget
    public let settingKeys: [String]
    public let expectedRevision: String?
    public let commitMessage: String

    public init(
        requestID: String,
        idempotencyID: String,
        target: GitHubSyncTarget,
        settingKeys: [String],
        expectedRevision: String? = nil,
        commitMessage: String
    ) {
        self.requestID = requestID
        self.idempotencyID = idempotencyID
        self.target = target
        self.settingKeys = settingKeys
        self.expectedRevision = expectedRevision
        self.commitMessage = commitMessage
    }
}

/// Outcome of executing a GitHub settings sync request.
public struct GitHubSyncApplyResult: Codable, Equatable, Hashable, Sendable {
    public let ok: Bool
    public let saveMode: GitHubSyncSaveMode
    public let revision: String?
    public let pullRequestURL: String?
    public let message: String

    public init(
        ok: Bool,
        saveMode: GitHubSyncSaveMode,
        revision: String? = nil,
        pullRequestURL: String? = nil,
        message: String
    ) {
        self.ok = ok
        self.saveMode = saveMode
        self.revision = revision
        self.pullRequestURL = pullRequestURL
        self.message = message
    }
}

// MARK: - Fail-Closed Singleton Port (@helms-ai/github-settings-sync@1)

/// Fail-closed singleton port over `@helms-ai/github-settings-sync@1`.
public struct GitHubSettingsSyncPort: Sendable {
    public static let contract = "@helms-ai/github-settings-sync@1"
    public static let defaultRange = "^1.0.0"

    private struct PlanRequestWire: Encodable {
        let target: GitHubSyncTarget
        let settingKeys: [String]
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = GitHubSettingsSyncPort.defaultRange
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

    public func inspectStatus(repository: String, branch: String = "main") throws -> GitHubSyncStatus {
        let plan = activePlan(requiredFeatures: ["inspectStatus"])
        guard let result: GitHubSyncStatus = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "inspectStatus",
            params: [
                "repository": .string(repository),
                "branch": .string(branch)
            ]
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/github-settings-sync@1 provider is bound.")
        }
        return result
    }

    public func checkBranchProtection(repository: String, branch: String = "main") throws -> GitHubBranchProtectionStatus {
        let plan = activePlan(requiredFeatures: ["checkBranchProtection"])
        guard let result: GitHubBranchProtectionStatus = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "checkBranchProtection",
            params: [
                "repository": .string(repository),
                "branch": .string(branch)
            ]
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/github-settings-sync@1 provider supports checkBranchProtection.")
        }
        return result
    }

    public func previewSyncPlan(target: GitHubSyncTarget, settingKeys: [String]) throws -> GitHubSyncPlan {
        let plan = activePlan(requiredFeatures: ["previewSyncPlan"])
        let params = try SpiContractPlanHelper.encodeParams(PlanRequestWire(target: target, settingKeys: settingKeys))
        guard let result: GitHubSyncPlan = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "previewSyncPlan",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/github-settings-sync@1 provider supports previewSyncPlan.")
        }
        return result
    }

    public func applySync(_ request: GitHubSyncApplyRequest) throws -> GitHubSyncApplyResult {
        let plan = activePlan(requiredFeatures: ["applySync"])
        let params = try SpiContractPlanHelper.encodeParams(request)
        guard let result: GitHubSyncApplyResult = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "applySync",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/github-settings-sync@1 provider supports applySync.")
        }
        return result
    }
}
