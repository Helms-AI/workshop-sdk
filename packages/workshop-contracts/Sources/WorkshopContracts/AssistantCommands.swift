import Foundation

/// A local presentation contract. Identifiers select host-registered operations only.
public enum AssistantCommands {
    public static let contract = "ade/assistant-commands@0.1"
    public enum Availability: String, Codable, Sendable { case ready, disabled, unavailable, otherProject }
    public struct Entry: Identifiable, Codable, Equatable, Sendable {
        public let id, name, feature, contract: String
        public let revision: Int
        public let status: Availability
        public init(id: String, name: String, feature: String, contract: String, revision: Int, status: Availability) {
            self.id = id; self.name = name; self.feature = feature; self.contract = contract
            self.revision = revision; self.status = status
        }
        public var valid: Bool {
            identifier(id) && label(name) && label(feature) && label(contract) && contract.contains("@") && revision >= 0
        }
    }
    public struct Catalog: Codable, Equatable, Sendable {
        public let contract: String
        public let entries: [Entry]
        public init(entries: [Entry]) { contract = AssistantCommands.contract; self.entries = entries }
        public var valid: Bool {
            contract == AssistantCommands.contract && entries.count <= 100 &&
            entries.allSatisfy(\.valid) && Set(entries.map(\.id)).count == entries.count
        }
        public func matching(_ text: String) -> [Entry] {
            guard valid, text.hasPrefix("/") else { return [] }
            let terms = text.dropFirst().split(whereSeparator:\.isWhitespace)
            return entries.filter { entry in
                terms.allSatisfy { term in [entry.id,entry.name,entry.feature].contains { $0.localizedCaseInsensitiveContains(String(term)) } }
            }
        }
    }
    /// Optional projection of a plugin-owned request. Observing a receipt cannot approve or resend it.
    public struct Delivery: Codable, Equatable, Sendable {
        public enum Phase: String, Codable, Sendable { case accepted, reviewing, paused, complete }
        public static let contractID = "ade/delivery-status@0.1"
        public let contract, correlation, audience, reference: String
        public let phase: Phase
        public init(correlation: String, audience: String, reference: String, phase: Phase) {
            contract = Self.contractID
            self.correlation = correlation
            self.audience = audience
            self.reference = reference
            self.phase = phase
        }
        public var valid: Bool {
            contract == Self.contractID && [correlation,audience,reference].allSatisfy(AssistantCommands.label)
        }
        public var following: Bool { phase == .accepted || phase == .reviewing }
        public func follows(_ prior: Self, action: String) -> Bool {
            guard valid, prior.valid, prior.correlation == correlation, prior.audience == audience,
                  prior.reference == reference else { return false }
            switch (prior.phase,phase) {
            case (.accepted,.reviewing), (.reviewing,.complete): return action.isEmpty || action == "check"
            case (.accepted,.paused), (.reviewing,.paused): return action == "pause"
            case (.paused,.reviewing): return action == "resume"
            default: return false
            }
        }
    }
    public struct Selection: Codable, Equatable, Sendable {
        public let turn, product, action: String
        public let revision: Int
        public init(turn: String, product: String, action: String, revision: Int) {
            self.turn = turn; self.product = product; self.action = action; self.revision = revision
        }
    }
    private static func label(_ value: String) -> Bool {
        !value.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && value.utf8.count <= 128 &&
            value.rangeOfCharacter(from:.controlCharacters) == nil
    }
    public static func identifier(_ key: String) -> Bool {
        label(key) && key.split(separator:"-",omittingEmptySubsequences:false).allSatisfy { part in
            !part.isEmpty && part.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) }
        }
    }
}
