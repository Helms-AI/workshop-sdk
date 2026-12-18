import Foundation

// MARK: - Normative Models (@helms-ai/workspace-window-policy@1)

public enum AppLaunchBehavior: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case projectsHub
    case restoreOpenWindows
    case bothHubAndRestored
}

public enum ProjectOpenBehavior: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case focusOrNewWindow
    case alwaysNewWindow
    case replaceCurrentWindow
}

public enum ProjectsHubAccessMode: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case titlebarAndShortcut
    case withLeftRail
    case floatingPaletteOnly
}

public enum LastWindowCloseBehavior: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case reopenProjectsHub
    case stayInMenuBar
    case quitApp
}

public struct WorkspaceWindowPolicy: Codable, Equatable, Hashable, Sendable {
    public let appLaunch: AppLaunchBehavior
    public let projectOpen: ProjectOpenBehavior
    public let hubAccess: ProjectsHubAccessMode
    public let lastWindowClose: LastWindowCloseBehavior

    public init(
        appLaunch: AppLaunchBehavior = .projectsHub,
        projectOpen: ProjectOpenBehavior = .focusOrNewWindow,
        hubAccess: ProjectsHubAccessMode = .titlebarAndShortcut,
        lastWindowClose: LastWindowCloseBehavior = .reopenProjectsHub
    ) {
        self.appLaunch = appLaunch
        self.projectOpen = projectOpen
        self.hubAccess = hubAccess
        self.lastWindowClose = lastWindowClose
    }

    public static let `default` = WorkspaceWindowPolicy()
}

public struct WorkspaceWindowPolicyPreset: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let summary: String
    public let policy: WorkspaceWindowPolicy

    public init(
        id: String,
        name: String,
        summary: String,
        policy: WorkspaceWindowPolicy
    ) {
        self.id = id
        self.name = name
        self.summary = summary
        self.policy = policy
    }
}

// MARK: - Fail-Open Singleton Port (@helms-ai/workspace-window-policy@1)

/// Fail-open singleton port over `@helms-ai/workspace-window-policy@1`.
public struct WorkspaceWindowPolicyPort: Sendable {
    public static let contract = "@helms-ai/workspace-window-policy@1"
    public static let defaultRange = "^1.0.0"

    private struct PresetsWire: Decodable {
        let presets: [WorkspaceWindowPolicyPreset]
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = WorkspaceWindowPolicyPort.defaultRange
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

    public func getPolicy() -> WorkspaceWindowPolicy {
        let plan = activePlan(requiredFeatures: ["getPolicy"])
        if let policy: WorkspaceWindowPolicy = try? SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "getPolicy",
            params: [:]
        ) {
            return policy
        }
        return .default
    }

    public func setPolicy(_ policy: WorkspaceWindowPolicy) throws -> WorkspaceWindowPolicy {
        let plan = activePlan(requiredFeatures: ["setPolicy"])
        let params = try SpiContractPlanHelper.encodeParams(policy)
        guard let updated: WorkspaceWindowPolicy = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "setPolicy",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No provider supports the requested update.")
        }
        return updated
    }

    public func listPresets() -> [WorkspaceWindowPolicyPreset] {
        let plan = activePlan(requiredFeatures: ["listPresets"])
        if let wire: PresetsWire = try? SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "listPresets",
            params: [:]
        ) {
            return wire.presets
        }
        return Self.builtInPresets
    }

    public static let builtInPresets: [WorkspaceWindowPolicyPreset] = []
}
