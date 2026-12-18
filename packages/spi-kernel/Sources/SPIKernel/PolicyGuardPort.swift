import Foundation

/// Policy verdict returned by `policy-guard@1` pipeline stages.
public enum PolicyDecision: String, Codable, Equatable, Sendable {
    case allow
    case ask
    case deny
}

/// Aggregated fail-closed verdict from running all `policy-guard@1` stages.
public struct PolicyGuardVerdict: Codable, Equatable, Sendable {
    public let decision: PolicyDecision
    public let shortCircuited: Bool
    public let failClosed: Bool
    public let executedStages: Int
    public let reason: String?
    public let ruleId: String?
    public let decidingProvider: String?

    public init(
        decision: PolicyDecision,
        shortCircuited: Bool,
        failClosed: Bool,
        executedStages: Int,
        reason: String? = nil,
        ruleId: String? = nil,
        decidingProvider: String? = nil
    ) {
        self.decision = decision
        self.shortCircuited = shortCircuited
        self.failClosed = failClosed
        self.executedStages = executedStages
        self.reason = reason
        self.ruleId = ruleId
        self.decidingProvider = decidingProvider
    }

    public var isAllowed: Bool { decision == .allow }
}

/// Strictly typed fail-closed pipeline port for `policy-guard@1`.
/// Runs all resolved stages in order with fail-fast-deny semantics.
public struct PolicyGuardPort: Sendable {
    public static let contract = "policy-guard@1"
    public static let defaultRange = "^1.0.0"

    private struct VerdictWirePayload: Decodable {
        let decision: PolicyDecision
        let reason: String?
        let ruleId: String?
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let range: String
    private let allowWhenEmpty: Bool

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        range: String = PolicyGuardPort.defaultRange,
        allowWhenEmpty: Bool = false
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.range = range
        self.allowWhenEmpty = allowWhenEmpty
    }

    public func activePlan(requiredFeatures: [String] = []) -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: Self.contract, cardinality: "pipeline", range: range,
            requiredFeatures: requiredFeatures, container: container,
            injectedProviders: injectedProviders, explicitProvider: nil
        )
    }

    public func evaluateCommand(
        command: String,
        cwd: String? = nil,
        harness: String? = nil,
        env: [String: String]? = nil
    ) -> PolicyGuardVerdict {
        var params: [String: SpiJsonValue] = ["command": .string(command)]
        if let cwd { params["cwd"] = .string(cwd) }
        if let harness { params["harness"] = .string(harness) }
        if let env { params["env"] = .object(env.mapValues(SpiJsonValue.string)) }
        return runPipeline(op: "evaluate-command", params: params, requiredFeatures: [])
    }

    public func evaluateNetwork(
        url: String,
        method: String? = nil,
        harness: String? = nil
    ) -> PolicyGuardVerdict {
        var params: [String: SpiJsonValue] = ["url": .string(url)]
        if let method { params["method"] = .string(method) }
        if let harness { params["harness"] = .string(harness) }
        return runPipeline(op: "evaluate-network", params: params, requiredFeatures: ["evaluate-network"])
    }

    public func evaluateFileWrite(
        path: String,
        harness: String? = nil
    ) -> PolicyGuardVerdict {
        var params: [String: SpiJsonValue] = ["path": .string(path)]
        if let harness { params["harness"] = .string(harness) }
        return runPipeline(op: "evaluate-file-write", params: params, requiredFeatures: ["evaluate-file-write"])
    }

    private func runPipeline(
        op: String,
        params: [String: SpiJsonValue],
        requiredFeatures: [String]
    ) -> PolicyGuardVerdict {
        let stages = activePlan(requiredFeatures: requiredFeatures).selected
        guard !stages.isEmpty else {
            if allowWhenEmpty {
                return PolicyGuardVerdict(decision: .allow, shortCircuited: false, failClosed: false, executedStages: 0)
            }
            return PolicyGuardVerdict(
                decision: .deny,
                shortCircuited: true,
                failClosed: true,
                executedStages: 0,
                reason: "No policy-guard@1 provider available (fail-closed)"
            )
        }
        var overall: PolicyDecision = .allow
        var askReason: String?
        var askRuleId: String?
        var askProvider: String?
        var executed = 0
        for provider in stages {
            executed += 1
            let response: SpiWireResponse
            do {
                response = try container.transport.invoke(descriptor: provider, op: op, params: params)
            } catch {
                return PolicyGuardVerdict(
                    decision: .deny,
                    shortCircuited: true,
                    failClosed: true,
                    executedStages: executed,
                    reason: error.localizedDescription,
                    decidingProvider: provider.id
                )
            }
            guard response.ok, let result = response.result,
                  let verdict = try? result.decode(VerdictWirePayload.self) else {
                return PolicyGuardVerdict(
                    decision: .deny,
                    shortCircuited: true,
                    failClosed: true,
                    executedStages: executed,
                    reason: response.error?.message ?? "Invalid policy verdict from \(provider.id)",
                    decidingProvider: provider.id
                )
            }
            switch verdict.decision {
            case .deny:
                return PolicyGuardVerdict(
                    decision: .deny,
                    shortCircuited: true,
                    failClosed: false,
                    executedStages: executed,
                    reason: verdict.reason,
                    ruleId: verdict.ruleId,
                    decidingProvider: provider.id
                )
            case .ask:
                if overall == .allow {
                    overall = .ask
                    askReason = verdict.reason
                    askRuleId = verdict.ruleId
                    askProvider = provider.id
                }
            case .allow:
                break
            }
        }
        return PolicyGuardVerdict(
            decision: overall,
            shortCircuited: false,
            failClosed: false,
            executedStages: executed,
            reason: askReason,
            ruleId: askRuleId,
            decidingProvider: askProvider
        )
    }
}
