import Foundation

/// A host-bound endpoint for one contract. Plugins cannot supply arbitrary URLs or headers.
@MainActor public protocol ServiceTransportSPI<Input,Output>: AnyObject {
    associatedtype Input: Codable & Sendable
    associatedtype Output: Codable & Sendable
    var descriptor: ProviderDescriptor { get }
    var contract: String { get }
    func send(_ request: Request<Input>) async throws -> PluginReply<Output>
}

/// The type and physical location are fixed when the host grants a document port.
public enum DocumentStorage {
    public static let contract = "ade/document-store@1.0"
    public enum Action<Value: Codable & Sendable>: Codable, Sendable {
        case read
        case replace(Value, expected: String?)
    }
    public struct Snapshot<Value: Codable & Sendable>: Codable, Sendable {
        public let version: String?
        public let value: Value?
        public init(version: String?, value: Value?) {
            self.version = version
            self.value = value
        }
    }
}

@MainActor public protocol DocumentStoreSPI<Value>: AnyObject {
    associatedtype Value: Codable & Sendable
    var descriptor: ProviderDescriptor { get }
    func apply(_ request: Request<DocumentStorage.Action<Value>>) throws -> PluginReply<DocumentStorage.Snapshot<Value>>
}
