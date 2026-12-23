import Foundation

/// What to start: a project's own app, or a template that holds no project files.
public enum SandboxSource: Codable, Equatable, Hashable, Sendable {
    case project(profile: String?)
    case template(id: String)

    private enum Kind: String, Codable { case project, template }
    private enum CodingKeys: String, CodingKey { case kind, profile, id }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        switch try values.decode(Kind.self, forKey: .kind) {
        case .project: self = .project(profile: try values.decodeIfPresent(String.self, forKey: .profile))
        case .template: self = .template(id: try values.decode(String.self, forKey: .id))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .project(let profile):
            try values.encode(Kind.project, forKey: .kind)
            try values.encodeIfPresent(profile, forKey: .profile)
        case .template(let id):
            try values.encode(Kind.template, forKey: .kind)
            try values.encode(id, forKey: .id)
        }
    }
}

/// Who asked for a sandbox. It describes the request and grants nothing.
public enum SandboxOrigin: String, Codable, CaseIterable, Sendable {
    case person, assistant, agentSession, pullRequest, plugin
}

public struct SandboxCreateRequest: Codable, Equatable, Hashable, Sendable {
    /// One week.
    public static let maximumLifetimeSeconds = 604_800

    public let context: SandboxRequestContext
    public let source: SandboxSource
    /// What must stand between the sandbox and this Mac. The provider refuses when it cannot do exactly this.
    public let confinement: SandboxConfinement
    /// The review a person approved. The provider refuses with `REVIEW_CHANGED` when it no longer matches.
    public let reviewID: String?
    public let lifetimeSeconds: Int
    public let origin: SandboxOrigin

    public init(
        context: SandboxRequestContext, source: SandboxSource, confinement: SandboxConfinement, reviewID: String? = nil,
        lifetimeSeconds: Int, origin: SandboxOrigin
    ) {
        self.context = context
        self.source = source
        self.confinement = confinement
        self.reviewID = reviewID
        self.lifetimeSeconds = lifetimeSeconds
        self.origin = origin
    }
}

/// A confinement a provider knows, and why it cannot be used on this Mac now.
public struct SandboxConfinementOption: Codable, Equatable, Hashable, Sendable {
    public let confinement: SandboxConfinement
    public let issue: SandboxIssue?

    public init(_ confinement: SandboxConfinement, issue: SandboxIssue? = nil) {
        self.confinement = confinement
        self.issue = issue
    }
}

/// Whether a provider can start sandboxes now, and what to fix when it cannot.
public struct SandboxReadiness: Codable, Equatable, Sendable {
    public let version: String?
    public let confinements: [SandboxConfinementOption]
    /// Problems that stop every start.
    public let issues: [SandboxIssue]
    public var isReady: Bool { issues.isEmpty }

    public init(version: String?, confinements: [SandboxConfinementOption], issues: [SandboxIssue] = []) {
        self.version = version
        self.confinements = confinements
        self.issues = issues
    }

    /// Why this confinement cannot be used, or nil when it can. One the provider does not list is not offered.
    public func issue(for confinement: SandboxConfinement) -> SandboxIssue? {
        guard let option = confinements.first(where: { $0.confinement == confinement }) else {
            return SandboxIssue(
                code: SandboxErrorCode.confinementUnavailable, message: "The sandbox provider does not offer this isolation."
            )
        }
        return option.issue
    }
}

/// One thing a project asks to do.
public struct SandboxPermission: Codable, Equatable, Hashable, Identifiable, Sendable {
    public enum Kind: String, SandboxOpenValue, CaseIterable {
        case projectFiles, nativeProgram, terminal, outboundNetwork, localPort, image, storage, secret, unknown
    }

    public let id: String
    public let kind: Kind
    public let detail: String

    public init(id: String, kind: Kind, detail: String) {
        self.id = id
        self.kind = kind
        self.detail = detail
    }
}

/// What a person must approve before a project can start. Reading it approves nothing.
public struct SandboxReview: Codable, Equatable, Sendable {
    public let reviewID: String
    public let isApproved: Bool
    /// The confinement this review covers. Another one needs its own review.
    public let confinement: SandboxConfinement
    public let permissions: [SandboxPermission]

    public init(reviewID: String, isApproved: Bool, confinement: SandboxConfinement, permissions: [SandboxPermission]) {
        self.reviewID = reviewID
        self.isApproved = isApproved
        self.confinement = confinement
        self.permissions = permissions
    }
}

/// The sandboxes one provider reports, or why it could not report them.
public struct SandboxListing: Equatable, Sendable {
    public let providerID: String
    public let machines: [SandboxMachine]
    public let issue: SandboxIssue?

    public init(providerID: String, machines: [SandboxMachine], issue: SandboxIssue? = nil) {
        self.providerID = providerID
        self.machines = machines
        self.issue = issue
    }
}

public enum SandboxSweepMode: String, Codable, CaseIterable, Sendable {
    case preview, apply
}

/// Something a provider left behind after a crash or a failed cleanup.
public struct SandboxSweepItem: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let detail: String
    public let isRemoved: Bool

    public init(id: String, detail: String, isRemoved: Bool) {
        self.id = id
        self.detail = detail
        self.isRemoved = isRemoved
    }
}

public struct SandboxSweepResult: Codable, Equatable, Sendable {
    public let items: [SandboxSweepItem]

    public init(items: [SandboxSweepItem]) {
        self.items = items
    }
}

/// Fail-closed port over `@helms-ai/sandbox-runtime@1`.
///
/// New sandboxes go to the selected provider. Every other operation goes to the provider that started the sandbox, so
/// choosing another provider never strands one that is running.
///
/// The contract has no approve operation. A host collects approval itself, away from any command an agent can call.
public struct SandboxRuntimePort: Sendable {
    public static let contract = "@helms-ai/sandbox-runtime@1"
    public static let defaultRange = "^1.0.0"

    /// What a provider can declare. `watch` is served in process through `SandboxEventSource`.
    public enum Operation: String, CaseIterable, Sendable {
        case readiness, review, create, list, watch, extend, end, sweep
    }

    private struct ContextWire: Encodable { let context: SandboxRequestContext }
    private struct ReviewWire: Encodable {
        let context: SandboxRequestContext
        let source: SandboxSource
        let confinement: SandboxConfinement
    }
    private struct SweepWire: Encodable { let context: SandboxRequestContext; let mode: SandboxSweepMode }
    private struct MachinesWire: Decodable { let machines: [SandboxMachine] }
    private struct ChangeWire: Encodable {
        let context: SandboxRequestContext
        let id: String
        let generation: Int
        let expiresAtMilliseconds: Int64?
    }

    private let client: SandboxProviderClient

    public init(
        container: SpiContainer, injectedProviders: [SpiProviderDescriptor]? = nil, explicitProvider: String? = nil,
        range: String = SandboxRuntimePort.defaultRange
    ) {
        client = SandboxProviderClient(
            contract: Self.contract, container: container, injectedProviders: injectedProviders,
            explicitProvider: explicitProvider, range: range
        )
    }

    /// The provider that starts new sandboxes.
    public var provider: SpiProviderDescriptor? { client.selected }

    /// Every provider that can still hold sandboxes.
    public var installedProviders: [SpiProviderDescriptor] { client.installed }

    public func supports(_ operation: Operation, providerID: String) -> Bool {
        client.installed(providerID)?.effectiveFeatures.contains(operation.rawValue) == true
    }

    public func readiness(_ context: SandboxRequestContext) throws -> SandboxReadiness {
        try client.invoke(.readiness, on: client.requireSelected(), context, ContextWire(context: context))
    }

    public func review(
        _ source: SandboxSource, _ confinement: SandboxConfinement, _ context: SandboxRequestContext
    ) throws -> SandboxReview {
        try Self.requireKnown(confinement)
        let review: SandboxReview = try client.invoke(
            .review, on: client.requireSelected(), context, ReviewWire(context: context, source: source, confinement: confinement)
        )
        guard review.confinement == confinement else { throw client.invalidResponse("review") }
        return review
    }

    public func create(_ request: SandboxCreateRequest) throws -> SandboxMachine {
        guard (1...SandboxCreateRequest.maximumLifetimeSeconds).contains(request.lifetimeSeconds) else {
            throw SpiProviderError(code: "INVALID_PARAMS", message: "Choose a lifetime between one second and one week.")
        }
        try Self.requireKnown(request.confinement)
        let provider = try client.requireSelected()
        let machine: SandboxMachine = try client.invoke(.create, on: provider, request.context, request)
        guard machine.scope == request.context.scope, machine.confinement == request.confinement,
              Self.isValid([machine], from: provider) else {
            throw client.invalidResponse("create")
        }
        return machine
    }

    /// Asks each installed provider in turn. One that fails reports an issue and does not hide the others.
    public func list(_ context: SandboxRequestContext) -> [SandboxListing] {
        client.installed.map { provider in
            do {
                let result: MachinesWire = try client.invoke(.list, on: provider, context, ContextWire(context: context))
                guard Self.isValid(result.machines, from: provider) else { throw client.invalidResponse("list") }
                return SandboxListing(providerID: provider.id, machines: result.machines)
            } catch let error as SpiProviderError {
                return SandboxListing(providerID: provider.id, machines: [], issue: SandboxIssue(code: error.code, message: error.message))
            } catch {
                return SandboxListing(
                    providerID: provider.id, machines: [],
                    issue: SandboxIssue(code: "PROVIDER_ERROR", message: "The sandbox provider could not list its sandboxes.")
                )
            }
        }
    }

    /// Moves the end to an absolute time, so a repeated request changes nothing more.
    public func extend(
        _ machine: SandboxMachine, until expiresAtMilliseconds: Int64, _ context: SandboxRequestContext
    ) throws -> SandboxMachine {
        guard expiresAtMilliseconds > machine.startedAtMilliseconds,
              expiresAtMilliseconds >= machine.expiresAtMilliseconds ?? 0 else {
            throw SpiProviderError(code: "INVALID_PARAMS", message: "Choose a time after the sandbox would end.")
        }
        return try change(.extend, machine, context, expiresAtMilliseconds: expiresAtMilliseconds)
    }

    /// Stops the sandbox and removes what the provider made for it. Safe to repeat while the result is `cleanupPending`.
    public func end(_ machine: SandboxMachine, _ context: SandboxRequestContext) throws -> SandboxMachine {
        try change(.end, machine, context)
    }

    /// Finds what a provider created and no longer runs. Preview removes nothing.
    public func sweep(
        providerID: String, _ mode: SandboxSweepMode, _ context: SandboxRequestContext
    ) throws -> SandboxSweepResult {
        try client.invoke(.sweep, on: client.requireInstalled(providerID), context, SweepWire(context: context, mode: mode))
    }

    private func change(
        _ operation: Operation, _ machine: SandboxMachine, _ context: SandboxRequestContext, expiresAtMilliseconds: Int64? = nil
    ) throws -> SandboxMachine {
        let provider = try client.requireInstalled(machine.providerID)
        let result: SandboxMachine = try client.invoke(operation, on: provider, context, ChangeWire(
            context: context, id: machine.id, generation: machine.generation, expiresAtMilliseconds: expiresAtMilliseconds
        ))
        guard result.id == machine.id, result.generation == machine.generation, result.scope == machine.scope,
              Self.isValid([result], from: provider) else { throw client.invalidResponse(operation.rawValue) }
        return result
    }

    private static func requireKnown(_ confinement: SandboxConfinement) throws {
        guard confinement != .unknown else {
            throw SpiProviderError(code: "INVALID_PARAMS", message: "Choose how to isolate the sandbox.")
        }
    }

    private static func isValid(_ machines: [SandboxMachine], from provider: SpiProviderDescriptor) -> Bool {
        machines.allSatisfy { !$0.id.isEmpty && $0.providerID == provider.id } && Set(machines.map(\.id)).count == machines.count
    }
}

/// Picks a provider first and checks what it supports second, so a missing feature never routes to another provider.
struct SandboxProviderClient: Sendable {
    let contract: String
    let container: SpiContainer
    let injectedProviders: [SpiProviderDescriptor]?
    let explicitProvider: String?
    let range: String

    var selected: SpiProviderDescriptor? {
        plan(cardinality: "singleton", in: container, explicitProvider: explicitProvider).selected.first
    }

    /// Ignores the workspace's choice, which only decides where new sandboxes go.
    var installed: [SpiProviderDescriptor] {
        let unpinned = SpiContainer(providers: container.providers, transport: container.transport)
        return plan(cardinality: "collection", in: unpinned, explicitProvider: nil).selected
    }

    func installed(_ providerID: String) -> SpiProviderDescriptor? { installed.first { $0.id == providerID } }

    func requireSelected() throws -> SpiProviderDescriptor {
        guard let selected else {
            throw SpiProviderError(code: "UNBOUND", message: "No \(contract) provider is bound.")
        }
        return selected
    }

    func requireInstalled(_ providerID: String) throws -> SpiProviderDescriptor {
        guard let provider = installed(providerID) else {
            throw SpiProviderError(code: "UNBOUND", message: "The provider that started this sandbox is not available.")
        }
        return provider
    }

    func invoke<Request: Encodable, Result: Decodable>(
        _ operation: SandboxRuntimePort.Operation, on provider: SpiProviderDescriptor, _ context: SandboxRequestContext,
        _ request: Request
    ) throws -> Result {
        try invoke(operation.rawValue, on: provider, context, request)
    }

    func invoke<Request: Encodable, Result: Decodable>(
        _ operation: String, on provider: SpiProviderDescriptor, _ context: SandboxRequestContext, _ request: Request
    ) throws -> Result {
        guard !context.requestID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SpiProviderError(code: "INVALID_PARAMS", message: "A request needs an ID.")
        }
        guard provider.effectiveFeatures.contains(operation) else {
            throw SpiProviderError(code: "UNSUPPORTED", message: "The sandbox provider does not support this.")
        }
        let params = try SpiContractPlanHelper.encodeParams(request)
        let plan = SpiSelectionPlan(
            contract: contract, cardinality: "singleton", tier: "explicit", directive: provider.id, selected: [provider]
        )
        do {
            guard let result: Result = try SpiContractPlanHelper.invokeSingleton(
                plan: plan, container: container, op: operation, params: params
            ) else { throw invalidResponse(operation) }
            return result
        } catch is DecodingError {
            throw invalidResponse(operation)
        }
    }

    func invalidResponse(_ operation: String) -> SpiProviderError {
        SpiProviderError(code: "INVALID_RESPONSE", message: "The sandbox provider returned an invalid \(operation) result.")
    }

    private func plan(cardinality: String, in container: SpiContainer, explicitProvider: String?) -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: contract, cardinality: cardinality, range: range, requiredFeatures: [], container: container,
            injectedProviders: injectedProviders, explicitProvider: explicitProvider
        )
    }
}
