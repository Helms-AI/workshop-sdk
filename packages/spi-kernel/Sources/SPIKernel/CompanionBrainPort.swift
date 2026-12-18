import Foundation

// MARK: - ade/companion-brain@1 (Low-Cost Model & Notification Decision Seam)

/// Relative cost tier used to automatically rank low-cost models for background companion reasoning.
public enum CompanionModelCostTier: Int, Codable, Sendable, Equatable, Hashable, Comparable, CaseIterable {
    case freeLocal = 0
    case ultraLow = 1
    case low = 2
    case standard = 3
    case frontier = 4

    public static func < (lhs: CompanionModelCostTier, rhs: CompanionModelCostTier) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var label: String {
        switch self {
        case .freeLocal: "Local / Free"
        case .ultraLow: "Ultra-Low Cost"
        case .low: "Low Cost"
        case .standard: "Standard"
        case .frontier: "Frontier"
        }
    }
}

/// Strictly typed model option exposed to the Companion Brain seam from installed harnesses.
public struct CompanionAvailableModel: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let providerID: String
    public let providerName: String
    public let displayName: String
    public let isLocal: Bool
    public let costTier: CompanionModelCostTier

    public init(
        id: String,
        providerID: String,
        providerName: String,
        displayName: String,
        isLocal: Bool = false,
        costTier: CompanionModelCostTier? = nil
    ) {
        self.id = id
        self.providerID = providerID
        self.providerName = providerName
        self.displayName = displayName
        self.isLocal = isLocal
        self.costTier = costTier ?? CompanionLowCostModelRanker.inferCostTier(
            modelID: id,
            providerID: providerID,
            isLocal: isLocal
        )
    }
}

/// Deterministic Strategy for ranking available models so the companion defaults to fast, low-cost
/// models (`terra`, `haiku`, `flash`, `mini`, `nano`, or local `ollama`) while still allowing any
/// explicit user selection in Settings.
public enum CompanionLowCostModelRanker: Sendable {
    /// Preferred low-cost model family tokens in priority order.
    private static let ultraLowKeywords: [String] = [
        "terra", "haiku", "flash-lite", "flash", "nano", "gpt-5-mini", "gpt-4o-mini", "mini", "small", "tiny"
    ]

    private static let frontierKeywords: [String] = [
        "opus", "o1", "o3", "ultra", "pro-max", "fable"
    ]

    public static func inferCostTier(
        modelID: String,
        providerID: String,
        isLocal: Bool
    ) -> CompanionModelCostTier {
        let lowerModel = modelID.lowercased()
        let lowerProvider = providerID.lowercased()
        if isLocal || lowerProvider.contains("ollama") || lowerProvider.contains("local") {
            return .freeLocal
        }
        if ultraLowKeywords.contains(where: { lowerModel.contains($0) }) {
            return .ultraLow
        }
        if lowerModel.contains("fast") || lowerModel.contains("lite") || lowerModel.contains("spark") {
            return .low
        }
        if frontierKeywords.contains(where: { lowerModel.contains($0) }) {
            return .frontier
        }
        return .standard
    }

    /// Computes a deterministic preference score (higher is better for low-cost companion reasoning).
    public static func score(_ model: CompanionAvailableModel) -> Int {
        let lower = model.id.lowercased()
        var score = 0
        switch model.costTier {
        case .ultraLow: score += 100
        case .freeLocal: score += 92
        case .low: score += 75
        case .standard: score += 40
        case .frontier: score += 10
        }
        // Explicit preference boost for Terra, Haiku, Flash, Mini families.
        if lower.contains("terra") { score += 30 }
        else if lower.contains("haiku") { score += 26 }
        else if lower.contains("flash-lite") { score += 24 }
        else if lower.contains("flash") { score += 22 }
        else if lower.contains("mini") { score += 18 }
        else if model.isLocal { score += 15 }
        return score
    }

    /// Selects the resolved model given the user's preference and currently available models.
    public static func resolve(
        preference: CompanionBrainModelPreference,
        available: [CompanionAvailableModel]
    ) -> CompanionAvailableModel? {
        guard !available.isEmpty else { return nil }
        if !preference.autoPickLowCost, let explicitID = preference.selectedModelID, !explicitID.isEmpty {
            if let exact = available.first(where: {
                $0.id == explicitID && (preference.selectedProviderID == nil || $0.providerID == preference.selectedProviderID)
            }) {
                return exact
            }
            if let byID = available.first(where: { $0.id == explicitID }) {
                return byID
            }
        }
        return available.max { lhs, rhs in
            let lScore = score(lhs)
            let rScore = score(rhs)
            if lScore != rScore { return lScore < rScore }
            return lhs.id > rhs.id
        }
    }
}

/// Persisted preferences governing the Companion Brain seam (`ade/companion-brain@1`).
public struct CompanionBrainModelPreference: Codable, Sendable, Equatable, Hashable {
    public var enabled: Bool
    public var autoPickLowCost: Bool
    public var selectedModelID: String?
    public var selectedProviderID: String?
    public var cooldownSeconds: Double
    public var maxResponseTokens: Int
    public var allowAutonomousDecisions: Bool
    public var allowProactiveReminders: Bool

    public init(
        enabled: Bool = true,
        autoPickLowCost: Bool = true,
        selectedModelID: String? = nil,
        selectedProviderID: String? = nil,
        cooldownSeconds: Double = 8.0,
        maxResponseTokens: Int = 180,
        allowAutonomousDecisions: Bool = true,
        allowProactiveReminders: Bool = true
    ) {
        self.enabled = enabled
        self.autoPickLowCost = autoPickLowCost
        self.selectedModelID = selectedModelID
        self.selectedProviderID = selectedProviderID
        self.cooldownSeconds = max(0, cooldownSeconds)
        self.maxResponseTokens = max(32, min(1024, maxResponseTokens))
        self.allowAutonomousDecisions = allowAutonomousDecisions
        self.allowProactiveReminders = allowProactiveReminders
    }
}

/// Reason the Companion Brain was invoked.
public enum CompanionDecisionTrigger: String, Codable, Sendable, Equatable, Hashable {
    case notification
    case userMention
    case ambientSignal
    case reminderDue
    case idleCheck
}

/// Structured notification payload delivered from `ade/notification-destination@1` into the pet brain.
public struct CompanionNotificationContext: Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let title: String
    public let body: String
    public let category: String
    public let sourcePluginID: String
    public let severity: String
    public let actionHint: String?

    public init(
        id: String = UUID().uuidString,
        title: String,
        body: String,
        category: String = "system",
        sourcePluginID: String = "ade.host",
        severity: String = "info",
        actionHint: String? = nil
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.category = category
        self.sourcePluginID = sourcePluginID
        self.severity = severity
        self.actionHint = actionHint
    }
}

/// Interactive action proposed by the pet brain (rendered as a 1-click button in the speech bubble
/// when `scope == .confirmFirst`, or executed automatically when `scope == .autonomous`).
public struct CompanionProposedAction: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let actionID: String
    public let label: String
    public let rationale: String
    public let scope: CompanionActionScope
    public let parameters: [String: String]

    public init(
        id: String = UUID().uuidString,
        actionID: String,
        label: String,
        rationale: String = "",
        scope: CompanionActionScope = .confirmFirst,
        parameters: [String: String] = [:]
    ) {
        self.id = id
        self.actionID = actionID
        self.label = label
        self.rationale = rationale
        self.scope = scope
        self.parameters = parameters
    }
}

/// Complete typed input envelope passed to an `ade/companion-brain@1` provider.
public struct CompanionDecisionInput: Codable, Sendable, Equatable, Hashable {
    public let petName: String
    public let characterTagline: String
    public let trigger: CompanionDecisionTrigger
    public let notification: CompanionNotificationContext?
    public let userPrompt: String?
    public let ambientSignals: [CompanionAmbientSignal]
    public let recalledMemories: [CompanionMemoryEntry]
    public let availableActions: [CompanionActionDescriptor]
    public let preference: CompanionBrainModelPreference
    public let resolvedModel: CompanionAvailableModel?

    public init(
        petName: String,
        characterTagline: String,
        trigger: CompanionDecisionTrigger,
        notification: CompanionNotificationContext? = nil,
        userPrompt: String? = nil,
        ambientSignals: [CompanionAmbientSignal] = [],
        recalledMemories: [CompanionMemoryEntry] = [],
        availableActions: [CompanionActionDescriptor] = [],
        preference: CompanionBrainModelPreference = CompanionBrainModelPreference(),
        resolvedModel: CompanionAvailableModel? = nil
    ) {
        self.petName = petName
        self.characterTagline = characterTagline
        self.trigger = trigger
        self.notification = notification
        self.userPrompt = userPrompt
        self.ambientSignals = ambientSignals
        self.recalledMemories = recalledMemories
        self.availableActions = availableActions
        self.preference = preference
        self.resolvedModel = resolvedModel
    }
}

/// Complete typed decision returned by an `ade/companion-brain@1` provider.
public struct CompanionDecisionOutput: Codable, Sendable, Equatable, Hashable {
    public let shouldSpeak: Bool
    public let speechText: String?
    public let moodHint: String?
    public let proposedActions: [CompanionProposedAction]
    public let newMemories: [CompanionMemoryDraft]
    public let usedModelID: String?
    public let usedFallback: Bool

    public init(
        shouldSpeak: Bool,
        speechText: String? = nil,
        moodHint: String? = nil,
        proposedActions: [CompanionProposedAction] = [],
        newMemories: [CompanionMemoryDraft] = [],
        usedModelID: String? = nil,
        usedFallback: Bool = false
    ) {
        self.shouldSpeak = shouldSpeak
        self.speechText = speechText
        self.moodHint = moodHint
        self.proposedActions = proposedActions
        self.newMemories = newMemories
        self.usedModelID = usedModelID
        self.usedFallback = usedFallback
    }
}

/// Pluggable Harness SPI provider contract for `ade/companion-brain@1`.
public protocol CompanionBrainProvider: Sendable {
    var providerID: String { get }
    var priority: Int { get }
    func decide(_ input: CompanionDecisionInput) async -> CompanionDecisionOutput
}

/// Host-managed Harness SPI port for `ade/companion-brain@1`.
public actor CompanionBrainPort {
    public static let contractID = "ade/companion-brain@1"

    private var providers: [any CompanionBrainProvider]

    public init(providers: [any CompanionBrainProvider] = []) {
        self.providers = providers.sorted { $0.priority > $1.priority }
    }

    public func register(_ provider: any CompanionBrainProvider) {
        providers.removeAll { $0.providerID == provider.providerID }
        providers.append(provider)
        providers.sort { $0.priority > $1.priority }
    }

    public func unregister(providerID: String) {
        providers.removeAll { $0.providerID == providerID }
    }

    public func activeProviderID() -> String? {
        providers.first?.providerID
    }

    public func decide(_ input: CompanionDecisionInput) async -> CompanionDecisionOutput {
        guard input.preference.enabled else {
            return CompanionDecisionOutput(shouldSpeak: false, usedFallback: true)
        }
        guard let provider = providers.first else {
            return CompanionDecisionOutput(shouldSpeak: false, usedFallback: true)
        }
        return await provider.decide(input)
    }
}

// MARK: - ade/companion-memory@1 (Intelligent Pet Memory & Reminders Seam)

/// Four structured classes of pet memory so reminders, habits, episodes, and bond facts
/// are stored, decayed, and recalled with distinct semantics.
public enum CompanionMemoryKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case reminder
    case habit
    case episodic
    case bond

    public var label: String {
        switch self {
        case .reminder: "Reminder"
        case .habit: "Habit"
        case .episodic: "Episode"
        case .bond: "Bond"
        }
    }
}

/// Persisted memory entry managed via `ade/companion-memory@1`.
public struct CompanionMemoryEntry: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let kind: CompanionMemoryKind
    public let content: String
    public let tags: [String]
    public let importance: Double
    public let createdAt: Date
    public let lastAccessedAt: Date
    public let accessCount: Int
    public let dueAt: Date?
    public let triggerEvent: String?
    public let completedAt: Date?

    public init(
        id: String = UUID().uuidString,
        kind: CompanionMemoryKind,
        content: String,
        tags: [String] = [],
        importance: Double = 0.5,
        createdAt: Date = Date(),
        lastAccessedAt: Date? = nil,
        accessCount: Int = 0,
        dueAt: Date? = nil,
        triggerEvent: String? = nil,
        completedAt: Date? = nil
    ) {
        self.id = id
        self.kind = kind
        self.content = content
        self.tags = tags
        self.importance = min(max(importance, 0.0), 1.0)
        self.createdAt = createdAt
        self.lastAccessedAt = lastAccessedAt ?? createdAt
        self.accessCount = max(0, accessCount)
        self.dueAt = dueAt
        self.triggerEvent = triggerEvent
        self.completedAt = completedAt
    }
}

/// Draft payload for recording a new pet memory.
public struct CompanionMemoryDraft: Codable, Sendable, Equatable, Hashable {
    public let kind: CompanionMemoryKind
    public let content: String
    public let tags: [String]
    public let importance: Double
    public let dueAt: Date?
    public let triggerEvent: String?

    public init(
        kind: CompanionMemoryKind,
        content: String,
        tags: [String] = [],
        importance: Double = 0.5,
        dueAt: Date? = nil,
        triggerEvent: String? = nil
    ) {
        self.kind = kind
        self.content = content
        self.tags = tags
        self.importance = min(max(importance, 0.0), 1.0)
        self.dueAt = dueAt
        self.triggerEvent = triggerEvent
    }
}

/// Query contract for recalling relevant pet memories or due reminders.
public struct CompanionMemoryQuery: Codable, Sendable, Equatable, Hashable {
    public let queryText: String
    public let kinds: Set<CompanionMemoryKind>
    public let limit: Int
    public let includeCompletedReminders: Bool
    public let triggerEvent: String?
    public let now: Date

    public init(
        queryText: String = "",
        kinds: Set<CompanionMemoryKind> = Set(CompanionMemoryKind.allCases),
        limit: Int = 6,
        includeCompletedReminders: Bool = false,
        triggerEvent: String? = nil,
        now: Date = Date()
    ) {
        self.queryText = queryText
        self.kinds = kinds
        self.limit = max(1, limit)
        self.includeCompletedReminders = includeCompletedReminders
        self.triggerEvent = triggerEvent
        self.now = now
    }
}

/// Deterministic relevance + importance + episodic decay scoring for pet memory recall.
public enum CompanionMemoryScoring: Sendable {
    public static func score(
        entry: CompanionMemoryEntry,
        query: CompanionMemoryQuery
    ) -> Double {
        if entry.kind == .reminder, entry.completedAt != nil, !query.includeCompletedReminders {
            return -1.0
        }
        guard query.kinds.contains(entry.kind) else { return -1.0 }

        var total = entry.importance * 2.0

        // Event-triggered reminder boost.
        if let trigger = query.triggerEvent?.lowercased(),
           let entryTrigger = entry.triggerEvent?.lowercased(),
           !trigger.isEmpty,
           entryTrigger == trigger || trigger.contains(entryTrigger)
        {
            total += 5.0
        }

        // Due reminder urgency boost.
        if entry.kind == .reminder, entry.completedAt == nil, let dueAt = entry.dueAt, dueAt <= query.now {
            total += 4.5
        }

        // Lexical overlap on content and tags.
        let tokens = tokenize(query.queryText)
        if !tokens.isEmpty {
            let haystack = tokenize(entry.content + " " + entry.tags.joined(separator: " "))
            let overlap = tokens.intersection(haystack).count
            total += Double(overlap) * 1.4
        }

        // Episodic decay (7-day half-life); bond & habit memories stay durable.
        let ageDays = max(0.0, query.now.timeIntervalSince(entry.lastAccessedAt) / 86_400.0)
        switch entry.kind {
        case .episodic:
            total *= exp(-ageDays * 0.12)
        case .bond, .habit:
            total += 0.4
        case .reminder:
            total += 0.6
        }

        return total
    }

    private static func tokenize(_ text: String) -> Set<String> {
        let separators = CharacterSet.alphanumerics.inverted
        let parts = text.lowercased().components(separatedBy: separators)
        return Set(parts.filter { $0.count >= 3 })
    }
}

/// Pluggable Harness SPI provider contract for `ade/companion-memory@1`.
public protocol CompanionMemoryProvider: Sendable {
    var providerID: String { get }
    var priority: Int { get }
    func store(_ draft: CompanionMemoryDraft) async -> CompanionMemoryEntry
    func recall(_ query: CompanionMemoryQuery) async -> [CompanionMemoryEntry]
    func dueReminders(at now: Date, triggerEvent: String?) async -> [CompanionMemoryEntry]
    func completeReminder(id: String) async -> Bool
    func delete(id: String) async -> Bool
    func allMemories(limit: Int) async -> [CompanionMemoryEntry]
}

/// Host-managed Harness SPI port for `ade/companion-memory@1`.
public actor CompanionMemoryPort {
    public static let contractID = "ade/companion-memory@1"

    private var providers: [any CompanionMemoryProvider]

    public init(providers: [any CompanionMemoryProvider] = []) {
        self.providers = providers.sorted { $0.priority > $1.priority }
    }

    public func register(_ provider: any CompanionMemoryProvider) {
        providers.removeAll { $0.providerID == provider.providerID }
        providers.append(provider)
        providers.sort { $0.priority > $1.priority }
    }

    public func activeProvider() -> (any CompanionMemoryProvider)? {
        providers.first
    }

    public func store(_ draft: CompanionMemoryDraft) async throws -> CompanionMemoryEntry {
        guard let provider = activeProvider() else {
            throw SpiProviderError(code: "UNAVAILABLE", message: "No memory provider is bound.")
        }
        return await provider.store(draft)
    }

    public func recall(_ query: CompanionMemoryQuery) async -> [CompanionMemoryEntry] {
        await activeProvider()?.recall(query) ?? []
    }

    public func dueReminders(at now: Date = Date(), triggerEvent: String? = nil) async -> [CompanionMemoryEntry] {
        await activeProvider()?.dueReminders(at: now, triggerEvent: triggerEvent) ?? []
    }

    public func completeReminder(id: String) async -> Bool {
        await activeProvider()?.completeReminder(id: id) ?? false
    }

    public func delete(id: String) async -> Bool {
        await activeProvider()?.delete(id: id) ?? false
    }

    public func allMemories(limit: Int = 50) async -> [CompanionMemoryEntry] {
        await activeProvider()?.allMemories(limit: limit) ?? []
    }
}

// MARK: - ade/companion-action@1 (Capability-Scoped Pet Actions Seam)

/// Safety scope for a companion action: zero-risk actions may run autonomously,
/// while workspace-mutating actions require 1-click user confirmation.
public enum CompanionActionScope: String, Codable, Sendable, Equatable, Hashable {
    case autonomous
    case confirmFirst
}

/// Metadata describing an executable pet action contributed via `ade/companion-action@1`.
public struct CompanionActionDescriptor: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let title: String
    public let summary: String
    public let scope: CompanionActionScope
    public let providerID: String
    public let symbolName: String

    public init(
        id: String,
        title: String,
        summary: String,
        scope: CompanionActionScope,
        providerID: String,
        symbolName: String = "sparkles"
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.scope = scope
        self.providerID = providerID
        self.symbolName = symbolName
    }
}

/// Invocation envelope sent to a `CompanionActionProvider`.
public struct CompanionActionInvocation: Codable, Sendable, Equatable, Hashable {
    public let actionID: String
    public let parameters: [String: String]
    public let userConfirmed: Bool

    public init(
        actionID: String,
        parameters: [String: String] = [:],
        userConfirmed: Bool
    ) {
        self.actionID = actionID
        self.parameters = parameters
        self.userConfirmed = userConfirmed
    }
}

/// Result returned from executing a companion action.
public struct CompanionActionResult: Codable, Sendable, Equatable, Hashable {
    public let succeeded: Bool
    public let message: String
    public let followUpSpeech: String?

    public init(succeeded: Bool, message: String, followUpSpeech: String? = nil) {
        self.succeeded = succeeded
        self.message = message
        self.followUpSpeech = followUpSpeech
    }
}

/// Pluggable Harness SPI provider contract for `ade/companion-action@1`.
public protocol CompanionActionProvider: Sendable {
    var providerID: String { get }
    func descriptors() async -> [CompanionActionDescriptor]
    func execute(_ invocation: CompanionActionInvocation) async -> CompanionActionResult
}

/// Host-managed Harness SPI port for `ade/companion-action@1` with enforced confirmation guardrails.
public actor CompanionActionPort {
    public static let contractID = "ade/companion-action@1"

    private var providers: [any CompanionActionProvider] = []

    public init(providers: [any CompanionActionProvider] = []) {
        self.providers = providers
    }

    public func register(_ provider: any CompanionActionProvider) {
        providers.removeAll { $0.providerID == provider.providerID }
        providers.append(provider)
    }

    public func allDescriptors() async -> [CompanionActionDescriptor] {
        var result: [CompanionActionDescriptor] = []
        for provider in providers {
            result.append(contentsOf: await provider.descriptors())
        }
        return result
    }

    public func execute(_ invocation: CompanionActionInvocation) async -> CompanionActionResult {
        for provider in providers {
            let descriptors = await provider.descriptors()
            if let descriptor = descriptors.first(where: { $0.id == invocation.actionID }) {
                if descriptor.scope == .confirmFirst && !invocation.userConfirmed {
                    return CompanionActionResult(
                        succeeded: false,
                        message: "Action '\(descriptor.title)' requires explicit user confirmation.",
                        followUpSpeech: "Click the button if you want me to \(descriptor.title.lowercased())."
                    )
                }
                return await provider.execute(invocation)
            }
        }
        return CompanionActionResult(
            succeeded: false,
            message: "No companion action provider registered for '\(invocation.actionID)'."
        )
    }
}

// MARK: - ade/companion-observer@1 (Read-Only Ambient Signal Seam)

/// Read-only ambient workspace signal observed by an `ade/companion-observer@1` plugin.
public struct CompanionAmbientSignal: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let source: String
    public let topic: String
    public let summary: String
    public let severity: String
    public let observedAt: Date
    public let metadata: [String: String]

    public init(
        id: String = UUID().uuidString,
        source: String,
        topic: String,
        summary: String,
        severity: String = "info",
        observedAt: Date = Date(),
        metadata: [String: String] = [:]
    ) {
        self.id = id
        self.source = source
        self.topic = topic
        self.summary = summary
        self.severity = severity
        self.observedAt = observedAt
        self.metadata = metadata
    }
}

/// Pluggable Harness SPI provider contract for `ade/companion-observer@1`.
public protocol CompanionObserverProvider: Sendable {
    var providerID: String { get }
    func observe() async -> [CompanionAmbientSignal]
}

/// Fail-open Harness SPI port aggregating all registered `ade/companion-observer@1` observers.
public actor CompanionObserverPort {
    public static let contractID = "ade/companion-observer@1"

    private var providers: [any CompanionObserverProvider] = []

    public init(providers: [any CompanionObserverProvider] = []) {
        self.providers = providers
    }

    public func register(_ provider: any CompanionObserverProvider) {
        providers.removeAll { $0.providerID == provider.providerID }
        providers.append(provider)
    }

    public func collectSignals() async -> [CompanionAmbientSignal] {
        var signals: [CompanionAmbientSignal] = []
        for provider in providers {
            signals.append(contentsOf: await provider.observe())
        }
        return signals.sorted { $0.observedAt > $1.observedAt }
    }
}
