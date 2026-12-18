import Foundation

/// Cross-cutting Harness SPI capability contract for any entity that can be named.
public enum ADENameableContract {
    public static let contractID = "ade/nameable@1"
}

/// Pluggable Harness SPI strategy contract for generating names for any `ade/nameable@1` subject.
public enum ADENameGeneratorContract {
    public static let contractID = "ade/name-generator@1"
}

/// Preferred naming style declared by an `ade/nameable@1` subject.
public enum ADENameStyle: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case freeform
    case oneSyllable
    case callsign
}

/// Declarative naming constraints owned by an `ade/nameable@1` subject.
public struct ADENamingPolicy: Codable, Equatable, Hashable, Sendable {
    public let requiredBeforeAdmission: Bool
    public let maxLength: Int
    public let style: ADENameStyle
    public let allowAutoGenerate: Bool

    public init(
        requiredBeforeAdmission: Bool = true,
        maxLength: Int = 40,
        style: ADENameStyle = .freeform,
        allowAutoGenerate: Bool = true
    ) {
        self.requiredBeforeAdmission = requiredBeforeAdmission
        self.maxLength = maxLength
        self.style = style
        self.allowAutoGenerate = allowAutoGenerate
    }
}

/// Typed validation errors for `ade/nameable@1`.
public enum ADENameValidationError: Error, Equatable, Sendable, LocalizedError {
    case empty
    case noAlphanumericContent
    case tooLong(max: Int)

    public var errorDescription: String? {
        switch self {
        case .empty:
            return "A non-empty name is required."
        case .noAlphanumericContent:
            return "The name must contain at least one letter or digit."
        case .tooLong(let max):
            return "The name must be \(max) characters or fewer."
        }
    }
}

/// Request passed to an `ade/name-generator@1` strategy provider.
public struct ADENameGeneratorRequest: Equatable, Hashable, Sendable {
    public let style: ADENameStyle
    public let hint: String?
    public let excluding: String?

    public init(style: ADENameStyle = .callsign, hint: String? = nil, excluding: String? = nil) {
        self.style = style
        self.hint = hint
        self.excluding = excluding
    }
}

/// Pluggable Harness SPI provider for `ade/name-generator@1`.
public protocol ADENameGeneratorProvider: Sendable {
    var providerID: String { get }
    var priority: Int { get }
    var supportedStyles: Set<ADENameStyle> { get }
    func generateName(for request: ADENameGeneratorRequest) -> String
}

/// Select the highest-priority injected provider for the requested style.
public struct ADENameGeneratorPort: Sendable {
    private let providers: [any ADENameGeneratorProvider]

    public init(providers: [any ADENameGeneratorProvider] = []) {
        self.providers = providers.sorted { $0.priority > $1.priority }
    }

    public func generate(for request: ADENameGeneratorRequest) throws -> String {
        guard let provider = providers.first(where: { $0.supportedStyles.contains(request.style) })
        else { throw BindingIssue.unavailable }
        return provider.generateName(for: request)
    }
}

/// Validation and canonical slug helpers shared across `ade/nameable@1` and `ade/agent@1`.
public enum ADENameableValidator {
    /// Normalizes a single segment (operator, repo, or name) into a safe lowercase slug.
    public static func slugify(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return "" }
        var result = ""
        var previousWasDash = false
        for scalar in trimmed.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) {
                result.unicodeScalars.append(scalar)
                previousWasDash = false
            } else if !previousWasDash && !result.isEmpty {
                result.append("-")
                previousWasDash = true
            }
        }
        while result.hasSuffix("-") {
            result.removeLast()
        }
        return result
    }

    /// Validates a proposed name against `policy` and returns its trimmed canonical display form.
    public static func validate(_ raw: String?, policy: ADENamingPolicy = ADENamingPolicy()) throws -> String {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ADENameValidationError.empty }
        guard trimmed.count <= policy.maxLength else { throw ADENameValidationError.tooLong(max: policy.maxLength) }
        guard !slugify(trimmed).isEmpty else { throw ADENameValidationError.noAlphanumericContent }
        return trimmed
    }
}

/// Cross-cutting `ade/nameable@1` capability protocol.
/// Any Workshop entity (Pet, Assistant, Agent, Room, Plugin) can conform to become pluggably nameable.
@MainActor
public protocol ADENameableSubject: AnyObject {
    var nameableID: String { get }
    var namingPolicy: ADENamingPolicy { get }
    var currentName: String { get }
    @discardableResult
    func applyName(_ proposed: String) throws -> String
    @discardableResult
    func applyGeneratedName(hint: String?) -> String
}
