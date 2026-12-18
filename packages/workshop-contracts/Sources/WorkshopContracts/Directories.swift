public struct ProjectSummary: Identifiable, Codable, Equatable, Sendable {
    public let id, name, branch: String
    public init(id: String, name: String, branch: String) {
        self.id = id; self.name = name; self.branch = branch
    }
}

/// A display reference only. IDs do not authorize use of an account.
public struct AccountSummary: Identifiable, Codable, Equatable, Sendable {
    public let id, name, provider, target: String
    public let limited: Bool
    public init(id: String, name: String, provider: String, target: String, limited: Bool) {
        self.id = id; self.name = name; self.provider = provider; self.target = target; self.limited = limited
    }
}

public struct Assignment: Codable, Equatable, Sendable {
    public enum Role: String, Codable, Sendable { case off, attached, primary }
    public let projectID, accountID: String
    public var role: Role
    public init(projectID: String, accountID: String, role: Role) {
        self.projectID = projectID; self.accountID = accountID; self.role = role
    }
}

public struct AssignmentProposal: Codable, Equatable, Sendable {
    public let revision: Int
    public let accountID: String
    public let changes: [Assignment]
    public init(revision: Int, accountID: String, changes: [Assignment]) throws {
        guard revision >= 0, !accountID.isEmpty, !changes.isEmpty,
              changes.allSatisfy({ $0.accountID == accountID && !$0.projectID.isEmpty }),
              Set(changes.map(\.projectID)).count == changes.count else { throw BindingIssue.incompatible }
        self.revision = revision; self.accountID = accountID; self.changes = changes
    }
    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy:CodingKeys.self)
        try self.init(revision:fields.decode(Int.self,forKey:.revision),accountID:fields.decode(String.self,forKey:.accountID),
                      changes:fields.decode([Assignment].self,forKey:.changes))
    }
}

public struct DirectoryReply<Entry: Codable & Sendable>: Codable, Sendable {
    public let id: String
    public let entries: [Entry]
    public init(id: String, entries: [Entry]) { self.id = id; self.entries = entries }
}

public struct ProjectQuery: Codable, Sendable { public init() {} }
public struct AccountQuery: Codable, Sendable {
    public let provider, target: String
    public init(provider: String, target: String) { self.provider = provider; self.target = target }
}

public protocol DirectorySPI<Query, Entry>: Sendable {
    associatedtype Query: Codable & Sendable
    associatedtype Entry: Identifiable & Codable & Sendable
    var descriptor: ProviderDescriptor { get }
    func list(_ request: Request<Query>) throws -> DirectoryReply<Entry>
}

extension Request {
    public func validate(for descriptor: ProviderDescriptor, operation: String) throws {
        guard spi == descriptor.spiVersion, !id.isEmpty, contract == descriptor.contract,
              op == operation, descriptor.features.contains(operation) else { throw BindingIssue.incompatible }
    }
}

public enum DirectoryContract {
    public static let projects = "ade/projects@0.1"
    public static let accounts = "ade/connected-accounts@0.1"
    public static let assignments = "ade/project-accounts@0.1"
}
