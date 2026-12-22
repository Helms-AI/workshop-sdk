import Foundation

/// Priority tier taxonomy for Northstar roadmap steps and ideas.
public enum NorthstarStepTier: String, Codable, CaseIterable, Sendable {
    case northStar = "north-star"
    case critical
    case veryImportant = "very-important"
    case niceToHave = "nice-to-have"
    case maybeLater = "maybe-later"
    case moonshot
}

/// Planning horizon taxonomy for Northstar roadmap steps.
public enum NorthstarStepHorizon: String, Codable, CaseIterable, Sendable {
    case now
    case next
    case later
    case someday
}

/// Lifecycle status taxonomy for Northstar roadmap steps.
public enum NorthstarStepStatus: String, Codable, CaseIterable, Sendable {
    case idea
    case proposed
    case ready
    case inProgress = "in-progress"
    case blocked
    case shipped
    case parked
    case superseded
}

/// Human steering action applied to an item in the Northstar Idea Bank.
public enum NorthstarIdeaAction: String, Codable, CaseIterable, Sendable {
    case promote
    case deferIdea = "defer"
    case park
}

/// Progress scorecard for a single North Star objective (`NS-*`).
public struct NorthstarObjectiveScore: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let total: Int
    public let shipped: Int
    public let inProgress: Int
    public let ready: Int
    public let blocked: Int
    public let percent: Int
    public let health: String

    public init(
        id: String,
        title: String,
        total: Int,
        shipped: Int,
        inProgress: Int,
        ready: Int,
        blocked: Int,
        percent: Int,
        health: String
    ) {
        self.id = id
        self.title = title
        self.total = total
        self.shipped = shipped
        self.inProgress = inProgress
        self.ready = ready
        self.blocked = blocked
        self.percent = percent
        self.health = health
    }
}

/// Human-owned trajectory summary read from `refs/heads/northstar-roadmap`.
public struct TrajectorySummary: Codable, Equatable, Sendable {
    public let vision: String
    public let nonGoals: [String]
    public let decisionTriggers: [String]
    public let canonicalBranch: String
    public let canonicalSha: String
    public let wikiProjectionState: String

    public init(
        vision: String,
        nonGoals: [String] = [],
        decisionTriggers: [String] = [],
        canonicalBranch: String = "refs/heads/northstar-roadmap",
        canonicalSha: String = "",
        wikiProjectionState: String = "synced"
    ) {
        self.vision = vision
        self.nonGoals = nonGoals
        self.decisionTriggers = decisionTriggers
        self.canonicalBranch = canonicalBranch
        self.canonicalSha = canonicalSha
        self.wikiProjectionState = wikiProjectionState
    }
}

/// Canonical Northstar roadmap step record (`rm-NNN`).
public struct RoadmapStepRecord: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let summary: String
    public let tier: NorthstarStepTier
    public let horizon: NorthstarStepHorizon
    public let status: NorthstarStepStatus
    public let objectiveIDs: [String]
    public let dependsOn: [String]
    public let exitCriteria: [String]
    public let verifiedCriteriaIndices: [Int]
    public let humanPin: Bool
    public let issueNumber: Int?
    public let impact: Int
    public let effort: Int
    public let assignedWorktree: String?
    public let correlatedThreadID: String?

    public init(
        id: String,
        title: String,
        summary: String,
        tier: NorthstarStepTier,
        horizon: NorthstarStepHorizon,
        status: NorthstarStepStatus,
        objectiveIDs: [String] = [],
        dependsOn: [String] = [],
        exitCriteria: [String] = [],
        verifiedCriteriaIndices: [Int] = [],
        humanPin: Bool = false,
        issueNumber: Int? = nil,
        impact: Int = 3,
        effort: Int = 3,
        assignedWorktree: String? = nil,
        correlatedThreadID: String? = nil
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.tier = tier
        self.horizon = horizon
        self.status = status
        self.objectiveIDs = objectiveIDs
        self.dependsOn = dependsOn
        self.exitCriteria = exitCriteria
        self.verifiedCriteriaIndices = verifiedCriteriaIndices
        self.humanPin = humanPin
        self.issueNumber = issueNumber
        self.impact = impact
        self.effort = effort
        self.assignedWorktree = assignedWorktree
        self.correlatedThreadID = correlatedThreadID
    }
}

/// Idea Bank item or tri-agent debate record awaiting human steering.
public struct RoadmapIdeaRecord: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let summary: String
    public let tier: NorthstarStepTier
    public let splitNeedsHuman: Bool
    public let agentPositions: [String: String]
    public let discussionNumber: Int?

    public init(
        id: String,
        title: String,
        summary: String,
        tier: NorthstarStepTier,
        splitNeedsHuman: Bool = false,
        agentPositions: [String: String] = [:],
        discussionNumber: Int? = nil
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.tier = tier
        self.splitNeedsHuman = splitNeedsHuman
        self.agentPositions = agentPositions
        self.discussionNumber = discussionNumber
    }
}

/// Harvested repository reality dossier for drift and verification checks.
public struct RealityDossierSummary: Codable, Equatable, Sendable {
    public let repoSlug: String
    public let harvestedAt: String
    public let recentCommits: [String]
    public let humanPinnedIssues: [String]
    public let readyToVerifyStepIDs: [String]
    public let driftNotes: [String]

    public init(
        repoSlug: String,
        harvestedAt: String,
        recentCommits: [String] = [],
        humanPinnedIssues: [String] = [],
        readyToVerifyStepIDs: [String] = [],
        driftNotes: [String] = []
    ) {
        self.repoSlug = repoSlug
        self.harvestedAt = harvestedAt
        self.recentCommits = recentCommits
        self.humanPinnedIssues = humanPinnedIssues
        self.readyToVerifyStepIDs = readyToVerifyStepIDs
        self.driftNotes = driftNotes
    }
}

/// Cross-project Northstar portfolio rollup row.
public struct PortfolioProjectScorecard: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let projectName: String
    public let repoPath: String
    public let initialized: Bool
    public let objectivesCount: Int
    public let shippedSteps: Int
    public let totalSteps: Int
    public let nowHorizonCount: Int
    public let blockedCount: Int

    public init(
        id: String,
        projectName: String,
        repoPath: String,
        initialized: Bool,
        objectivesCount: Int,
        shippedSteps: Int,
        totalSteps: Int,
        nowHorizonCount: Int,
        blockedCount: Int
    ) {
        self.id = id
        self.projectName = projectName
        self.repoPath = repoPath
        self.initialized = initialized
        self.objectivesCount = objectivesCount
        self.shippedSteps = shippedSteps
        self.totalSteps = totalSteps
        self.nowHorizonCount = nowHorizonCount
        self.blockedCount = blockedCount
    }
}

/// Complete Northstar workspace snapshot returned by `@helms-ai/northstar-roadmap@1`.
public struct NorthstarWorkspaceSnapshot: Codable, Equatable, Sendable {
    public let repoSlug: String
    public let repoPath: String
    public let initialized: Bool
    public let trajectory: TrajectorySummary
    public let objectives: [NorthstarObjectiveScore]
    public let steps: [RoadmapStepRecord]
    public let ideas: [RoadmapIdeaRecord]
    public let providerId: String
    public let usedFallback: Bool

    public init(
        repoSlug: String,
        repoPath: String,
        initialized: Bool,
        trajectory: TrajectorySummary,
        objectives: [NorthstarObjectiveScore],
        steps: [RoadmapStepRecord],
        ideas: [RoadmapIdeaRecord],
        providerId: String,
        usedFallback: Bool
    ) {
        self.repoSlug = repoSlug
        self.repoPath = repoPath
        self.initialized = initialized
        self.trajectory = trajectory
        self.objectives = objectives
        self.steps = steps
        self.ideas = ideas
        self.providerId = providerId
        self.usedFallback = usedFallback
    }
}

/// Typed command payload to add or update a roadmap step.
public struct StepUpsertCommand: Codable, Equatable, Sendable {
    public let id: String?
    public let title: String
    public let summary: String
    public let tier: NorthstarStepTier
    public let horizon: NorthstarStepHorizon
    public let status: NorthstarStepStatus
    public let objectiveIDs: [String]
    public let dependsOn: [String]
    public let exitCriteria: [String]
    public let humanPin: Bool
    public let impact: Int
    public let effort: Int
    public let assignedWorktree: String?
    public let correlatedThreadID: String?

    public init(
        id: String? = nil,
        title: String,
        summary: String,
        tier: NorthstarStepTier,
        horizon: NorthstarStepHorizon,
        status: NorthstarStepStatus,
        objectiveIDs: [String] = [],
        dependsOn: [String] = [],
        exitCriteria: [String] = [],
        humanPin: Bool = false,
        impact: Int = 3,
        effort: Int = 3,
        assignedWorktree: String? = nil,
        correlatedThreadID: String? = nil
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.tier = tier
        self.horizon = horizon
        self.status = status
        self.objectiveIDs = objectiveIDs
        self.dependsOn = dependsOn
        self.exitCriteria = exitCriteria
        self.humanPin = humanPin
        self.impact = impact
        self.effort = effort
        self.assignedWorktree = assignedWorktree
        self.correlatedThreadID = correlatedThreadID
    }
}

/// Typed command payload to record exit-criteria verification and optional shipping transition.
public struct VerifyShipCommand: Codable, Equatable, Sendable {
    public let stepID: String
    public let verifiedCriteriaIndices: [Int]
    public let markShipped: Bool

    public init(
        stepID: String,
        verifiedCriteriaIndices: [Int] = [],
        markShipped: Bool = false
    ) {
        self.stepID = stepID
        self.verifiedCriteriaIndices = verifiedCriteriaIndices
        self.markShipped = markShipped
    }
}

/// Tri-agent planning brief generated for a focus topic and planning horizon.
public struct SwarmPlanBrief: Codable, Equatable, Sendable {
    public let focusTopic: String
    public let targetHorizon: NorthstarStepHorizon
    public let antigravityPrompt: String
    public let claudePrompt: String
    public let codexPrompt: String

    public init(
        focusTopic: String,
        targetHorizon: NorthstarStepHorizon,
        antigravityPrompt: String,
        claudePrompt: String,
        codexPrompt: String
    ) {
        self.focusTopic = focusTopic
        self.targetHorizon = targetHorizon
        self.antigravityPrompt = antigravityPrompt
        self.claudePrompt = claudePrompt
        self.codexPrompt = codexPrompt
    }
}

/// Receipt emitted after DAG validation and optional GitHub surface synchronization.
public struct NorthstarSyncReceipt: Codable, Equatable, Sendable {
    public let ok: Bool
    public let validatedStepCount: Int
    public let acyclicDAG: Bool
    public let criticalPath: [String]
    public let syncedSurfaces: [String]
    public let summary: String

    public init(
        ok: Bool,
        validatedStepCount: Int,
        acyclicDAG: Bool,
        criticalPath: [String] = [],
        syncedSurfaces: [String] = [],
        summary: String
    ) {
        self.ok = ok
        self.validatedStepCount = validatedStepCount
        self.acyclicDAG = acyclicDAG
        self.criticalPath = criticalPath
        self.syncedSurfaces = syncedSurfaces
        self.summary = summary
    }
}

/// Built-in fail-open fallback contract for `@helms-ai/northstar-roadmap@1`.
public protocol NorthstarRoadmapFallback: Sendable {
    func loadWorkspace(repoPath: String?) -> NorthstarWorkspaceSnapshot
    func upsertStep(repoPath: String?, command: StepUpsertCommand) -> NorthstarWorkspaceSnapshot
    func steerIdea(repoPath: String?, ideaID: String, action: NorthstarIdeaAction) -> NorthstarWorkspaceSnapshot
    func verifyAndShip(repoPath: String?, command: VerifyShipCommand) -> NorthstarWorkspaceSnapshot
    func harvestReality(repoPath: String?) -> RealityDossierSummary
    func generateSwarmBrief(repoPath: String?, focusTopic: String, horizon: NorthstarStepHorizon) -> SwarmPlanBrief
    func validateAndSync(repoPath: String?, dryRun: Bool) -> NorthstarSyncReceipt
    func portfolioRollup(projectPaths: [String]) -> [PortfolioProjectScorecard]
}

/// Deterministic offline fallback used when zero `@helms-ai/northstar-roadmap@1` providers are bound.
public struct EmptyNorthstarRoadmapFallback: NorthstarRoadmapFallback, Sendable {
    public static let fallbackProviderId = "builtin-empty-northstar-fallback"

    public init() {}

    public func loadWorkspace(repoPath: String?) -> NorthstarWorkspaceSnapshot {
        let normalizedPath = repoPath ?? ""
        return NorthstarWorkspaceSnapshot(
            repoSlug: Self.deriveRepoSlug(from: repoPath),
            repoPath: normalizedPath,
            initialized: false,
            trajectory: TrajectorySummary(
                vision: "No Northstar provider is currently bound for this workspace.",
                nonGoals: [],
                decisionTriggers: [],
                canonicalBranch: "refs/heads/northstar-roadmap",
                canonicalSha: "",
                wikiProjectionState: "uninitialized"
            ),
            objectives: [],
            steps: [],
            ideas: [],
            providerId: Self.fallbackProviderId,
            usedFallback: true
        )
    }

    public func upsertStep(repoPath: String?, command: StepUpsertCommand) -> NorthstarWorkspaceSnapshot {
        loadWorkspace(repoPath: repoPath)
    }

    public func steerIdea(repoPath: String?, ideaID: String, action: NorthstarIdeaAction) -> NorthstarWorkspaceSnapshot {
        loadWorkspace(repoPath: repoPath)
    }

    public func verifyAndShip(repoPath: String?, command: VerifyShipCommand) -> NorthstarWorkspaceSnapshot {
        loadWorkspace(repoPath: repoPath)
    }

    public func harvestReality(repoPath: String?) -> RealityDossierSummary {
        RealityDossierSummary(
            repoSlug: Self.deriveRepoSlug(from: repoPath),
            harvestedAt: "1970-01-01T00:00:00Z",
            recentCommits: [],
            humanPinnedIssues: [],
            readyToVerifyStepIDs: [],
            driftNotes: ["No Northstar provider bound; reality harvest unavailable."]
        )
    }

    public func generateSwarmBrief(
        repoPath: String?,
        focusTopic: String,
        horizon: NorthstarStepHorizon
    ) -> SwarmPlanBrief {
        return SwarmPlanBrief(
            focusTopic: focusTopic, targetHorizon: horizon, antigravityPrompt: "",
            claudePrompt: "", codexPrompt: ""
        )
    }

    public func validateAndSync(repoPath: String?, dryRun: Bool) -> NorthstarSyncReceipt {
        NorthstarSyncReceipt(
            ok: false,
            validatedStepCount: 0,
            acyclicDAG: false,
            criticalPath: [],
            syncedSurfaces: [],
            summary: dryRun
                ? "No Northstar provider bound; validation unavailable."
                : "No Northstar provider bound; skipped remote sync."
        )
    }

    public func portfolioRollup(projectPaths: [String]) -> [PortfolioProjectScorecard] {
        projectPaths.map { path in
            let name = Self.deriveProjectName(from: path)
            return PortfolioProjectScorecard(
                id: path,
                projectName: name,
                repoPath: path,
                initialized: false,
                objectivesCount: 0,
                shippedSteps: 0,
                totalSteps: 0,
                nowHorizonCount: 0,
                blockedCount: 0
            )
        }
    }

    private static func deriveRepoSlug(from repoPath: String?) -> String {
        guard let repoPath, !repoPath.isEmpty else {
            return "workspace/uninitialized"
        }
        return repoPath.split(separator: "/").suffix(2).joined(separator: "/")
    }

    private static func deriveProjectName(from path: String) -> String {
        path.split(separator: "/").last.map(String.init) ?? path
    }
}

/// Strictly typed fail-open singleton SPI port for `@helms-ai/northstar-roadmap@1`.
public struct NorthstarRoadmapPort: Sendable {
    public static let contract = "@helms-ai/northstar-roadmap@1"
    public static let defaultRange = "^1.0.0"

    private struct WorkspaceWirePayload: Decodable {
        let repoSlug: String
        let repoPath: String
        let initialized: Bool
        let trajectory: TrajectorySummary
        let objectives: [NorthstarObjectiveScore]
        let steps: [RoadmapStepRecord]
        let ideas: [RoadmapIdeaRecord]
        let providerId: String?
        let usedFallback: Bool?
    }

    private struct PortfolioWirePayload: Decodable {
        let projects: [PortfolioProjectScorecard]
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String
    private let fallback: any NorthstarRoadmapFallback

    public init(
        container: SpiContainer = SpiContainer(),
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = NorthstarRoadmapPort.defaultRange,
        fallback: (any NorthstarRoadmapFallback)? = nil
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.explicitProvider = explicitProvider
        self.range = range
        self.fallback = fallback ?? EmptyNorthstarRoadmapFallback()
    }

    public func activePlan() -> SpiSelectionPlan {
        activePlan(requiredFeatures: [])
    }

    public func activePlan(requiredFeatures: [String]) -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: Self.contract, cardinality: "singleton", range: range,
            requiredFeatures: requiredFeatures, container: container,
            injectedProviders: injectedProviders, explicitProvider: explicitProvider
        )
    }

    public func loadWorkspace(repoPath: String? = nil) -> NorthstarWorkspaceSnapshot {
        confirmedWorkspace(repoPath: repoPath) ?? fallback.loadWorkspace(repoPath: repoPath)
    }

    /// Adds or updates a step, and reports a refusal with its code.
    public func editStep(repoPath: String? = nil, command: StepUpsertCommand) -> NorthstarEditOutcome {
        var params: [String: SpiJsonValue] = [:]
        if let encoded = try? SpiJsonValue.fromEncodable(command) {
            params["command"] = encoded
        }
        return edit(op: "upsert_step", repoPath: repoPath, params: params) {
            fallback.upsertStep(repoPath: repoPath, command: command)
        }
    }

    /// Steers an idea, and reports a refusal with its code.
    public func editIdea(
        repoPath: String? = nil, ideaID: String, action: NorthstarIdeaAction
    ) -> NorthstarEditOutcome {
        edit(op: "steer_idea", repoPath: repoPath, params: [
            "ideaID": .string(ideaID), "action": .string(action.rawValue)
        ]) {
            fallback.steerIdea(repoPath: repoPath, ideaID: ideaID, action: action)
        }
    }

    /// Records verified criteria, and reports a refusal with its code.
    public func editVerification(repoPath: String? = nil, command: VerifyShipCommand) -> NorthstarEditOutcome {
        var params: [String: SpiJsonValue] = [:]
        if let encoded = try? SpiJsonValue.fromEncodable(command) {
            params["command"] = encoded
        }
        return edit(op: "verify_ship", repoPath: repoPath, params: params) {
            fallback.verifyAndShip(repoPath: repoPath, command: command)
        }
    }

    public func upsertStep(repoPath: String? = nil, command: StepUpsertCommand) -> NorthstarWorkspaceSnapshot {
        workspace(after: editStep(repoPath: repoPath, command: command), repoPath: repoPath)
    }

    public func steerIdea(
        repoPath: String? = nil,
        ideaID: String,
        action: NorthstarIdeaAction
    ) -> NorthstarWorkspaceSnapshot {
        workspace(after: editIdea(repoPath: repoPath, ideaID: ideaID, action: action), repoPath: repoPath)
    }

    public func verifyAndShip(repoPath: String? = nil, command: VerifyShipCommand) -> NorthstarWorkspaceSnapshot {
        workspace(after: editVerification(repoPath: repoPath, command: command), repoPath: repoPath)
    }

    /// An edit that did not succeed changes nothing here, so show the saved workspace again.
    private func workspace(after outcome: NorthstarEditOutcome, repoPath: String?) -> NorthstarWorkspaceSnapshot {
        if case .saved(let snapshot, _) = outcome { return snapshot }
        return loadWorkspace(repoPath: repoPath)
    }

    /// Only a roadmap without a provider uses the fallback. A provider's failed edit is never repeated there.
    private func edit(
        op: String, repoPath: String?, params: [String: SpiJsonValue], withoutProvider: () -> NorthstarWorkspaceSnapshot
    ) -> NorthstarEditOutcome {
        guard let provider = activePlan().selected.first else {
            let snapshot = withoutProvider()
            return snapshot.initialized ? .saved(snapshot, nil) : .unavailable
        }
        var params = params
        if let repoPath {
            params["repoPath"] = .string(repoPath)
        }
        let response: SpiWireResponse
        do {
            response = try container.transport.invoke(descriptor: provider, op: op, params: params)
        } catch let error as SpiProviderError {
            return .refused(error)
        } catch {
            return .unavailable
        }
        if !response.ok, let error = response.error { return .refused(error) }
        if response.ok, let changes = try? response.result?.decode(NorthstarChangeSet.self) {
            // The host saved these changes before it replied. Load them with fresh scores.
            guard let saved = confirmedWorkspace(repoPath: repoPath) else { return .unavailable }
            return .saved(saved, changes)
        }
        guard let snapshot = decodeWorkspace(from: response) else { return .unavailable }
        return .saved(snapshot, nil)
    }

    private func confirmedWorkspace(repoPath: String?) -> NorthstarWorkspaceSnapshot? {
        var params: [String: SpiJsonValue] = [:]
        if let repoPath {
            params["repoPath"] = .string(repoPath)
        }
        return invoke(op: "load_workspace", params: params).flatMap(decodeWorkspace)
    }

    public func harvestReality(repoPath: String? = nil) -> RealityDossierSummary {
        var params: [String: SpiJsonValue] = [:]
        if let repoPath {
            params["repoPath"] = .string(repoPath)
        }
        guard let response = invoke(op: "harvest_reality", params: params),
              response.ok,
              let result = response.result,
              let dossier = try? result.decode(RealityDossierSummary.self) else {
            return fallback.harvestReality(repoPath: repoPath)
        }
        return dossier
    }

    public func generateSwarmBrief(
        repoPath: String? = nil,
        focusTopic: String,
        horizon: NorthstarStepHorizon
    ) -> SwarmPlanBrief {
        var params: [String: SpiJsonValue] = [
            "focusTopic": .string(focusTopic),
            "horizon": .string(horizon.rawValue)
        ]
        if let repoPath {
            params["repoPath"] = .string(repoPath)
        }
        guard let response = invoke(op: "generate_swarm_brief", params: params),
              response.ok,
              let result = response.result,
              let brief = try? result.decode(SwarmPlanBrief.self) else {
            return fallback.generateSwarmBrief(repoPath: repoPath, focusTopic: focusTopic, horizon: horizon)
        }
        return brief
    }

    public func validateAndSync(repoPath: String? = nil, dryRun: Bool = false) -> NorthstarSyncReceipt {
        var params: [String: SpiJsonValue] = [
            "dryRun": .bool(dryRun)
        ]
        if let repoPath {
            params["repoPath"] = .string(repoPath)
        }
        guard let response = invoke(op: "validate_and_sync", params: params) else {
            return fallback.validateAndSync(repoPath: repoPath, dryRun: dryRun)
        }
        if response.ok,
           let result = response.result,
           let receipt = try? result.decode(NorthstarSyncReceipt.self) {
            return receipt
        }
        if let error = response.error {
            return NorthstarSyncReceipt(
                ok: false,
                validatedStepCount: 0,
                acyclicDAG: error.code != "DAG_CYCLE",
                criticalPath: [],
                syncedSurfaces: [],
                summary: error.message
            )
        }
        return fallback.validateAndSync(repoPath: repoPath, dryRun: dryRun)
    }

    public func portfolioRollup(projectPaths: [String]) -> [PortfolioProjectScorecard] {
        let params: [String: SpiJsonValue] = [
            "projectPaths": .array(projectPaths.map { .string($0) })
        ]
        guard let response = invoke(op: "portfolio_rollup", params: params),
              response.ok,
              let result = response.result else {
            return fallback.portfolioRollup(projectPaths: projectPaths)
        }
        if let wrapped = try? result.decode(PortfolioWirePayload.self) {
            return wrapped.projects
        }
        if let direct = try? result.decode([PortfolioProjectScorecard].self) {
            return direct
        }
        return fallback.portfolioRollup(projectPaths: projectPaths)
    }

    private func invoke(
        op: String,
        params: [String: SpiJsonValue],
        requiredFeatures: [String] = []
    ) -> SpiWireResponse? {
        guard let provider = activePlan(requiredFeatures: requiredFeatures).selected.first else {
            return nil
        }
        return try? container.transport.invoke(descriptor: provider, op: op, params: params)
    }

    private func decodeWorkspace(from response: SpiWireResponse) -> NorthstarWorkspaceSnapshot? {
        guard response.ok,
              let result = response.result,
              let payload = try? result.decode(WorkspaceWirePayload.self) else {
            return nil
        }
        return NorthstarWorkspaceSnapshot(
            repoSlug: payload.repoSlug,
            repoPath: payload.repoPath,
            initialized: payload.initialized,
            trajectory: payload.trajectory,
            objectives: payload.objectives,
            steps: payload.steps,
            ideas: payload.ideas,
            providerId: response.provider ?? payload.providerId ?? Self.contract,
            usedFallback: payload.usedFallback ?? false
        )
    }
}
