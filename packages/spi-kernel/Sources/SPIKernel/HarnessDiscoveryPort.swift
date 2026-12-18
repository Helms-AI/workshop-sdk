import Foundation

/// Contract-bound scope for `harness-discovery@1` queries.
public enum HarnessDiscoveryScope: String, Codable, Equatable, Sendable {
    case global
    case project
}

/// Canonical `HarnessInfo` projection from `harness-discovery@1`.
public struct DiscoveredHarnessInfo: Codable, Equatable, Sendable {
    public let id: String?
    public let configDir: String?
    public let adapter: String?
    public let binaryVersion: String?
    public let version: String?
    public let detected: Bool?

    public init(
        id: String? = nil,
        configDir: String? = nil,
        adapter: String? = nil,
        binaryVersion: String? = nil,
        version: String? = nil,
        detected: Bool? = nil
    ) {
        self.id = id
        self.configDir = configDir
        self.adapter = adapter
        self.binaryVersion = binaryVersion
        self.version = version
        self.detected = detected
    }
}

/// Result of `harness-discovery@1::detect`.
public struct HarnessDiscoveryResult: Codable, Equatable, Sendable {
    public let detectedIds: [String]
    public let harnesses: [String: DiscoveredHarnessInfo]
    public let updatedAt: String?
    public let providerId: String?
    public let usedFallback: Bool

    public init(
        detectedIds: [String],
        harnesses: [String: DiscoveredHarnessInfo],
        updatedAt: String? = nil,
        providerId: String? = nil,
        usedFallback: Bool = false
    ) {
        self.detectedIds = detectedIds
        self.harnesses = harnesses
        self.updatedAt = updatedAt
        self.providerId = providerId
        self.usedFallback = usedFallback
    }
}

/// Result of `harness-discovery@1::resolve-homes`.
public struct HarnessHomesResult: Codable, Equatable, Sendable {
    public let homes: [String: String]
    public let updatedAt: String?
    public let providerId: String?
    public let usedFallback: Bool

    public init(
        homes: [String: String],
        updatedAt: String? = nil,
        providerId: String? = nil,
        usedFallback: Bool = false
    ) {
        self.homes = homes
        self.updatedAt = updatedAt
        self.providerId = providerId
        self.usedFallback = usedFallback
    }
}

/// Built-in fallback strategy for fail-open `harness-discovery@1` consumption when zero providers are bound.
public protocol HarnessDiscoveryFallback: Sendable {
    func detect(scope: HarnessDiscoveryScope, repoRoot: String?) -> HarnessDiscoveryResult
    func resolveHomes() -> HarnessHomesResult
}

/// Deterministic empty fallback used when no discovery provider is installed or enabled.
public struct EmptyHarnessDiscoveryFallback: HarnessDiscoveryFallback {
    public init() {}

    public func detect(scope: HarnessDiscoveryScope, repoRoot: String?) -> HarnessDiscoveryResult {
        HarnessDiscoveryResult(detectedIds: [], harnesses: [:], updatedAt: nil, providerId: nil, usedFallback: true)
    }

    public func resolveHomes() -> HarnessHomesResult {
        HarnessHomesResult(homes: [:], updatedAt: nil, providerId: nil, usedFallback: true)
    }
}

/// Strictly typed consumer port for `harness-discovery@1` backed by `SpiContainer`.
/// Decouples Workshop from concrete discovery providers while preserving fail-open fallback and explicit host denials.
public struct HarnessDiscoveryPort: Sendable {
    public static let contract = "harness-discovery@1"
    public static let defaultRange = "^1.0.0"

    private struct DetectWirePayload: Decodable {
        let detectedIds: [String]
        let harnesses: [String: DiscoveredHarnessInfo]
        let updatedAt: String?
    }

    private struct HomesWirePayload: Decodable {
        let homes: [String: String]
        let updatedAt: String?
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String
    private let fallback: any HarnessDiscoveryFallback

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = HarnessDiscoveryPort.defaultRange,
        fallback: any HarnessDiscoveryFallback = EmptyHarnessDiscoveryFallback()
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

    public func detect(
        scope: HarnessDiscoveryScope = .global,
        repoRoot: String? = nil
    ) throws -> HarnessDiscoveryResult {
        var params: [String: SpiJsonValue] = ["scope": .string(scope.rawValue)]
        if let repoRoot { params["repoRoot"] = .string(repoRoot) }
        guard let response = try invoke(op: "detect", params: params) else {
            return fallback.detect(scope: scope, repoRoot: repoRoot)
        }
        if response.ok, let result = response.result,
           let decoded = try? result.decode(DetectWirePayload.self) {
            return HarnessDiscoveryResult(
                detectedIds: decoded.detectedIds,
                harnesses: decoded.harnesses,
                updatedAt: decoded.updatedAt,
                providerId: response.provider,
                usedFallback: false
            )
        }
        if let error = response.error, error.code == "DENIED" {
            throw error
        }
        return fallback.detect(scope: scope, repoRoot: repoRoot)
    }

    public func resolveHomes() throws -> HarnessHomesResult {
        guard let response = try invoke(op: "resolve-homes", params: [:]) else {
            return fallback.resolveHomes()
        }
        if response.ok, let result = response.result,
           let decoded = try? result.decode(HomesWirePayload.self) {
            return HarnessHomesResult(
                homes: decoded.homes,
                updatedAt: decoded.updatedAt,
                providerId: response.provider,
                usedFallback: false
            )
        }
        if let error = response.error, error.code == "DENIED" {
            throw error
        }
        return fallback.resolveHomes()
    }

    /// Invokes `harness-discovery@1::list-models` against the highest-priority eligible provider advertising `list-models`.
    public func listModels(mode: String = "auto") throws -> SpiWireResponse? {
        guard let response = try invoke(op: "list-models", params: ["mode": .string(mode)], requiredFeatures: ["list-models"]) else {
            return nil
        }
        if let error = response.error, error.code == "DENIED" {
            throw error
        }
        return response
    }
}
