import Foundation

// MARK: - Normative Models (@helms-ai/wiki-provisioner@1)

/// Observed availability state of a repository's Wiki surface.
public enum WikiAvailabilityState: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case enabled
    case disabled
    case uninitialized
    case permissionDenied
    case unknown
}

/// Individual Wiki page specification managed by the provisioner.
public struct WikiPageSpec: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String { slug }
    public let slug: String
    public let title: String
    public let sourcePath: String

    public init(slug: String, title: String, sourcePath: String) {
        self.slug = slug
        self.title = title
        self.sourcePath = sourcePath
    }
}

/// Current repository Wiki status returned by `inspectStatus`.
public struct WikiProvisionStatus: Codable, Equatable, Hashable, Sendable {
    public let repository: String
    public let availability: WikiAvailabilityState
    public let wikiRemoteURL: String?
    public let pageCount: Int
    public let canProvision: Bool
    public let summary: String

    public init(
        repository: String,
        availability: WikiAvailabilityState,
        wikiRemoteURL: String? = nil,
        pageCount: Int = 0,
        canProvision: Bool = false,
        summary: String
    ) {
        self.repository = repository
        self.availability = availability
        self.wikiRemoteURL = wikiRemoteURL
        self.pageCount = pageCount
        self.canProvision = canProvision
        self.summary = summary
    }
}

/// Dry-run plan detailing actions required to initialize or update a repository Wiki.
public struct WikiProvisionPlan: Codable, Equatable, Hashable, Sendable {
    public let repository: String
    public let availability: WikiAvailabilityState
    public let actionable: Bool
    public let steps: [String]
    public let pages: [WikiPageSpec]
    public let blockedReason: String?

    public init(
        repository: String,
        availability: WikiAvailabilityState,
        actionable: Bool,
        steps: [String],
        pages: [WikiPageSpec],
        blockedReason: String? = nil
    ) {
        self.repository = repository
        self.availability = availability
        self.actionable = actionable
        self.steps = steps
        self.pages = pages
        self.blockedReason = blockedReason
    }
}

/// Authorized request to provision a repository Wiki and seed initial pages.
public struct WikiProvisionRequest: Codable, Equatable, Hashable, Sendable {
    public let requestID: String
    public let idempotencyID: String
    public let repository: String
    public let enableIfDisabled: Bool
    public let pages: [WikiPageSpec]

    public init(
        requestID: String,
        idempotencyID: String,
        repository: String,
        enableIfDisabled: Bool = false,
        pages: [WikiPageSpec]
    ) {
        self.requestID = requestID
        self.idempotencyID = idempotencyID
        self.repository = repository
        self.enableIfDisabled = enableIfDisabled
        self.pages = pages
    }
}

/// Outcome of provisioning a repository Wiki.
public struct WikiProvisionResult: Codable, Equatable, Hashable, Sendable {
    public let ok: Bool
    public let availability: WikiAvailabilityState
    public let provisionedPages: [String]
    public let revision: String?
    public let message: String

    public init(
        ok: Bool,
        availability: WikiAvailabilityState,
        provisionedPages: [String] = [],
        revision: String? = nil,
        message: String
    ) {
        self.ok = ok
        self.availability = availability
        self.provisionedPages = provisionedPages
        self.revision = revision
        self.message = message
    }
}

/// Authorized request to synchronize projected pages into an enabled repository Wiki.
public struct WikiSyncRequest: Codable, Equatable, Hashable, Sendable {
    public let requestID: String
    public let idempotencyID: String
    public let repository: String
    public let pages: [WikiPageSpec]
    public let commitMessage: String

    public init(
        requestID: String,
        idempotencyID: String,
        repository: String,
        pages: [WikiPageSpec],
        commitMessage: String
    ) {
        self.requestID = requestID
        self.idempotencyID = idempotencyID
        self.repository = repository
        self.pages = pages
        self.commitMessage = commitMessage
    }
}

/// Outcome of synchronizing Wiki pages.
public struct WikiSyncResult: Codable, Equatable, Hashable, Sendable {
    public let ok: Bool
    public let syncedPages: [String]
    public let revision: String?
    public let message: String

    public init(
        ok: Bool,
        syncedPages: [String] = [],
        revision: String? = nil,
        message: String
    ) {
        self.ok = ok
        self.syncedPages = syncedPages
        self.revision = revision
        self.message = message
    }
}

// MARK: - Fail-Closed Singleton Port (@helms-ai/wiki-provisioner@1)

/// Fail-closed singleton port over `@helms-ai/wiki-provisioner@1`.
/// Always fails closed when unbound, denied, or when repository Wikis are disabled.
public struct WikiProvisionerPort: Sendable {
    public static let contract = "@helms-ai/wiki-provisioner@1"
    public static let defaultRange = "^1.0.0"

    private struct PlanRequestWire: Encodable {
        let repository: String
        let pages: [WikiPageSpec]
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = WikiProvisionerPort.defaultRange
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

    public func inspectStatus(repository: String) throws -> WikiProvisionStatus {
        let plan = activePlan(requiredFeatures: ["inspectStatus"])
        guard let status: WikiProvisionStatus = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "inspectStatus",
            params: ["repository": .string(repository)]
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/wiki-provisioner@1 provider is bound.")
        }
        return status
    }

    public func planProvision(repository: String, pages: [WikiPageSpec]) throws -> WikiProvisionPlan {
        let plan = activePlan(requiredFeatures: ["planProvision"])
        let params = try SpiContractPlanHelper.encodeParams(PlanRequestWire(repository: repository, pages: pages))
        guard let result: WikiProvisionPlan = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "planProvision",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/wiki-provisioner@1 provider supports planProvision.")
        }
        return result
    }

    public func provision(_ request: WikiProvisionRequest) throws -> WikiProvisionResult {
        let plan = activePlan(requiredFeatures: ["provision"])
        let params = try SpiContractPlanHelper.encodeParams(request)
        guard let result: WikiProvisionResult = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "provision",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/wiki-provisioner@1 provider supports provision.")
        }
        return result
    }

    public func syncPages(_ request: WikiSyncRequest) throws -> WikiSyncResult {
        let plan = activePlan(requiredFeatures: ["syncPages"])
        let params = try SpiContractPlanHelper.encodeParams(request)
        guard let result: WikiSyncResult = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "syncPages",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/wiki-provisioner@1 provider supports syncPages.")
        }
        return result
    }
}
