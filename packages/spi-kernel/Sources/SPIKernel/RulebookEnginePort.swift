import Foundation

/// Rule scope for `rulebook-engine@0.1::effective-rules`.
public enum RulebookScope: String, Codable, Equatable, Sendable {
    case global
    case project
    case merged
}

/// Summary of an effective canonical rule returned by `rulebook-engine@0.1`.
public struct EffectiveRuleSummary: Codable, Equatable, Sendable {
    public let id: String
    public let title: String?
    public let scope: String?
    public let source: String?
    public let globs: [String]

    public init(
        id: String,
        title: String? = nil,
        scope: String? = nil,
        source: String? = nil,
        globs: [String] = []
    ) {
        self.id = id
        self.title = title
        self.scope = scope
        self.source = source
        self.globs = globs
    }
}

/// Result of `rulebook-engine@0.1::status`.
public struct RulebookStatusResult: Codable, Equatable, Sendable {
    public let initialized: Bool
    public let ruleCount: Int
    public let harnesses: [String]
    public let driftDetected: Bool
    public let providerId: String?
    public let usedFallback: Bool

    public init(
        initialized: Bool,
        ruleCount: Int,
        harnesses: [String] = [],
        driftDetected: Bool = false,
        providerId: String? = nil,
        usedFallback: Bool = false
    ) {
        self.initialized = initialized
        self.ruleCount = ruleCount
        self.harnesses = harnesses
        self.driftDetected = driftDetected
        self.providerId = providerId
        self.usedFallback = usedFallback
    }
}

/// Result of `rulebook-engine@0.1::effective-rules`.
public struct EffectiveRulesResult: Codable, Equatable, Sendable {
    public let rules: [EffectiveRuleSummary]
    public let providerId: String?
    public let usedFallback: Bool

    public init(
        rules: [EffectiveRuleSummary],
        providerId: String? = nil,
        usedFallback: Bool = false
    ) {
        self.rules = rules
        self.providerId = providerId
        self.usedFallback = usedFallback
    }
}

/// Result of `rulebook-engine@0.1::sync`.
public struct RulebookSyncResult: Codable, Equatable, Sendable {
    public let synced: Bool
    public let changedFiles: [String]
    public let checkOnly: Bool
    public let providerId: String?

    public init(
        synced: Bool,
        changedFiles: [String] = [],
        checkOnly: Bool = false,
        providerId: String? = nil
    ) {
        self.synced = synced
        self.changedFiles = changedFiles
        self.checkOnly = checkOnly
        self.providerId = providerId
    }
}

/// Result of `rulebook-engine@0.1::explain`.
public struct RulebookExplainResult: Codable, Equatable, Sendable {
    public let ruleId: String
    public let summary: String
    public let source: String?
    public let providerId: String?

    public init(
        ruleId: String,
        summary: String,
        source: String? = nil,
        providerId: String? = nil
    ) {
        self.ruleId = ruleId
        self.summary = summary
        self.source = source
        self.providerId = providerId
    }
}

/// Built-in fail-open fallback for `rulebook-engine@0.1` when zero providers are bound.
public protocol RulebookEngineFallback: Sendable {
    func status(repoRoot: String?) -> RulebookStatusResult
    func effectiveRules(repoRoot: String?, harness: String?, scope: RulebookScope) -> EffectiveRulesResult
}

/// Deterministic empty fallback for disconnected or zero-provider environments.
public struct EmptyRulebookEngineFallback: RulebookEngineFallback {
    public init() {}

    public func status(repoRoot: String?) -> RulebookStatusResult {
        RulebookStatusResult(initialized: false, ruleCount: 0, harnesses: [], driftDetected: false, providerId: nil, usedFallback: true)
    }

    public func effectiveRules(repoRoot: String?, harness: String?, scope: RulebookScope) -> EffectiveRulesResult {
        EffectiveRulesResult(rules: [], providerId: nil, usedFallback: true)
    }
}

/// Strictly typed fail-open singleton port for `rulebook-engine@0.1`.
public struct RulebookEnginePort: Sendable {
    public static let contract = "rulebook-engine@0.1"
    public static let defaultRange = "^0.1.0"

    private struct StatusWirePayload: Decodable {
        let initialized: Bool?
        let ruleCount: Int?
        let harnesses: [String]?
        let driftDetected: Bool?
    }

    private struct EffectiveRulesWirePayload: Decodable {
        let rules: [EffectiveRuleSummary]
    }

    private struct SyncWirePayload: Decodable {
        let synced: Bool?
        let ok: Bool?
        let changedFiles: [String]?
        let checkOnly: Bool?
    }

    private struct ExplainWirePayload: Decodable {
        let ruleId: String?
        let summary: String?
        let explanation: String?
        let source: String?
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String
    private let fallback: any RulebookEngineFallback

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = RulebookEnginePort.defaultRange,
        fallback: any RulebookEngineFallback = EmptyRulebookEngineFallback()
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.explicitProvider = explicitProvider
        self.range = range
        self.fallback = fallback
    }

    public func activePlan(requiredFeatures: [String] = []) -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: Self.contract, cardinality: "singleton", range: range,
            requiredFeatures: requiredFeatures, container: container,
            injectedProviders: injectedProviders, explicitProvider: explicitProvider
        )
    }

    private func invoke(op: String, params: [String: SpiJsonValue], requiredFeatures: [String] = []) throws -> SpiWireResponse? {
        guard let provider = activePlan(requiredFeatures: requiredFeatures).selected.first else { return nil }
        do {
            return try container.transport.invoke(descriptor: provider, op: op, params: params)
        } catch let err as SpiProviderError where err.code == "UNAVAILABLE" {
            return nil
        }
    }

    public func status(repoRoot: String? = nil) throws -> RulebookStatusResult {
        var params: [String: SpiJsonValue] = [:]
        if let repoRoot { params["repoRoot"] = .string(repoRoot) }
        guard let response = try invoke(op: "status", params: params) else {
            return fallback.status(repoRoot: repoRoot)
        }
        if response.ok, let result = response.result,
           let payload = try? result.decode(StatusWirePayload.self) {
            return RulebookStatusResult(
                initialized: payload.initialized ?? false,
                ruleCount: payload.ruleCount ?? 0,
                harnesses: payload.harnesses ?? [],
                driftDetected: payload.driftDetected ?? false,
                providerId: response.provider,
                usedFallback: false
            )
        }
        if let error = response.error, error.code == "DENIED" {
            throw error
        }
        return fallback.status(repoRoot: repoRoot)
    }

    public func effectiveRules(
        repoRoot: String? = nil,
        harness: String? = nil,
        scope: RulebookScope = .merged
    ) throws -> EffectiveRulesResult {
        var params: [String: SpiJsonValue] = ["scope": .string(scope.rawValue)]
        if let repoRoot { params["repoRoot"] = .string(repoRoot) }
        if let harness { params["harness"] = .string(harness) }
        guard let response = try invoke(op: "effective-rules", params: params) else {
            return fallback.effectiveRules(repoRoot: repoRoot, harness: harness, scope: scope)
        }
        if response.ok, let result = response.result,
           let payload = try? result.decode(EffectiveRulesWirePayload.self) {
            return EffectiveRulesResult(rules: payload.rules, providerId: response.provider, usedFallback: false)
        }
        if let error = response.error, error.code == "DENIED" {
            throw error
        }
        return fallback.effectiveRules(repoRoot: repoRoot, harness: harness, scope: scope)
    }

    public func sync(
        repoRoot: String? = nil,
        checkOnly: Bool = false,
        fetch: Bool = false
    ) throws -> RulebookSyncResult? {
        var params: [String: SpiJsonValue] = [
            "checkOnly": .bool(checkOnly),
            "fetch": .bool(fetch)
        ]
        if let repoRoot { params["repoRoot"] = .string(repoRoot) }
        guard let response = try invoke(op: "sync", params: params, requiredFeatures: ["sync"]) else {
            return nil
        }
        if let error = response.error, error.code == "DENIED" {
            throw error
        }
        guard response.ok, let result = response.result,
              let payload = try? result.decode(SyncWirePayload.self) else {
            return nil
        }
        return RulebookSyncResult(
            synced: payload.synced ?? payload.ok ?? false,
            changedFiles: payload.changedFiles ?? [],
            checkOnly: payload.checkOnly ?? checkOnly,
            providerId: response.provider
        )
    }

    public func explain(
        ruleId: String,
        repoRoot: String? = nil,
        harness: String? = nil
    ) throws -> RulebookExplainResult? {
        var params: [String: SpiJsonValue] = ["ruleId": .string(ruleId)]
        if let repoRoot { params["repoRoot"] = .string(repoRoot) }
        if let harness { params["harness"] = .string(harness) }
        guard let response = try invoke(op: "explain", params: params, requiredFeatures: ["explain"]) else {
            return nil
        }
        if let error = response.error, error.code == "DENIED" {
            throw error
        }
        guard response.ok, let result = response.result,
              let payload = try? result.decode(ExplainWirePayload.self) else {
            return nil
        }
        return RulebookExplainResult(
            ruleId: payload.ruleId ?? ruleId,
            summary: payload.summary ?? payload.explanation ?? "",
            source: payload.source,
            providerId: response.provider
        )
    }
}
