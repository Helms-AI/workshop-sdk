import Foundation

/// One discrete token/chip item inside a structured multi-value input.
public struct TokenItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let label: String
    public let secondaryLabel: String?

    public init(id: String, label: String, secondaryLabel: String? = nil) {
        self.id = id
        self.label = label
        self.secondaryLabel = secondaryLabel
    }
}

/// Result of submitting a draft string in a token/chip input field.
public enum TokenDraftCommit: Sendable, Equatable {
    /// Trimmed value ready to be validated and added by the caller.
    case add(String)
    /// Draft was empty or whitespace-only.
    case empty
    /// Draft matches an existing token's `id` or `label`.
    case duplicate(String)

    /// Evaluates a draft submission against existing tokens.
    public static func evaluate(draft: String, existing: [TokenItem]) -> TokenDraftCommit {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }
        if existing.contains(where: { $0.id == trimmed || $0.label == trimmed }) {
            return .duplicate(trimmed)
        }
        return .add(trimmed)
    }

    /// Only a successful `.add` clears the draft input.
    public var clearsDraft: Bool {
        if case .add = self { return true }
        return false
    }
}
