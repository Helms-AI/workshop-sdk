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

public enum SCMRepositoryVisibility: String, Codable, CaseIterable, Sendable {
    case `private`, `internal`, `public`
}

/// A newer provider may add values. An unfamiliar one reads as `unknown`.
public enum SCMOwnerKind: String, Codable, CaseIterable, Sendable {
    case user, organization, unknown

    public init(from decoder: any Decoder) throws {
        self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
    }
}

/// Why an account can't create repositories for an owner. An unfamiliar value reads as `unknown`.
public enum SCMCreateRestriction: String, Codable, CaseIterable, Sendable {
    case memberPolicy = "member-policy"
    case notPermitted = "not-permitted"
    case ssoRequired = "sso-required"
    case unknown

    public init(from decoder: any Decoder) throws {
        self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
    }
}

/// An owner that an account can use: the account itself or one of its organizations.
public struct SCMOrganization: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let login: String
    public let displayName: String?
    public let avatarURL: String?
    public let kind: SCMOwnerKind
    public let canCreateRepository: Bool
    public let createRestriction: SCMCreateRestriction?
    public let allowedVisibilities: [SCMRepositoryVisibility]?

    public init(
        id: String, login: String, displayName: String? = nil, avatarURL: String? = nil, kind: SCMOwnerKind,
        canCreateRepository: Bool, createRestriction: SCMCreateRestriction? = nil,
        allowedVisibilities: [SCMRepositoryVisibility]? = nil
    ) {
        self.id = id
        self.login = login
        self.displayName = displayName
        self.avatarURL = avatarURL
        self.kind = kind
        self.canCreateRepository = canCreateRepository
        self.createRestriction = createRestriction
        self.allowedVisibilities = allowedVisibilities
    }
}

/// An account and the provider that owns it. Send every request for the account to that provider.
public struct SCMAccountListing: Equatable, Hashable, Sendable {
    public let providerID: String
    public let account: SCMAccountSummary

    public init(providerID: String, account: SCMAccountSummary) {
        self.providerID = providerID
        self.account = account
    }
}

/// Creates one empty repository. The host asks the person to confirm before it sends this.
public struct SCMRepositoryCreateRequest: Codable, Equatable, Hashable, Sendable {
    public static let maximumDescriptionLength = 350

    /// Repeat it only to retry the same request. The provider then returns the first result.
    public let requestID: String
    public let accountID: String
    public let owner: String
    public let name: String
    public let visibility: SCMRepositoryVisibility
    public let description: String?

    public init(
        requestID: String, accountID: String, owner: String, name: String,
        visibility: SCMRepositoryVisibility = .private, description: String? = nil
    ) {
        self.requestID = requestID
        self.accountID = accountID
        self.owner = owner
        self.name = name
        self.visibility = visibility
        self.description = description
    }

    public static func isValidName(_ name: String) -> Bool {
        name != "." && name != ".." && name.wholeMatch(of: /[A-Za-z0-9._\-]{1,100}/) != nil
    }
}

/// Points a remote of a local repository at a URL. It fetches and pushes nothing.
public struct SCMRemoteLinkRequest: Codable, Equatable, Hashable, Sendable {
    public let path: String
    public let remoteURL: String
    public let remoteName: String?
    /// Without this, a provider refuses to change a remote that already has another URL.
    public let replaceExisting: Bool?

    public init(path: String, remoteURL: String, remoteName: String? = nil, replaceExisting: Bool? = nil) {
        self.path = path
        self.remoteURL = remoteURL
        self.remoteName = remoteName
        self.replaceExisting = replaceExisting
    }

    /// False for a URL that contains a login, such as `https://name:key@host/app`.
    public static func isValidRemoteURL(_ url: String) -> Bool {
        let https = /https:\/\/[A-Za-z0-9][^\/@\s]*\/\S+/
        let ssh = /ssh:\/\/([A-Za-z0-9][^\/:@\s]*@)?[A-Za-z0-9][^\/@\s]*\/\S+/
        let short = /[A-Za-z0-9][^\/:@\s]*@[A-Za-z0-9][^\/:@\s]*:\S+/
        return url.unicodeScalars.count <= 2048
            && (url.wholeMatch(of: https) != nil || url.wholeMatch(of: ssh) != nil || url.wholeMatch(of: short) != nil)
    }
}

public struct SCMRemoteLinkResult: Codable, Equatable, Hashable, Sendable {
    public let path: String
    public let remoteName: String
    public let remoteURL: String
    public let previousRemoteURL: String?

    public init(path: String, remoteName: String, remoteURL: String, previousRemoteURL: String? = nil) {
        self.path = path
        self.remoteName = remoteName
        self.remoteURL = remoteURL
        self.previousRemoteURL = previousRemoteURL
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

// MARK: - Requests for one provider (1.1)

extension SCMProviderPort {
    private struct OrganizationsWire: Decodable { let organizations: [SCMOrganization] }
    private struct RepositoryWire: Decodable { let repository: SCMRepositoryDescriptor }

    private var client: ProjectProviderClient {
        ProjectProviderClient(
            contract: Self.contract, container: container, injectedProviders: injectedProviders,
            explicitProvider: explicitProvider, range: range
        )
    }

    /// Every account with the provider that owns it. Leaves out a provider that fails.
    public func accountListings() -> [SCMAccountListing] {
        activePlan(requiredFeatures: ["accounts"]).selected.flatMap { provider -> [SCMAccountListing] in
            guard let reply: AccountsWire = try? client.invoke("accounts", on: provider.id) else { return [] }
            return reply.accounts.map { SCMAccountListing(providerID: provider.id, account: $0) }
        }
    }

    public func organizations(accountID: String, providerID: String) throws -> [SCMOrganization] {
        let reply: OrganizationsWire = try client.invoke("organizations", on: providerID, ["accountID": .string(accountID)])
        return reply.organizations
    }

    public func createRepository(_ request: SCMRepositoryCreateRequest, providerID: String) throws -> SCMRepositoryDescriptor {
        guard ProjectProviderClient.isRequestID(request.requestID), !request.accountID.isBlank, !request.owner.isBlank,
              SCMRepositoryCreateRequest.isValidName(request.name),
              (request.description ?? "").count <= SCMRepositoryCreateRequest.maximumDescriptionLength else {
            throw ProjectProviderClient.invalidRequest("Check the account, owner, name and description of the new repository.")
        }
        let reply: RepositoryWire = try client.invoke(
            "createRepository", on: providerID, SpiContractPlanHelper.encodeParams(request)
        )
        let repository = reply.repository
        guard repository.owner.lowercased() == request.owner.lowercased(),
              repository.name.lowercased() == request.name.lowercased(),
              repository.isPrivate == (request.visibility != .public) else {
            throw client.invalidReply("\(repository.fullName) was created, but it isn't the repository you asked for. Check it on its host.")
        }
        return repository
    }

    public func linkRemote(_ request: SCMRemoteLinkRequest, providerID: String) throws -> SCMRemoteLinkResult {
        guard request.path.hasPrefix("/"), SCMRemoteLinkRequest.isValidRemoteURL(request.remoteURL),
              (request.remoteName ?? "origin").wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9._\-]{0,99}/) != nil else {
            throw ProjectProviderClient.invalidRequest("Use a folder path, a remote name and an HTTPS or SSH URL without a login.")
        }
        return try client.invoke("linkRemote", on: providerID, SpiContractPlanHelper.encodeParams(request))
    }
}
