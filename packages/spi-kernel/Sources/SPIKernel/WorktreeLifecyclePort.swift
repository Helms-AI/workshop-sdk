import Foundation

/// Outcome returned by `worktree-lifecycle@1` operations (`scan`, `preview`, `adopt`, `create`, `remove`).
public struct WorktreeLifecycleOutcome: Codable, Equatable, Sendable {
    public let ok: Bool
    public let message: String
    public let path: String?
    public let providerId: String?
    public let usedFallback: Bool

    public init(
        ok: Bool,
        message: String,
        path: String? = nil,
        providerId: String? = nil,
        usedFallback: Bool = false
    ) {
        self.ok = ok
        self.message = message
        self.path = path
        self.providerId = providerId
        self.usedFallback = usedFallback
    }
}

/// Strictly typed singleton port for `worktree-lifecycle@1`.
/// Read-only `scan` degrades gracefully when unbound; mutating operations (`create`, `adopt`, `remove`) fail closed.
public struct WorktreeLifecyclePort: Sendable {
    public static let contract = "worktree-lifecycle@1"
    public static let defaultRange = "^1.0.0"
    public static let canonicalTemplate = "~/.worktrees/<repo>/<task>-<description>"

    private struct OutcomeWirePayload: Decodable {
        let message: String
        let path: String?
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = WorktreeLifecyclePort.defaultRange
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

    private func invoke(
        op: String,
        params: [String: SpiJsonValue],
        requiredFeatures: [String],
        failClosed: Bool
    ) throws -> SpiWireResponse? {
        guard let provider = activePlan(requiredFeatures: requiredFeatures).selected.first else {
            if failClosed {
                throw SpiProviderError(
                    code: "UNAVAILABLE",
                    message: "No worktree-lifecycle@1 provider available for '\(op)'"
                )
            }
            return nil
        }
        do {
            return try container.transport.invoke(descriptor: provider, op: op, params: params)
        } catch let err as SpiProviderError where err.code == "UNAVAILABLE" && !failClosed {
            return nil
        }
    }

    private func decodeOutcome(_ response: SpiWireResponse, op: String, failClosed: Bool) throws -> WorktreeLifecycleOutcome {
        if let error = response.error, error.code == "DENIED" {
            throw error
        }
        let payload = response.result.flatMap { try? $0.decode(OutcomeWirePayload.self) }
        if response.ok && payload == nil && failClosed {
            throw SpiProviderError(code: "INVALID_RESPONSE", message: "Missing worktree operation result.")
        }
        if !response.ok && failClosed {
            throw response.error ?? SpiProviderError(
                code: "PROVIDER_ERROR",
                message: payload?.message ?? "worktree-lifecycle@1::\(op) failed"
            )
        }
        return WorktreeLifecycleOutcome(
            ok: response.ok,
            message: payload?.message ?? response.error?.message ?? "",
            path: payload?.path,
            providerId: response.provider,
            usedFallback: false
        )
    }

    public func scan(template: String = WorktreeLifecyclePort.canonicalTemplate) throws -> WorktreeLifecycleOutcome {
        let params: [String: SpiJsonValue] = ["template": .string(template)]
        guard let response = try invoke(op: "scan", params: params, requiredFeatures: ["scan"], failClosed: false) else {
            return WorktreeLifecycleOutcome(ok: true, message: "", path: nil, providerId: nil, usedFallback: true)
        }
        return try decodeOutcome(response, op: "scan", failClosed: false)
    }

    public func preview(
        source: String,
        name: String? = nil,
        template: String = WorktreeLifecyclePort.canonicalTemplate
    ) throws -> WorktreeLifecycleOutcome {
        var params: [String: SpiJsonValue] = [
            "template": .string(template),
            "source": .string(source)
        ]
        if let name { params["name"] = .string(name) }
        guard let response = try invoke(op: "preview", params: params, requiredFeatures: ["preview"], failClosed: true) else {
            throw SpiProviderError(code: "UNAVAILABLE", message: "No worktree-lifecycle@1 provider for preview")
        }
        return try decodeOutcome(response, op: "preview", failClosed: true)
    }

    public func adopt(
        source: String,
        name: String? = nil,
        template: String = WorktreeLifecyclePort.canonicalTemplate
    ) throws -> WorktreeLifecycleOutcome {
        var params: [String: SpiJsonValue] = [
            "template": .string(template),
            "source": .string(source)
        ]
        if let name { params["name"] = .string(name) }
        guard let response = try invoke(op: "adopt", params: params, requiredFeatures: ["adopt"], failClosed: true) else {
            throw SpiProviderError(code: "UNAVAILABLE", message: "No worktree-lifecycle@1 provider for adopt")
        }
        return try decodeOutcome(response, op: "adopt", failClosed: true)
    }

    public func create(
        name: String,
        template: String = WorktreeLifecyclePort.canonicalTemplate
    ) throws -> WorktreeLifecycleOutcome {
        let params: [String: SpiJsonValue] = [
            "template": .string(template),
            "name": .string(name)
        ]
        guard let response = try invoke(op: "create", params: params, requiredFeatures: ["create"], failClosed: true) else {
            throw SpiProviderError(code: "UNAVAILABLE", message: "No worktree-lifecycle@1 provider for create")
        }
        return try decodeOutcome(response, op: "create", failClosed: true)
    }

    public func remove(
        source: String,
        name: String? = nil,
        template: String = WorktreeLifecyclePort.canonicalTemplate
    ) throws -> WorktreeLifecycleOutcome {
        var params: [String: SpiJsonValue] = [
            "template": .string(template),
            "source": .string(source)
        ]
        if let name { params["name"] = .string(name) }
        guard let response = try invoke(op: "remove", params: params, requiredFeatures: ["remove"], failClosed: true) else {
            throw SpiProviderError(code: "UNAVAILABLE", message: "No worktree-lifecycle@1 provider for remove")
        }
        return try decodeOutcome(response, op: "remove", failClosed: true)
    }
}
