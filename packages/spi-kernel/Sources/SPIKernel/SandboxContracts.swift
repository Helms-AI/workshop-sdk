import Foundation

/// Who and what a sandbox belongs to. A provider returns it unchanged.
public struct SandboxScope: Codable, Equatable, Hashable, Sendable {
    public let projectID: String
    public let worktreePath: String?
    public let owner: String
    public let sessionID: String
    public let revision: String

    public init(projectID: String, worktreePath: String?, owner: String, sessionID: String, revision: String) {
        self.projectID = projectID
        self.worktreePath = worktreePath
        self.owner = owner
        self.sessionID = sessionID
        self.revision = revision
    }
}

/// Who is asking. A provider that sees the same `requestID` again repeats its answer and not the work.
public struct SandboxRequestContext: Codable, Equatable, Hashable, Sendable {
    public let requestID: String
    public let scope: SandboxScope

    public init(requestID: String, scope: SandboxScope) {
        self.requestID = requestID
        self.scope = scope
    }
}

/// A wire value that a newer provider may extend. An unfamiliar value reads as `unknown`, never as a known one.
public protocol SandboxOpenValue: RawRepresentable, Codable, Sendable where RawValue == String {
    static var unknown: Self { get }
}

extension SandboxOpenValue {
    public init(from decoder: any Decoder) throws {
        self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
    }
}

public enum SandboxState: String, SandboxOpenValue, CaseIterable {
    case starting, ready, degraded, stopping, ended, failed, cleanupPending, unknown

    /// Whether the machine can take a terminal.
    public var isRunning: Bool { self == .ready || self == .degraded }
}

/// What stands between the sandbox and this Mac.
public enum SandboxConfinement: String, SandboxOpenValue, CaseIterable {
    /// Programs run as the signed-in person.
    case none
    case container
    /// One virtual machine for the whole sandbox. Its workloads share a kernel.
    case virtualMachine
    /// Each workload has its own virtual machine.
    case virtualMachinePerWorkload
    case unknown
}

public enum SandboxNetworkAccess: String, SandboxOpenValue, CaseIterable {
    case allowed, denied, unknown
}

public enum SandboxInterface: String, SandboxOpenValue, CaseIterable {
    case terminal, logs, unknown
}

/// A link to something the sandbox serves. Show `address` as text. Open only `localURL`.
public struct SandboxEndpoint: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let address: String

    public init(id: String, title: String, address: String) {
        self.id = id
        self.title = title
        self.address = address
    }

    /// Nil when the address is anything but a plain web address on this Mac.
    public var localURL: URL? {
        guard let parts = URLComponents(string: address), parts.scheme == "http" || parts.scheme == "https",
              parts.user == nil, parts.password == nil, let host = parts.host?.lowercased(),
              ["127.0.0.1", "localhost", "[::1]", "::1"].contains(host) || host.hasSuffix(".localhost") else { return nil }
        return parts.url
    }
}

/// One program or container inside a sandbox.
public struct SandboxWorkload: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let state: SandboxState
    public let endpoints: [SandboxEndpoint]
    public let interfaces: [SandboxInterface]
    /// Workloads in the same sandbox that this one needs.
    public let connectsTo: [String]

    public init(
        id: String, name: String, state: SandboxState, endpoints: [SandboxEndpoint] = [],
        interfaces: [SandboxInterface] = [], connectsTo: [String] = []
    ) {
        self.id = id
        self.name = name
        self.state = state
        self.endpoints = endpoints
        self.interfaces = interfaces
        self.connectsTo = connectsTo
    }
}

/// Codes a provider returns for conditions the host handles.
public enum SandboxErrorCode {
    /// Nobody has approved this project.
    public static let reviewRequired = "REVIEW_REQUIRED"
    /// The project changed after the review named in the request.
    public static let reviewChanged = "REVIEW_CHANGED"
    /// The requested confinement cannot be used. A provider returns this and never substitutes another.
    public static let confinementUnavailable = "CONFINEMENT_UNAVAILABLE"
}

/// A stable code to act on and a sentence to show.
public struct SandboxIssue: Codable, Equatable, Hashable, Sendable {
    public let code: String
    public let message: String

    public init(code: String, message: String) {
        self.code = code
        self.message = message
    }
}

/// One sandbox. `generation` changes when the provider restarts it under the same ID.
public struct SandboxMachine: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let generation: Int
    public let providerID: String
    public let name: String
    public let scope: SandboxScope
    public let branch: String?
    public let confinement: SandboxConfinement
    public let outboundNetwork: SandboxNetworkAccess
    public let state: SandboxState
    public let workloads: [SandboxWorkload]
    public let startedAtMilliseconds: Int64
    public let expiresAtMilliseconds: Int64?
    public let issue: SandboxIssue?

    public init(
        id: String, generation: Int, providerID: String, name: String, scope: SandboxScope, branch: String? = nil,
        confinement: SandboxConfinement, outboundNetwork: SandboxNetworkAccess, state: SandboxState,
        workloads: [SandboxWorkload], startedAtMilliseconds: Int64, expiresAtMilliseconds: Int64? = nil,
        issue: SandboxIssue? = nil
    ) {
        self.id = id
        self.generation = generation
        self.providerID = providerID
        self.name = name
        self.scope = scope
        self.branch = branch
        self.confinement = confinement
        self.outboundNetwork = outboundNetwork
        self.state = state
        self.workloads = workloads
        self.startedAtMilliseconds = startedAtMilliseconds
        self.expiresAtMilliseconds = expiresAtMilliseconds
        self.issue = issue
    }
}

/// Measurements for one sandbox. Nil means the engine could not measure it. It never means zero.
public struct SandboxUsage: Codable, Equatable, Hashable, Sendable {
    /// 1 is one full processor core.
    public let processorFraction: Double?
    public let memoryBytes: Int64?
    public let memoryLimitBytes: Int64?
    public let receivedBytes: Int64?
    public let sentBytes: Int64?
    public let processCount: Int?

    public init(
        processorFraction: Double? = nil, memoryBytes: Int64? = nil, memoryLimitBytes: Int64? = nil,
        receivedBytes: Int64? = nil, sentBytes: Int64? = nil, processCount: Int? = nil
    ) {
        self.processorFraction = processorFraction
        self.memoryBytes = memoryBytes
        self.memoryLimitBytes = memoryLimitBytes
        self.receivedBytes = receivedBytes
        self.sentBytes = sentBytes
        self.processCount = processCount
    }
}
