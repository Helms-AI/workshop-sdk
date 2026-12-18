import Foundation

// MARK: - Normative Models (@helms-ai/scm-provider@1)

public enum SCMProviderKind: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case github
    case gitlab
    case bitbucket
    case gitCLI
}

public struct SCMAccountSummary: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let provider: SCMProviderKind
    public let handle: String
    public let displayName: String?
    public let avatarURL: String?
    public let host: String
    public let active: Bool

    public init(
        id: String,
        provider: SCMProviderKind,
        handle: String,
        displayName: String? = nil,
        avatarURL: String? = nil,
        host: String = "github.com",
        active: Bool = true
    ) {
        self.id = id
        self.provider = provider
        self.handle = handle
        self.displayName = displayName
        self.avatarURL = avatarURL
        self.host = host
        self.active = active
    }
}

public struct SCMRepositoryQuery: Codable, Equatable, Sendable {
    public let accountID: String?
    public let search: String?
    public let includePrivate: Bool?
    public let limit: Int?

    public init(
        accountID: String? = nil,
        search: String? = nil,
        includePrivate: Bool? = nil,
        limit: Int? = nil
    ) {
        self.accountID = accountID
        self.search = search
        self.includePrivate = includePrivate
        self.limit = limit
    }
}

public struct SCMRepositoryDescriptor: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let provider: SCMProviderKind
    public let owner: String
    public let name: String
    public let fullName: String
    public let cloneURL: String
    public let sshURL: String?
    public let defaultBranch: String
    public let isPrivate: Bool
    public let summary: String?
    public let localPath: String?
    public let currentBranch: String?
    public let isDirty: Bool?
    public let updatedAt: String?

    public init(
        id: String,
        provider: SCMProviderKind,
        owner: String,
        name: String,
        fullName: String,
        cloneURL: String,
        sshURL: String? = nil,
        defaultBranch: String = "main",
        isPrivate: Bool = false,
        summary: String? = nil,
        localPath: String? = nil,
        currentBranch: String? = nil,
        isDirty: Bool? = nil,
        updatedAt: String? = nil
    ) {
        self.id = id
        self.provider = provider
        self.owner = owner
        self.name = name
        self.fullName = fullName
        self.cloneURL = cloneURL
        self.sshURL = sshURL
        self.defaultBranch = defaultBranch
        self.isPrivate = isPrivate
        self.summary = summary
        self.localPath = localPath
        self.currentBranch = currentBranch
        self.isDirty = isDirty
        self.updatedAt = updatedAt
    }
}

public struct SCMCloneRequest: Codable, Equatable, Sendable {
    public let remoteURL: String
    public let destinationPath: String
    public let branch: String?
    public let accountID: String?

    public init(
        remoteURL: String,
        destinationPath: String,
        branch: String? = nil,
        accountID: String? = nil
    ) {
        self.remoteURL = remoteURL
        self.destinationPath = destinationPath
        self.branch = branch
        self.accountID = accountID
    }
}

public struct SCMCloneResult: Codable, Equatable, Sendable {
    public let ok: Bool
    public let localPath: String
    public let branch: String
    public let message: String
    public let repository: SCMRepositoryDescriptor?

    public init(
        ok: Bool,
        localPath: String,
        branch: String,
        message: String,
        repository: SCMRepositoryDescriptor? = nil
    ) {
        self.ok = ok
        self.localPath = localPath
        self.branch = branch
        self.message = message
        self.repository = repository
    }
}

public struct SCMRepositoryCollectionResult: Codable, Equatable, Sendable {
    public let repositories: [SCMRepositoryDescriptor]
    public let succeededProviders: [String]
    public let failedProviders: [String]

    public init(
        repositories: [SCMRepositoryDescriptor],
        succeededProviders: [String],
        failedProviders: [String]
    ) {
        self.repositories = repositories
        self.succeededProviders = succeededProviders
        self.failedProviders = failedProviders
    }
}

// MARK: - Collection Port (@helms-ai/scm-provider@1)

/// Fail-open collection port over `@helms-ai/scm-provider@1` supporting multiple connected SCM providers.
public struct SCMProviderPort: Sendable {
    public static let contract = "@helms-ai/scm-provider@1"
    public static let defaultRange = "^1.0.0"

    private struct AccountsWire: Decodable {
        let accounts: [SCMAccountSummary]
    }

    private struct RepositoriesWire: Decodable {
        let repositories: [SCMRepositoryDescriptor]
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = SCMProviderPort.defaultRange
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.explicitProvider = explicitProvider
        self.range = range
    }

    public func activePlan(requiredFeatures: [String] = []) -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: Self.contract,
            cardinality: "collection",
            range: range,
            requiredFeatures: requiredFeatures,
            container: container,
            injectedProviders: injectedProviders,
            explicitProvider: explicitProvider
        )
    }

    public func accounts() -> [SCMAccountSummary] {
        let providers = activePlan(requiredFeatures: ["accounts"]).selected
        var collected: [SCMAccountSummary] = []
        for provider in providers {
            guard let response = try? container.transport.invoke(descriptor: provider, op: "accounts", params: [:]),
                  response.ok,
                  let decoded = try? response.result?.decode(AccountsWire.self) else {
                continue
            }
            collected.append(contentsOf: decoded.accounts)
        }
        return collected
    }

    public func listRepositories(query: SCMRepositoryQuery = SCMRepositoryQuery()) -> SCMRepositoryCollectionResult {
        let providers = activePlan(requiredFeatures: ["listRepositories"]).selected
        let params = (try? SpiContractPlanHelper.encodeParams(query)) ?? [:]
        var repos: [SCMRepositoryDescriptor] = []
        var succeeded: [String] = []
        var failed: [String] = []

        for provider in providers {
            do {
                let response = try container.transport.invoke(descriptor: provider, op: "listRepositories", params: params)
                if response.ok, let decoded = try response.result?.decode(RepositoriesWire.self) {
                    repos.append(contentsOf: decoded.repositories)
                    succeeded.append(provider.id)
                } else {
                    failed.append(provider.id)
                }
            } catch {
                failed.append(provider.id)
            }
        }
        return SCMRepositoryCollectionResult(
            repositories: repos,
            succeededProviders: succeeded,
            failedProviders: failed
        )
    }

    public func inspectRepository(path: String) throws -> SCMRepositoryDescriptor? {
        let providers = activePlan(requiredFeatures: ["inspectRepository"]).selected
        for provider in providers {
            let response = try container.transport.invoke(
                descriptor: provider,
                op: "inspectRepository",
                params: ["path": .string(path)]
            )
            if let error = response.error {
                if error.code == "DENIED" { throw error }
                if error.code == "NOT_FOUND" || error.code == "UNSUPPORTED_OP" { continue }
                continue
            }
            if response.ok, let result = response.result {
                return try result.decode(SCMRepositoryDescriptor.self)
            }
        }
        return nil
    }

    public func cloneRepository(_ request: SCMCloneRequest) throws -> SCMCloneResult {
        let providers = activePlan(requiredFeatures: ["cloneRepository"]).selected
        let params = try SpiContractPlanHelper.encodeParams(request)
        for provider in providers {
            let response = try container.transport.invoke(descriptor: provider, op: "cloneRepository", params: params)
            if let error = response.error {
                if error.code == "DENIED" { throw error }
                if error.code == "UNSUPPORTED_OP" { continue }
                return SCMCloneResult(
                    ok: false,
                    localPath: request.destinationPath,
                    branch: request.branch ?? "main",
                    message: error.message
                )
            }
            if response.ok, let result = response.result {
                return try result.decode(SCMCloneResult.self)
            }
        }
        return SCMCloneResult(
            ok: false,
            localPath: request.destinationPath,
            branch: request.branch ?? "main",
            message: "No @helms-ai/scm-provider@1 provider supports cloneRepository."
        )
    }
}
