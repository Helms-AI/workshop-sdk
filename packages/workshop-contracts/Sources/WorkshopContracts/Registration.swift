import Foundation

/// Presentation contract for the disconnected Workshop account demo. No access token or credential is a field.
public enum Registration {
    public static let contract = "ade/registration-preview@0.2"
    public static let connector = "ade/account-connector-preview@0.1"

    public struct Field: Equatable, Codable, Sendable, Identifiable {
        public let key, value: String
        public var id: String { key }
        public init(_ key: String, _ value: String) { self.key = key; self.value = value }
    }
    public struct ExternalID: Hashable, Codable, Sendable {
        public let issuer, subject: String
        public init(issuer: String, subject: String) { self.issuer = issuer; self.subject = subject }
    }
    public struct Avatar: Equatable, Hashable, Codable, Sendable {
        public let sha256: String
        public let mime: String
        public let publicURL: URL?
        public let localPath: String?
        public init(sha256: String, mime: String, publicURL: URL? = nil, localPath: String? = nil) {
            self.sha256 = sha256
            self.mime = mime
            self.publicURL = publicURL
            self.localPath = localPath
        }
    }
    public struct Connection: Identifiable, Equatable, Codable, Sendable {
        public let id: ExternalID
        public let handle, suggestedName: String
        public let details: [Field]
        public let avatar: Avatar?
        public init(id: ExternalID, handle: String, suggestedName: String, details: [Field], avatar: Avatar? = nil) {
            self.id = id; self.handle = handle; self.suggestedName = suggestedName; self.details = details; self.avatar = avatar
        }
    }
    public struct Profile: Identifiable, Equatable, Codable, Sendable {
        public let id: UUID
        public let name: String
        public let fields: [Field]
        public let accounts: [Connection]
        public let avatar: Avatar?
        public init(id: UUID, name: String, fields: [Field], accounts: [Connection], avatar: Avatar? = nil) {
            self.id = id; self.name = name; self.fields = fields; self.accounts = accounts; self.avatar = avatar
        }
    }
    public struct Provider: Identifiable, Equatable, Codable, Sendable {
        public let id, name: String
        public init(id: String, name: String) { self.id = id; self.name = name }
    }
    public enum Purpose: Equatable, Codable, Sendable {
        case register, signIn, link(UUID)
    }
    public struct Consent: Codable, Sendable {
        public let purpose: Purpose
        public let selection: String
        public init(purpose: Purpose, selection: String) { self.purpose = purpose; self.selection = selection }
    }
    public struct Assertion: Codable, Sendable {
        public let id: String
        public let purpose: Purpose
        public let account: Connection
        public init(id: String, purpose: Purpose, account: Connection) {
            self.id = id; self.purpose = purpose; self.account = account
        }
    }
    public enum Action: Codable, Equatable, Sendable {
        case create(name: String, fields: [Field], using: ExternalID?)
        case update(name: String, fields: [Field])
        case link(ExternalID), signIn(ExternalID), signOut
        case localDemo(UUID)
    }
    public struct Change: Codable, Sendable {
        public let revision: Int
        public let action: Action
        public init(_ action: Action, revision: Int) { self.action = action; self.revision = revision }
    }
    public struct Receipt: Codable, Sendable {
        public let id: String
        public let revision: Int
        public let profile: Profile?
        public init(id: String, revision: Int, profile: Profile?) {
            self.id = id; self.revision = revision; self.profile = profile
        }
    }
    public enum Failure: Error, Sendable {
        case invalidProfile, unavailable, storeUnavailable, conflict, stale, alreadyLinked, ownedElsewhere, unlinked, signedOut, invalidProvider
    }
}

/// Only the trusted registration host receives provider ports. Demo choices are fixture identities.
@MainActor public protocol PreviewConnectorSPI {
    var descriptor: ProviderDescriptor { get }
    var provider: Registration.Provider { get }
    var examples: [Registration.Connection] { get }
    func authorize(_ request: Request<Registration.Consent>) throws -> Registration.Assertion
}

@MainActor public protocol PreviewRegistrationSPI: AnyObject {
    var descriptor: ProviderDescriptor { get }
    var storage: ProviderDescriptor { get }
    var providers: [Registration.Provider] { get }
    var revision: Int { get }
    var current: Registration.Profile? { get }
    var localExamples: [Registration.Profile] { get }
    func choices(issuer: String) -> [Registration.Connection]
    func perform(_ request: Request<Registration.Change>) async throws -> Registration.Receipt
}
