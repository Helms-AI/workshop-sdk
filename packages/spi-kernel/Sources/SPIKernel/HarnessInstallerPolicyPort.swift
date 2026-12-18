import Foundation

// MARK: - Normative Models (@helms-ai/harness-installer-policy@1)

/// Approval mode governing how harness package installations execute on a machine.
public enum HarnessInstallApprovalMode: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case askEveryTime
    case machinePolicy
    case denyAll
}

/// Scope at which a harness installer places executables or packages.
public enum HarnessInstallScope: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case userLocal
    case machineGlobal
    case projectLocal
}

/// Package manager method matched by machine policy allowlist rules.
public enum HarnessInstallerMethod: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case homebrewFormula
    case homebrewCask
    case npmGlobal
    case ghExtension
    case nativeInstaller
    case manual
}

/// Machine policy allowlist rule permitting quiet installation of a specific verified package.
public struct HarnessAllowedPackageRule: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let harnessID: String
    public let method: HarnessInstallerMethod
    public let packageIdentifier: String
    public let allowedScope: HarnessInstallScope
    public let allowQuietInstall: Bool
    public let requireChecksumVerification: Bool

    public init(
        id: String,
        harnessID: String,
        method: HarnessInstallerMethod,
        packageIdentifier: String,
        allowedScope: HarnessInstallScope = .userLocal,
        allowQuietInstall: Bool = true,
        requireChecksumVerification: Bool = true
    ) {
        self.id = id
        self.harnessID = harnessID
        self.method = method
        self.packageIdentifier = packageIdentifier
        self.allowedScope = allowedScope
        self.allowQuietInstall = allowQuietInstall
        self.requireChecksumVerification = requireChecksumVerification
    }
}

/// Machine-level harness installer policy governing prompts, quiet installs, and re-detection.
public struct HarnessInstallerPolicy: Codable, Equatable, Hashable, Sendable {
    public let approvalMode: HarnessInstallApprovalMode
    public let defaultScope: HarnessInstallScope
    public let recheckDiscoveryAfterInstall: Bool
    public let retainProcessLogs: Bool
    public let allowedRules: [HarnessAllowedPackageRule]

    public init(
        approvalMode: HarnessInstallApprovalMode = .askEveryTime,
        defaultScope: HarnessInstallScope = .userLocal,
        recheckDiscoveryAfterInstall: Bool = true,
        retainProcessLogs: Bool = true,
        allowedRules: [HarnessAllowedPackageRule] = []
    ) {
        self.approvalMode = approvalMode
        self.defaultScope = defaultScope
        self.recheckDiscoveryAfterInstall = recheckDiscoveryAfterInstall
        self.retainProcessLogs = retainProcessLogs
        self.allowedRules = allowedRules
    }

    public static let `default` = HarnessInstallerPolicy()
}

/// Proposed installation plan submitted for policy evaluation before execution.
public struct HarnessInstallPlanRequest: Codable, Equatable, Hashable, Sendable {
    public let harnessID: String
    public let method: HarnessInstallerMethod
    public let packageIdentifier: String
    public let target: String
    public let scope: HarnessInstallScope
    public let checksumVerified: Bool

    public init(
        harnessID: String,
        method: HarnessInstallerMethod,
        packageIdentifier: String,
        target: String = "mac-local",
        scope: HarnessInstallScope = .userLocal,
        checksumVerified: Bool = false
    ) {
        self.harnessID = harnessID
        self.method = method
        self.packageIdentifier = packageIdentifier
        self.target = target
        self.scope = scope
        self.checksumVerified = checksumVerified
    }
}

/// Policy verdict for a harness installation plan.
public enum HarnessInstallPolicyDecision: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case allowQuiet
    case requireReview
    case deny
}

/// Detailed policy evaluation result for a harness installation plan.
public struct HarnessInstallPlanEvaluation: Codable, Equatable, Hashable, Sendable {
    public let decision: HarnessInstallPolicyDecision
    public let requiresTerminalPreview: Bool
    public let matchedRuleID: String?
    public let reason: String
    public let failClosed: Bool

    public init(
        decision: HarnessInstallPolicyDecision,
        requiresTerminalPreview: Bool,
        matchedRuleID: String? = nil,
        reason: String,
        failClosed: Bool = false
    ) {
        self.decision = decision
        self.requiresTerminalPreview = requiresTerminalPreview
        self.matchedRuleID = matchedRuleID
        self.reason = reason
        self.failClosed = failClosed
    }
}

// MARK: - Fail-Closed Singleton Port (@helms-ai/harness-installer-policy@1)

/// Fail-closed singleton port over `@helms-ai/harness-installer-policy@1`.
/// Unbound or failing providers never authorize quiet installations.
public struct HarnessInstallerPolicyPort: Sendable {
    public static let contract = "@helms-ai/harness-installer-policy@1"
    public static let defaultRange = "^1.0.0"

    private struct RulesWire: Decodable {
        let rules: [HarnessAllowedPackageRule]
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = HarnessInstallerPolicyPort.defaultRange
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

    public func getPolicy() throws -> HarnessInstallerPolicy {
        let plan = activePlan(requiredFeatures: ["getPolicy"])
        guard let policy: HarnessInstallerPolicy = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "getPolicy",
            params: [:]
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/harness-installer-policy@1 provider is bound.")
        }
        return policy
    }

    public func setPolicy(_ policy: HarnessInstallerPolicy) throws -> HarnessInstallerPolicy {
        let plan = activePlan(requiredFeatures: ["setPolicy"])
        let params = try SpiContractPlanHelper.encodeParams(policy)
        guard let updated: HarnessInstallerPolicy = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "setPolicy",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/harness-installer-policy@1 provider supports setPolicy.")
        }
        return updated
    }

    public func listAllowedRules() throws -> [HarnessAllowedPackageRule] {
        let plan = activePlan(requiredFeatures: ["listAllowedRules"])
        guard let wire: RulesWire = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "listAllowedRules",
            params: [:]
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/harness-installer-policy@1 provider supports listAllowedRules.")
        }
        return wire.rules
    }

    /// Evaluates an install plan fail-closed: unbound or erroring providers return `.deny` with `failClosed: true`.
    public func evaluateInstall(_ request: HarnessInstallPlanRequest) -> HarnessInstallPlanEvaluation {
        let plan = activePlan(requiredFeatures: ["evaluateInstall"])
        do {
            let params = try SpiContractPlanHelper.encodeParams(request)
            guard let evaluation: HarnessInstallPlanEvaluation = try SpiContractPlanHelper.invokeSingleton(
                plan: plan,
                container: container,
                op: "evaluateInstall",
                params: params
            ) else {
                return HarnessInstallPlanEvaluation(
                    decision: .deny,
                    requiresTerminalPreview: true,
                    matchedRuleID: nil,
                    reason: "No @helms-ai/harness-installer-policy@1 provider is bound (fail-closed).",
                    failClosed: true
                )
            }
            return evaluation
        } catch {
            return HarnessInstallPlanEvaluation(
                decision: .deny,
                requiresTerminalPreview: true,
                matchedRuleID: nil,
                reason: error.localizedDescription,
                failClosed: true
            )
        }
    }
}
