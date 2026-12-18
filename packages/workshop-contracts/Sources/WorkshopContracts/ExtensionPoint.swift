import Foundation

/// Visibility is a publisher's upper bound. It never assigns the caller a trust level.
public enum PluginAudience: String, Codable, CaseIterable, Sendable {
    case system, firstParty, thirdParty
}
public struct ExtensionPoint<Input: Codable & Sendable, Output: Codable & Sendable>: Sendable {
    public let contract, operation: String
    public let audience: Set<PluginAudience>
    public init(contract: String, operation: String, audience: Set<PluginAudience> = []) {
        self.contract = contract
        self.operation = operation
        self.audience = audience
    }
    public var valid: Bool {
        let parts = contract.split(separator:"@",omittingEmptySubsequences:false)
        guard parts.count == 2, contract.utf8.count <= 128, AssistantCommands.identifier(operation) else { return false }
        let path = parts[0].split(separator:"/",omittingEmptySubsequences:false)
        let version = parts[1].split(separator:".",omittingEmptySubsequences:false)
        return path.count == 2 && path.allSatisfy { AssistantCommands.identifier(String($0)) } &&
            version.count == 2 && version.allSatisfy { value in
                guard let number = UInt16(value) else { return false }
                return String(number) == value
            }
    }
}
/// The host injects this narrow API only after discovery and binding.
@MainActor public protocol PluginPort<Input, Output> {
    associatedtype Input: Codable & Sendable
    associatedtype Output: Codable & Sendable
    func call(_ value: Input) throws -> Output
}

public struct PluginReply<Value: Codable & Sendable>: Codable, Sendable {
    public let id: String
    public let value: Value
    public init(id: String, value: Value) {
        self.id = id
        self.value = value
    }
}
