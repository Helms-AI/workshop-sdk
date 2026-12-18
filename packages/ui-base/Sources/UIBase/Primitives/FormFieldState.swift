import Foundation

/// Validation state of a form field or control.
public enum ValidationState: Sendable, Equatable {
    case idle
    case valid
    case invalid(String)

    /// Error message when `.invalid`, otherwise `nil`.
    public var errorMessage: String? {
        if case .invalid(let message) = self { return message }
        return nil
    }

    /// `true` when the field is currently in an invalid state.
    public var isInvalid: Bool {
        if case .invalid = self { return true }
        return false
    }
}

/// Truthful state for a capability that may be active and host-protected rather than freely toggleable.
public struct ProtectedCapabilityState: Codable, Sendable, Equatable, Hashable {
    public let isEnabled: Bool
    public let isProtected: Bool
    public let reason: String?

    public init(isEnabled: Bool, isProtected: Bool, reason: String? = nil) {
        self.isEnabled = isEnabled
        self.isProtected = isProtected
        self.reason = reason
    }

    /// `true` when the user may change `isEnabled`.
    public var isEditable: Bool { !isProtected }
}
