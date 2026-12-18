import Foundation

// MARK: - Normative Models (@helms-ai/project-registry@1)

public enum WorktreeStrategy: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case centralizedCanonical
    case siblingDirectory
    case inRepoSubdir
    case customTemplate
}

public struct LocalStorageConfiguration: Codable, Equatable, Hashable, Sendable {
    public let rootDirectory: String
    public let ownerScopedLayout: Bool
    public let worktreeStrategy: WorktreeStrategy
    public let worktreeTemplate: String
    public let configured: Bool

    public init(
        rootDirectory: String = "~/GitHub",
        ownerScopedLayout: Bool = true,
        worktreeStrategy: WorktreeStrategy = .centralizedCanonical,
        worktreeTemplate: String = "~/.worktrees/<repo>/<task>-<description>",
        configured: Bool = false
    ) {
        self.rootDirectory = rootDirectory
        self.ownerScopedLayout = ownerScopedLayout
        self.worktreeStrategy = worktreeStrategy
        self.worktreeTemplate = worktreeTemplate
        self.configured = configured
    }

    public static let `default` = LocalStorageConfiguration()
}

public struct DerivedRootProposal: Codable, Equatable, Hashable, Sendable {
    public enum Confidence: String, Codable, Equatable, Hashable, Sendable {
        case high
        case medium
        case low
    }

    public let rootDirectory: String
    public let ownerScopedLayout: Bool
    public let sampleCount: Int
    public let confidence: Confidence

    public init(
        rootDirectory: String,
        ownerScopedLayout: Bool,
        sampleCount: Int,
        confidence: Confidence
    ) {
        self.rootDirectory = rootDirectory
        self.ownerScopedLayout = ownerScopedLayout
        self.sampleCount = sampleCount
        self.confidence = confidence
    }
}

public struct DiscoveredLocalRepo: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String { path }
    public let path: String
    public let name: String
    public let owner: String?
    public let remoteURL: String?
    public let branch: String
    public let alreadyRegistered: Bool

    public init(
        path: String,
        name: String,
        owner: String? = nil,
        remoteURL: String? = nil,
        branch: String = "main",
        alreadyRegistered: Bool = false
    ) {
        self.path = path
        self.name = name
        self.owner = owner
        self.remoteURL = remoteURL
        self.branch = branch
        self.alreadyRegistered = alreadyRegistered
    }
}

public struct WorkshopProjectRecord: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let localPath: String
    public let remoteURL: String?
    public let owner: String?
    public let defaultBranch: String
    public let activeWorktreePath: String?
    public let worktreeCount: Int
    public let lastOpenedAt: String?

    public init(
        id: String,
        name: String,
        localPath: String,
        remoteURL: String? = nil,
        owner: String? = nil,
        defaultBranch: String = "main",
        activeWorktreePath: String? = nil,
        worktreeCount: Int = 1,
        lastOpenedAt: String? = nil
    ) {
        self.id = id
        self.name = name
        self.localPath = localPath
        self.remoteURL = remoteURL
        self.owner = owner
        self.defaultBranch = defaultBranch
        self.activeWorktreePath = activeWorktreePath
        self.worktreeCount = worktreeCount
        self.lastOpenedAt = lastOpenedAt
    }
}

// MARK: - Pure Root Derivation Helper

/// Pure helper deriving a user's canonical clone root and owner-nesting convention from example checkout paths.
public enum ProjectRootDeriver {
    public static func derive(from samplePaths: [String]) -> DerivedRootProposal {
        let normalizedPaths = samplePaths
            .map { normalizePath($0) }
            .filter { !$0.isEmpty }
        guard !normalizedPaths.isEmpty else {
            return DerivedRootProposal(
                rootDirectory: "~/GitHub",
                ownerScopedLayout: true,
                sampleCount: 0,
                confidence: .low
            )
        }

        let splitComponents = normalizedPaths.map { pathComponents($0) }
        if splitComponents.count == 1, let parts = splitComponents.first {
            // Single checkout: if `<root>/<owner>/<repo>`, treat grandparent as root unless parent is home/root.
            if parts.count >= 4 {
                let ownerCandidate = parts[parts.count - 2]
                let looksFlatRoot = ["github", "code", "dev", "src", "projects", "repos", "workspace"].contains(ownerCandidate.lowercased())
                if looksFlatRoot {
                    return DerivedRootProposal(
                        rootDirectory: joinPath(Array(parts.dropLast(1))),
                        ownerScopedLayout: false,
                        sampleCount: 1,
                        confidence: .medium
                    )
                }
                return DerivedRootProposal(
                    rootDirectory: joinPath(Array(parts.dropLast(2))),
                    ownerScopedLayout: true,
                    sampleCount: 1,
                    confidence: .medium
                )
            }
            let parent = joinPath(Array(parts.dropLast(1)))
            return DerivedRootProposal(
                rootDirectory: parent.isEmpty ? "~/GitHub" : parent,
                ownerScopedLayout: false,
                sampleCount: 1,
                confidence: .low
            )
        }

        // Compute longest common prefix across all sample paths.
        var lcp = splitComponents[0]
        for comps in splitComponents.dropFirst() {
            let sharedCount = zip(lcp, comps).prefix(while: { $0 == $1 }).count
            lcp = Array(lcp.prefix(sharedCount))
        }

        // Never return a repo path itself as the common root if identical paths were passed.
        if lcp.count >= splitComponents[0].count, lcp.count > 1 {
            lcp = Array(lcp.dropLast(1))
        }

        let root = joinPath(lcp)
        let depthDeltas = splitComponents.map { max(0, $0.count - lcp.count) }
        let twoOrMoreLevels = depthDeltas.filter { $0 >= 2 }.count
        let ownerScoped = twoOrMoreLevels > depthDeltas.count / 2
        let allConsistent = Set(depthDeltas).count == 1 && !root.isEmpty && root != "/"

        return DerivedRootProposal(
            rootDirectory: root.isEmpty || root == "/" ? "~/GitHub" : root,
            ownerScopedLayout: ownerScoped,
            sampleCount: normalizedPaths.count,
            confidence: allConsistent ? .high : (root.isEmpty || root == "/" ? .low : .medium)
        )
    }

    private static func normalizePath(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.count > 1 && trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        return trimmed
    }

    private static func pathComponents(_ path: String) -> [String] {
        (path as NSString).pathComponents.filter { $0 != "/" }
    }

    private static func joinPath(_ components: [String]) -> String {
        guard !components.isEmpty else { return "" }
        if let first = components.first, first == "~" {
            return components.joined(separator: "/")
        }
        return "/" + components.joined(separator: "/")
    }
}

// MARK: - Fail-Closed Singleton Port (@helms-ai/project-registry@1)

/// Fail-closed singleton port over `@helms-ai/project-registry@1`.
public struct ProjectRegistryPort: Sendable {
    public static let contract = "@helms-ai/project-registry@1"
    public static let defaultRange = "^1.0.0"

    private struct RepositoriesWire: Decodable {
        let repositories: [DiscoveredLocalRepo]
    }

    private struct ProjectsWire: Decodable {
        let projects: [WorkshopProjectRecord]
    }

    private struct RemoveResultWire: Decodable {
        let removed: Bool
        let id: String
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = ProjectRegistryPort.defaultRange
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

    public func getStorageConfig() throws -> LocalStorageConfiguration {
        let plan = activePlan(requiredFeatures: ["getStorageConfig"])
        guard let result: LocalStorageConfiguration = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "getStorageConfig",
            params: [:]
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/project-registry@1 provider is bound.")
        }
        return result
    }

    public func setStorageConfig(_ config: LocalStorageConfiguration) throws -> LocalStorageConfiguration {
        let plan = activePlan(requiredFeatures: ["setStorageConfig"])
        let params = try SpiContractPlanHelper.encodeParams(config)
        guard let result: LocalStorageConfiguration = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "setStorageConfig",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/project-registry@1 provider supports setStorageConfig.")
        }
        return result
    }

    public func deriveRoot(samplePaths: [String]) throws -> DerivedRootProposal {
        let plan = activePlan(requiredFeatures: ["deriveRoot"])
        if let result: DerivedRootProposal = try? SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "deriveRoot",
            params: ["samplePaths": .array(samplePaths.map { .string($0) })]
        ) {
            return result
        }
        return ProjectRootDeriver.derive(from: samplePaths)
    }

    public func scanLocalRepositories(rootDirectory: String) throws -> [DiscoveredLocalRepo] {
        let plan = activePlan(requiredFeatures: ["scanLocalRepositories"])
        guard let result: RepositoriesWire = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "scanLocalRepositories",
            params: ["rootDirectory": .string(rootDirectory)]
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/project-registry@1 provider supports scanLocalRepositories.")
        }
        return result.repositories
    }

    public func listProjects() throws -> [WorkshopProjectRecord] {
        let plan = activePlan(requiredFeatures: ["listProjects"])
        guard let result: ProjectsWire = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "listProjects",
            params: [:]
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/project-registry@1 provider is bound.")
        }
        return result.projects
    }

    public func registerProject(_ project: WorkshopProjectRecord) throws -> WorkshopProjectRecord {
        let plan = activePlan(requiredFeatures: ["registerProject"])
        let params = try SpiContractPlanHelper.encodeParams(project)
        guard let result: WorkshopProjectRecord = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "registerProject",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/project-registry@1 provider supports registerProject.")
        }
        return result
    }

    public func removeProject(id: String) throws -> Bool {
        let plan = activePlan(requiredFeatures: ["removeProject"])
        guard let result: RemoveResultWire = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "removeProject",
            params: ["id": .string(id)]
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/project-registry@1 provider supports removeProject.")
        }
        return result.removed
    }
}
