import Foundation

/// Resolved environment secrets returned by `secret-provider@0.1::resolve-env`.
public struct SecretResolveResult: Codable, Equatable, Sendable {
    public let values: [String: String]
    public let missing: [String]
    public let providerId: String?

    public init(
        values: [String: String],
        missing: [String] = [],
        providerId: String? = nil
    ) {
        self.values = values
        self.missing = missing
        self.providerId = providerId
    }
}

/// Available secret names returned by `secret-provider@0.1::list-names`.
public struct SecretNamesResult: Codable, Equatable, Sendable {
    public let names: [String]
    public let providerId: String?

    public init(names: [String], providerId: String? = nil) {
        self.names = names
        self.providerId = providerId
    }
}

/// Health report returned by `secret-provider@0.1::health`.
public struct SecretProviderHealth: Codable, Equatable, Sendable {
    public let ok: Bool
    public let backend: String?
    public let detail: String?
    public let providerId: String?

    public init(
        ok: Bool,
        backend: String? = nil,
        detail: String? = nil,
        providerId: String? = nil
    ) {
        self.ok = ok
        self.backend = backend
        self.detail = detail
        self.providerId = providerId
    }
}

/// Provisioning outcome returned by `secret-provider@0.1::provision`.
public struct SecretProvisionResult: Codable, Equatable, Sendable {
    public let provisioned: [String]
    public let skipped: [String]
    public let dryRun: Bool
    public let providerId: String?

    public init(
        provisioned: [String],
        skipped: [String] = [],
        dryRun: Bool = false,
        providerId: String? = nil
    ) {
        self.provisioned = provisioned
        self.skipped = skipped
        self.dryRun = dryRun
        self.providerId = providerId
    }
}

/// Strictly typed fail-closed singleton port for `secret-provider@0.1`.
/// Never fabricates or caches credentials when no provider is bound or when access is denied.
public struct SecretProviderPort: Sendable {
    public static let contract = "secret-provider@0.1"
    public static let defaultRange = "^0.1.0"

    private struct ResolveWirePayload: Decodable {
        let values: [String: String]?
        let env: [String: String]?
        let missing: [String]?
    }

    private struct ListNamesWirePayload: Decodable {
        let names: [String]
    }

    private struct HealthWirePayload: Decodable {
        let ok: Bool?
        let status: String?
        let backend: String?
        let detail: String?
    }

    private struct ProvisionWirePayload: Decodable {
        let provisioned: [String]?
        let skipped: [String]?
        let dryRun: Bool?
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = SecretProviderPort.defaultRange
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.explicitProvider = explicitProvider
        self.range = range
    }

    public func activePlan(requiredFeatures: [String] = []) -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: Self.contract, cardinality: "singleton", range: range,
            requiredFeatures: requiredFeatures, container: container,
            injectedProviders: injectedProviders, explicitProvider: explicitProvider
        )
    }

    private func invokeFailClosed(
        op: String,
        params: [String: SpiJsonValue],
        requiredFeatures: [String] = []
    ) throws -> SpiWireResponse {
        guard let provider = activePlan(requiredFeatures: requiredFeatures).selected.first else {
            throw SpiProviderError(
                code: "UNAVAILABLE",
                message: "No secret-provider@0.1 provider available for '\(op)' (fail-closed)"
            )
        }
        let response = try container.transport.invoke(descriptor: provider, op: op, params: params)
        if !response.ok {
            throw response.error ?? SpiProviderError(
                code: "PROVIDER_ERROR",
                message: "secret-provider@0.1::\(op) returned an error"
            )
        }
        return response
    }

    public func resolveEnv(
        names: [String],
        namespace: String? = nil,
        environment: String? = nil,
        repoRoot: String? = nil
    ) throws -> SecretResolveResult {
        var params: [String: SpiJsonValue] = ["names": .array(names.map(SpiJsonValue.string))]
        if let namespace { params["namespace"] = .string(namespace) }
        if let environment { params["environment"] = .string(environment) }
        if let repoRoot { params["repoRoot"] = .string(repoRoot) }
        let response = try invokeFailClosed(op: "resolve-env", params: params)
        guard let result = response.result,
              let payload = try? result.decode(ResolveWirePayload.self) else {
            throw SpiProviderError(code: "INVALID_RESPONSE", message: "Invalid resolve-env payload from secret-provider@0.1")
        }
        let values = payload.values ?? payload.env ?? [:]
        let missing = payload.missing ?? names.filter { values[$0] == nil }
        return SecretResolveResult(values: values, missing: missing, providerId: response.provider)
    }

    public func listNames(
        namespace: String? = nil,
        environment: String? = nil,
        prefix: String? = nil
    ) throws -> SecretNamesResult {
        var params: [String: SpiJsonValue] = [:]
        if let namespace { params["namespace"] = .string(namespace) }
        if let environment { params["environment"] = .string(environment) }
        if let prefix { params["prefix"] = .string(prefix) }
        let response = try invokeFailClosed(op: "list-names", params: params)
        guard let result = response.result,
              let payload = try? result.decode(ListNamesWirePayload.self) else {
            throw SpiProviderError(code: "INVALID_RESPONSE", message: "Invalid list-names payload from secret-provider@0.1")
        }
        return SecretNamesResult(names: payload.names, providerId: response.provider)
    }

    public func health(namespace: String? = nil) throws -> SecretProviderHealth {
        var params: [String: SpiJsonValue] = [:]
        if let namespace { params["namespace"] = .string(namespace) }
        let response = try invokeFailClosed(op: "health", params: params)
        let payload = response.result.flatMap { try? $0.decode(HealthWirePayload.self) }
        let healthy = payload?.ok ?? (payload?.status == "healthy" || payload?.status == "ok")
        return SecretProviderHealth(
            ok: healthy,
            backend: payload?.backend,
            detail: payload?.detail ?? payload?.status,
            providerId: response.provider
        )
    }

    public func provision(
        names: [String],
        target: String,
        namespace: String? = nil,
        environment: String? = nil,
        dryRun: Bool = false
    ) throws -> SecretProvisionResult {
        var params: [String: SpiJsonValue] = [
            "names": .array(names.map(SpiJsonValue.string)),
            "target": .string(target),
            "dryRun": .bool(dryRun)
        ]
        if let namespace { params["namespace"] = .string(namespace) }
        if let environment { params["environment"] = .string(environment) }
        let response = try invokeFailClosed(op: "provision", params: params, requiredFeatures: ["provision"])
        guard let result = response.result,
              let payload = try? result.decode(ProvisionWirePayload.self) else {
            throw SpiProviderError(code: "INVALID_RESPONSE", message: "Invalid provision payload from secret-provider@0.1")
        }
        return SecretProvisionResult(
            provisioned: payload.provisioned ?? [],
            skipped: payload.skipped ?? [],
            dryRun: payload.dryRun ?? dryRun,
            providerId: response.provider
        )
    }
}
