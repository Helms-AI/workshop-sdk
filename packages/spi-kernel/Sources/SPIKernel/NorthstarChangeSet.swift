/// Who made an edit. The host sets this from its own session and never accepts it from a caller.
public enum NorthstarActor: String, Codable, CaseIterable, Sendable {
    case human
    case agent
}

/// One nullable field in a step change. An absent field stays as saved, and null clears it.
public enum NorthstarFieldChange<Value: Codable & Equatable & Sendable>: Equatable, Sendable {
    case unchanged
    case cleared
    case set(Value)
}

/// A changed step holds its ID and only the fields that changed.
public struct NorthstarStepChange: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String?
    public let summary: String?
    public let tier: NorthstarStepTier?
    public let horizon: NorthstarStepHorizon?
    public let status: NorthstarStepStatus?
    public let objectiveIDs: [String]?
    public let dependsOn: [String]?
    public let exitCriteria: [String]?
    public let verifiedCriteriaIndices: [Int]?
    public let humanPin: Bool?
    public let impact: Int?
    public let effort: Int?
    public let issueNumber: NorthstarFieldChange<Int>
    public let assignedWorktree: NorthstarFieldChange<String>
    public let correlatedThreadID: NorthstarFieldChange<String>

    private enum CodingKeys: String, CodingKey {
        case id, title, summary, tier, horizon, status, objectiveIDs, dependsOn, exitCriteria
        case verifiedCriteriaIndices, humanPin, impact, effort, issueNumber, assignedWorktree, correlatedThreadID
    }

    public init(
        id: String,
        title: String? = nil,
        summary: String? = nil,
        tier: NorthstarStepTier? = nil,
        horizon: NorthstarStepHorizon? = nil,
        status: NorthstarStepStatus? = nil,
        objectiveIDs: [String]? = nil,
        dependsOn: [String]? = nil,
        exitCriteria: [String]? = nil,
        verifiedCriteriaIndices: [Int]? = nil,
        humanPin: Bool? = nil,
        impact: Int? = nil,
        effort: Int? = nil,
        issueNumber: NorthstarFieldChange<Int> = .unchanged,
        assignedWorktree: NorthstarFieldChange<String> = .unchanged,
        correlatedThreadID: NorthstarFieldChange<String> = .unchanged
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
        self.impact = impact
        self.effort = effort
        self.issueNumber = issueNumber
        self.assignedWorktree = assignedWorktree
        self.correlatedThreadID = correlatedThreadID
    }

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        id = try fields.decode(String.self, forKey: .id)
        title = try fields.decodeIfPresent(String.self, forKey: .title)
        summary = try fields.decodeIfPresent(String.self, forKey: .summary)
        tier = try fields.decodeIfPresent(NorthstarStepTier.self, forKey: .tier)
        horizon = try fields.decodeIfPresent(NorthstarStepHorizon.self, forKey: .horizon)
        status = try fields.decodeIfPresent(NorthstarStepStatus.self, forKey: .status)
        objectiveIDs = try fields.decodeIfPresent([String].self, forKey: .objectiveIDs)
        dependsOn = try fields.decodeIfPresent([String].self, forKey: .dependsOn)
        exitCriteria = try fields.decodeIfPresent([String].self, forKey: .exitCriteria)
        verifiedCriteriaIndices = try fields.decodeIfPresent([Int].self, forKey: .verifiedCriteriaIndices)
        humanPin = try fields.decodeIfPresent(Bool.self, forKey: .humanPin)
        impact = try fields.decodeIfPresent(Int.self, forKey: .impact)
        effort = try fields.decodeIfPresent(Int.self, forKey: .effort)
        issueNumber = try Self.change(in: fields, for: .issueNumber)
        assignedWorktree = try Self.change(in: fields, for: .assignedWorktree)
        correlatedThreadID = try Self.change(in: fields, for: .correlatedThreadID)
    }

    public func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(id, forKey: .id)
        try fields.encodeIfPresent(title, forKey: .title)
        try fields.encodeIfPresent(summary, forKey: .summary)
        try fields.encodeIfPresent(tier, forKey: .tier)
        try fields.encodeIfPresent(horizon, forKey: .horizon)
        try fields.encodeIfPresent(status, forKey: .status)
        try fields.encodeIfPresent(objectiveIDs, forKey: .objectiveIDs)
        try fields.encodeIfPresent(dependsOn, forKey: .dependsOn)
        try fields.encodeIfPresent(exitCriteria, forKey: .exitCriteria)
        try fields.encodeIfPresent(verifiedCriteriaIndices, forKey: .verifiedCriteriaIndices)
        try fields.encodeIfPresent(humanPin, forKey: .humanPin)
        try fields.encodeIfPresent(impact, forKey: .impact)
        try fields.encodeIfPresent(effort, forKey: .effort)
        try Self.encode(issueNumber, in: &fields, for: .issueNumber)
        try Self.encode(assignedWorktree, in: &fields, for: .assignedWorktree)
        try Self.encode(correlatedThreadID, in: &fields, for: .correlatedThreadID)
    }

    private static func change<Value: Codable & Equatable & Sendable>(
        in fields: KeyedDecodingContainer<CodingKeys>, for key: CodingKeys
    ) throws -> NorthstarFieldChange<Value> {
        guard fields.contains(key) else { return .unchanged }
        guard try !fields.decodeNil(forKey: key) else { return .cleared }
        return .set(try fields.decode(Value.self, forKey: key))
    }

    private static func encode<Value: Codable & Equatable & Sendable>(
        _ change: NorthstarFieldChange<Value>, in fields: inout KeyedEncodingContainer<CodingKeys>, for key: CodingKeys
    ) throws {
        switch change {
        case .unchanged: break
        case .cleared: try fields.encodeNil(forKey: key)
        case .set(let value): try fields.encode(value, forKey: key)
        }
    }
}

/// What an edit changed. The host saves it only while `baseRevision` is still the saved revision.
public struct NorthstarChangeSet: Codable, Equatable, Sendable {
    public let baseRevision: Int
    public let addedSteps: [RoadmapStepRecord]
    public let changedSteps: [NorthstarStepChange]

    public init(baseRevision: Int, addedSteps: [RoadmapStepRecord], changedSteps: [NorthstarStepChange]) {
        self.baseRevision = baseRevision
        self.addedSteps = addedSteps
        self.changedSteps = changedSteps
    }
}

/// The result of one roadmap edit. A refusal never looks like a saved change.
public enum NorthstarEditOutcome: Equatable, Sendable {
    /// The workspace after the edit. The change set is nil when the provider returned a whole workspace.
    case saved(NorthstarWorkspaceSnapshot, NorthstarChangeSet?)
    /// The provider or host refused the edit, with a code such as `DENIED` or `DAG_CYCLE`.
    case refused(SpiProviderError)
    /// No provider answered, or the reply could not be read or confirmed.
    case unavailable
}
